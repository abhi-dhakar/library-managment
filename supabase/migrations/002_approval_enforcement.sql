-- Phase 1.3 — Account and approval states: backend enforcement
--
-- Tightens Row Level Security so that protected library data is readable
-- ONLY by members whose approval_status = 'approved'.
--
-- Requirement: "The backend must check approval status on every protected
-- operation. A previously issued auth session must not bypass suspension."
-- Because these checks live in RLS policies (evaluated by Postgres on every
-- query), a suspended/rejected user cannot read protected data even while
-- holding a previously issued Supabase auth session.
--
-- Apply after 001_initial_schema.sql.

-- ---------------------------------------------------------------------------
-- libraries
-- ---------------------------------------------------------------------------

-- Replace the old "Members can view their own library" policy, which did not
-- check approval status, with an approval-gated version.
drop policy if exists "Members can view their own library" on public.libraries;

create policy "Approved members can view their own library"
  on public.libraries for select
  using (
    exists (
      select 1 from public.library_members lm
      where lm.library_id = libraries.id
        and lm.user_id = auth.uid()
        and lm.approval_status = 'approved'
    )
  );

-- ---------------------------------------------------------------------------
-- library_members
-- ---------------------------------------------------------------------------

-- A user may always read their OWN membership row, regardless of status.
-- This lets a pending / rejected / suspended owner see their own status on
-- the approval-pending / rejected / suspended screens without leaking any
-- other library data.
drop policy if exists "Members can view their own memberships" on public.library_members;

create policy "Members can view their own membership"
  on public.library_members for select
  using (auth.uid() = user_id);

-- Reading other members of one's own library (role/status lists) requires
-- the caller to be an approved member of that library.
drop policy if exists "Members can view memberships of their own library"
  on public.library_members;

create policy "Approved members can view memberships of their own library"
  on public.library_members for select
  using (
    exists (
      select 1 from public.library_members me
      where me.library_id = library_members.library_id
        and me.user_id = auth.uid()
        and me.approval_status = 'approved'
    )
  );

-- ---------------------------------------------------------------------------
-- Notes
-- ---------------------------------------------------------------------------
--
-- profiles: "Users can view/update their own profile" (auth.uid() = id) is
-- intentionally left status-agnostic — a user needs to read/update their own
-- profile even while pending, rejected, or suspended.
--
-- admin_users: "Admins can view admin_users" is intentionally restricted to
-- existing admins; approval status does not apply to platform admins.
--
-- Inserts/updates/deletes to library_members remain restricted to the trusted
-- register_owner / set_member_approval_status security-definer RPCs (from
-- 001_initial_schema.sql); clients cannot write membership directly.

-- ---------------------------------------------------------------------------
-- Comments
-- ---------------------------------------------------------------------------
comment on policy "Approved members can view their own library"
  on public.libraries is
  'Phase 1.3: library data readable only by approved members. Suspended or rejected sessions cannot bypass this.';
comment on policy "Approved members can view memberships of their own library"
  on public.library_members is
  'Phase 1.3: cross-member reads require the caller to be approved.';
