-- Phase 1 — Initial Supabase schema for the owner app (`my_library`).
--
-- Tables: profiles, libraries, library_members, admin_users
-- Approval statuses: pending | approved | rejected | suspended
-- Security: RLS on every private table; trusted RPC for registration.
--
-- Apply this migration to the Supabase project (via the Supabase CLI or the
-- SQL Editor). Do NOT put service-role keys in the Flutter app; the app uses
-- the public anon key with RLS.

-- ---------------------------------------------------------------------------
-- Extensions
-- ---------------------------------------------------------------------------
create extension if not exists pgcrypto;

-- ---------------------------------------------------------------------------
-- profiles
-- ---------------------------------------------------------------------------
create table public.profiles (
  id uuid not null references auth.users(id) on delete cascade,
  full_name text not null default '',
  mobile text not null default '',
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  primary key (id)
);

alter table public.profiles enable row level security;

-- ---------------------------------------------------------------------------
-- libraries
-- ---------------------------------------------------------------------------
create table public.libraries (
  id uuid not null default gen_random_uuid(),
  name text not null,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  primary key (id)
);

alter table public.libraries enable row level security;

-- ---------------------------------------------------------------------------
-- library_members
-- ---------------------------------------------------------------------------
create table public.library_members (
  id uuid not null default gen_random_uuid(),
  library_id uuid not null references public.libraries(id) on delete cascade,
  user_id uuid not null references auth.users(id) on delete cascade,
  role text not null default 'owner' check (role in ('owner', 'staff', 'viewer')),
  approval_status text not null default 'pending'
    check (approval_status in ('pending', 'approved', 'rejected', 'suspended')),
  reviewed_at timestamptz,
  reviewed_by uuid references auth.users(id),
  rejection_reason text,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  primary key (id),
  unique (library_id, user_id)
);

alter table public.library_members enable row level security;

-- ---------------------------------------------------------------------------
-- admin_users (platform administrators; provisioned securely)
-- ---------------------------------------------------------------------------
create table public.admin_users (
  id uuid not null references auth.users(id) on delete cascade,
  full_name text not null default '',
  email text,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  primary key (id)
);

alter table public.admin_users enable row level security;

-- ---------------------------------------------------------------------------
-- Indexes (lookup performance + RLS policy support)
-- ---------------------------------------------------------------------------
create index idx_library_members_library_id on public.library_members(library_id);
create index idx_library_members_user_id on public.library_members(user_id);
create index idx_library_members_status on public.library_members(approval_status);
create index idx_profiles_mobile on public.profiles(mobile);

-- ---------------------------------------------------------------------------
-- Row Level Security policies
-- ---------------------------------------------------------------------------

-- profiles: a user can read/update their own profile.
create policy "Users can view their own profile"
  on public.profiles for select
  using (auth.uid() = id);

create policy "Users can update their own profile"
  on public.profiles for update
  using (auth.uid() = id);

-- libraries: a member can read their own library.
create policy "Members can view their own library"
  on public.libraries for select
  using (
    exists (
      select 1 from public.library_members lm
      where lm.library_id = libraries.id
        and lm.user_id = auth.uid()
    )
  );

-- library_members:
--   - a member can read their own membership rows
--   - a member can read memberships of their own library (to see role/status)
create policy "Members can view their own memberships"
  on public.library_members for select
  using (auth.uid() = user_id);

create policy "Members can view memberships of their own library"
  on public.library_members for select
  using (
    exists (
      select 1 from public.library_members me
      where me.library_id = library_members.library_id
        and me.user_id = auth.uid()
    )
  );

-- Inserts/updates/deletes to library_members are performed only through the
-- trusted register_owner / approve_owner RPCs (security definer), not by
-- clients directly.

-- admin_users: only admins can read/administer; seeded by platform team.
create policy "Admins can view admin_users"
  on public.admin_users for select
  using (auth.uid() in (select id from public.admin_users));

-- ---------------------------------------------------------------------------
-- Trusted backend RPC: owner registration
--
-- Derives user_id from auth.uid() (the verified session). Never trusts
-- client-supplied user_id / role / approval_status / library_id.
-- The mobile number is read from auth.users (server-side, verified by OTP).
-- ---------------------------------------------------------------------------
create or replace function public.register_owner(
  p_library_name text,
  p_owner_full_name text
) returns jsonb
language plpgsql
security definer
set search_path = public
as $$
declare
  v_user_id uuid := auth.uid();
  v_library_id uuid;
  v_mobile text;
begin
  if v_user_id is null then
    raise exception 'Not authenticated';
  end if;

  -- Verified mobile from the authenticated session (Supabase Auth), not the client.
  select u.phone into v_mobile
  from auth.users u
  where u.id = v_user_id;

  -- 1. Create the library.
  insert into public.libraries (name)
  values (p_library_name)
  returning id into v_library_id;

  -- 2. Create / refresh the owner profile.
  insert into public.profiles (id, full_name, mobile, created_at, updated_at)
  values (v_user_id, p_owner_full_name, v_mobile, now(), now())
  on conflict (id) do update
  set full_name = excluded.full_name,
      mobile = excluded.mobile,
      updated_at = now();

  -- 3. Create the membership with pending approval status.
  insert into public.library_members
    (library_id, user_id, role, approval_status, created_at, updated_at)
  values
    (v_library_id, v_user_id, 'owner', 'pending', now(), now())
  on conflict (library_id, user_id) do update
  set role = 'owner',
      approval_status = 'pending',
      reviewed_at = null,
      reviewed_by = null,
      rejection_reason = null,
      updated_at = now();

  return jsonb_build_object(
    'library_id', v_library_id,
    'approval_status', 'pending'
  );
end;
$$;

-- Allow authenticated users to execute the registration RPC.
grant execute on function public.register_owner(text, text) to authenticated;

-- ---------------------------------------------------------------------------
-- Trusted backend RPC: approve / reject / suspend an owner (admin operation)
--
-- Used by the Super Admin website (Phase 5). Kept here so the backend
-- enforcement exists before the website UI is built. Only a row in
-- admin_users may change another member's approval status.
-- ---------------------------------------------------------------------------
create or replace function public.set_member_approval_status(
  p_library_id uuid,
  p_user_id uuid,
  p_approval_status text,
  p_rejection_reason text default null
) returns void
language plpgsql
security definer
set search_path = public
as $$
declare
  v_caller uuid := auth.uid();
begin
  -- Guard: caller must be a platform admin.
  if not exists (
    select 1 from public.admin_users where id = v_caller
  ) then
    raise exception 'Only platform administrators can change approval status';
  end if;

  if p_approval_status not in ('approved', 'rejected', 'suspended', 'pending') then
    raise exception 'Invalid approval status';
  end if;

  update public.library_members
  set approval_status = p_approval_status,
      reviewed_at = now(),
      reviewed_by = v_caller,
      rejection_reason = case when p_approval_status = 'rejected'
                              then p_rejection_reason else rejection_reason end,
      updated_at = now()
  where library_id = p_library_id
    and user_id = p_user_id;
end;
$$;

grant execute on function public.set_member_approval_status(uuid, uuid, text, text) to authenticated;

-- ---------------------------------------------------------------------------
-- Comments
-- ---------------------------------------------------------------------------
comment on table public.profiles is 'Owner profile linked to Supabase Auth user.';
comment on table public.libraries is 'Library records (one per registered library).';
comment on table public.library_members is 'Membership linking a user to a library with approval status.';
comment on table public.admin_users is 'Platform administrators (provisioned securely).';
comment on function public.register_owner(text, text) is 'Trusted RPC: creates profile + library + pending membership using the verified session user.';
