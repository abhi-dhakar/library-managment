-- Phase 1.5 — Google OAuth sign-in (replaces phone / SMS OTP)
--
-- Authentication is now handled by Supabase Auth with the Google provider.
-- The verified identity is an email, not a phone number:
--
--   * profiles.email  — Google account email (from auth.users.email)
--   * profiles.avatar_url — Google avatar (from auth.users raw metadata)
--   * profiles.mobile — OPTIONAL contact number supplied by the owner at
--                       registration. It is never an authentication factor and
--                       it is unique per owner (case/space insensitive).
--
-- register_owner() is redefined: it no longer reads auth.users.phone, it takes
-- only the library name from the client, and it fills the owner name, email and
-- avatar from the verified Google session. Clients still cannot supply
-- user_id, role, approval_status or library_id.
--
-- Auth provider configuration (dashboard, not SQL):
--   Authentication → Providers → Google           : enable, add Client ID/Secret
--   Authentication → URL Configuration            : add mylibrary://login-callback
--
-- Apply after 001_initial_schema.sql and 002_approval_enforcement.sql.

-- ---------------------------------------------------------------------------
-- profiles: email + avatar, optional unique mobile
-- ---------------------------------------------------------------------------

alter table public.profiles
  add column if not exists email text not null default '',
  add column if not exists avatar_url text not null default '';

-- Phase 1.5 migration helper: unique mobile numbers.
--
-- `mobile` stays nullable-ish (default '' for existing rows) but must be unique
-- when actually provided. A partial unique index on a normalised value enforces
-- that without rejecting the many empty strings.
create unique index if not exists idx_profiles_mobile_unique
  on public.profiles (regexp_replace(mobile, '\s', '', 'g'))
  where regexp_replace(mobile, '\s', '', 'g') <> '';

create index if not exists idx_profiles_email on public.profiles(email);

comment on column public.profiles.email is
  'Google account email from the verified Supabase Auth session.';
comment on column public.profiles.avatar_url is
  'Google avatar URL from the verified Supabase Auth session.';
comment on column public.profiles.mobile is
  'Optional contact mobile. Not used for authentication (Google OAuth only).';

-- ---------------------------------------------------------------------------
-- Trusted backend RPC: owner registration (Google OAuth version)
--
-- Derives user_id from auth.uid() (the verified Google session) and reads the
-- verified email / name / avatar from auth.users. Never trusts client-supplied
-- user_id / role / approval_status / library_id / email.
-- ---------------------------------------------------------------------------

create or replace function public.register_owner(
  p_library_name text
) returns jsonb
language plpgsql
security definer
set search_path = public
as $$
declare
  v_user_id uuid := auth.uid();
  v_library_id uuid;
  v_email text;
  v_full_name text;
  v_avatar_url text;
begin
  if v_user_id is null then
    raise exception 'Not authenticated';
  end if;

  if p_library_name is null or length(trim(p_library_name)) = 0 then
    raise exception 'Library name is required';
  end if;

  -- Verified identity from the authenticated session (Supabase Auth), not the
  -- client. With Google OAuth: email is the verified Google address; the name
  -- and picture live in raw_user_meta_data.
  select
    u.email,
    coalesce(
      nullif(trim(u.raw_user_meta_data ->> 'full_name'), ''),
      nullif(trim(u.raw_user_meta_data ->> 'name'), ''),
      split_part(coalesce(u.email, ''), '@', 1)
    ),
    coalesce(u.raw_user_meta_data ->> 'avatar_url', '')
  into v_email, v_full_name, v_avatar_url
  from auth.users u
  where u.id = v_user_id;

  -- 1. Create the library.
  insert into public.libraries (name)
  values (trim(p_library_name))
  returning id into v_library_id;

  -- 2. Create / refresh the owner profile. Email, name and avatar are
  --    overwritten from the verified session on every registration; the
  --    optional contact mobile is preserved when the owner already set one.
  insert into public.profiles (id, full_name, email, avatar_url, mobile, created_at, updated_at)
  values (v_user_id, v_full_name, coalesce(v_email, ''), v_avatar_url, '', now(), now())
  on conflict (id) do update
  set full_name = excluded.full_name,
      email = excluded.email,
      avatar_url = excluded.avatar_url,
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

-- Replace the old two-argument signature (phone/OTP era) so there is exactly
-- one registration RPC.
drop function if exists public.register_owner(text, text);

grant execute on function public.register_owner(text) to authenticated;

comment on function public.register_owner(text) is
  'Trusted RPC (Google OAuth): creates profile + library + pending membership using the verified session user. Identity comes from auth.users, never the client.';

-- ---------------------------------------------------------------------------
-- Trusted backend RPC: set the owner's optional contact mobile
--
-- Sign-in is Google-only, so the phone is just profile data. Keeping it behind
-- a security-definer RPC lets us normalise it, enforce the unique constraint and
-- return a friendly error instead of a raw Postgres violation.
-- ---------------------------------------------------------------------------

create or replace function public.set_profile_contact_mobile(
  p_mobile text
) returns void
language plpgsql
security definer
set search_path = public
as $$
declare
  v_user_id uuid := auth.uid();
  v_mobile text := nullif(regexp_replace(coalesce(p_mobile, ''), '\s', '', 'g'), '');
begin
  if v_user_id is null then
    raise exception 'Not authenticated';
  end if;

  if v_mobile is not null and length(v_mobile) < 7 then
    raise exception 'Please enter a valid mobile number';
  end if;

  if v_mobile is not null and exists (
    select 1 from public.profiles p
    where p.id <> v_user_id
      and regexp_replace(p.mobile, '\s', '', 'g') = v_mobile
  ) then
    raise exception 'That mobile number is already linked to another account';
  end if;

  update public.profiles
  set mobile = coalesce(v_mobile, ''),
      updated_at = now()
  where id = v_user_id;
end;
$$;

grant execute on function public.set_profile_contact_mobile(text) to authenticated;

comment on function public.set_profile_contact_mobile(text) is
  'Trusted RPC: stores the signed-in owner''s optional contact mobile (not an auth factor).';
