-- Phase 2.1 — Library profile and setup
--
-- Adds the operational profile of a library: seat capacity, operating hours,
-- contact details and the fee defaults that Phase 3 will use when creating a
-- student's fee ledger.
--
-- Also introduces the two authorization helpers every Phase 2 write uses:
--
--   public.library_write_access(library_id) — approved member with role
--     'owner' or 'staff' (never 'viewer', never pending/rejected/suspended)
--   public.is_library_owner(library_id)     — approved member with role 'owner'
--
-- Both are SECURITY DEFINER with row_security = off, so they answer the
-- membership question without recursing into RLS policies (the same problem
-- 004 fixed for reads).
--
-- Apply after 004_fix_rls_policy_recursion.sql.

-- ---------------------------------------------------------------------------
-- libraries: operational profile columns
-- ---------------------------------------------------------------------------

alter table public.libraries
  add column if not exists address text not null default '',
  add column if not exists contact_mobile text not null default '',
  add column if not exists opening_time time,
  add column if not exists closing_time time,
  add column if not exists total_seat_capacity integer,
  add column if not exists default_monthly_fee numeric(12,2),
  add column if not exists default_fee_due_day integer;

comment on column public.libraries.address is 'Physical address of the study library.';
comment on column public.libraries.contact_mobile is 'Public contact number for the library (not an auth factor).';
comment on column public.libraries.opening_time is 'Daily opening time (library operating hours).';
comment on column public.libraries.closing_time is 'Daily closing time; must be later than opening_time.';
comment on column public.libraries.total_seat_capacity is
  'Configured maximum number of seats. NULL = unlimited. Seat creation is rejected once reached.';
comment on column public.libraries.default_monthly_fee is
  'Suggested monthly fee applied to new students. Fixed-precision numeric, never a float.';
comment on column public.libraries.default_fee_due_day is
  'Suggested day of month (1-28) a student fee falls due. Phase 3 uses this for the ledger.';

-- Constraints are added through guarded DO blocks so the migration can be
-- re-applied without failing on an existing constraint name.
do $$
begin
  if not exists (
    select 1 from pg_constraint where conname = 'libraries_total_seat_capacity_check'
  ) then
    alter table public.libraries
      add constraint libraries_total_seat_capacity_check
      check (total_seat_capacity is null or total_seat_capacity >= 0);
  end if;

  if not exists (
    select 1 from pg_constraint where conname = 'libraries_operating_hours_check'
  ) then
    alter table public.libraries
      add constraint libraries_operating_hours_check
      check (opening_time is null or closing_time is null or closing_time > opening_time);
  end if;

  if not exists (
    select 1 from pg_constraint where conname = 'libraries_default_monthly_fee_check'
  ) then
    alter table public.libraries
      add constraint libraries_default_monthly_fee_check
      check (default_monthly_fee is null or default_monthly_fee >= 0);
  end if;

  if not exists (
    select 1 from pg_constraint where conname = 'libraries_default_fee_due_day_check'
  ) then
    alter table public.libraries
      add constraint libraries_default_fee_due_day_check
      check (default_fee_due_day is null or (default_fee_due_day between 1 and 28));
  end if;
end
$$;

-- ---------------------------------------------------------------------------
-- updated_at maintenance
-- ---------------------------------------------------------------------------

create or replace function public.set_updated_at()
returns trigger
language plpgsql
as $$
begin
  new.updated_at := now();
  return new;
end;
$$;

comment on function public.set_updated_at() is
  'Trigger helper: keeps updated_at current on every update.';

drop trigger if exists trg_libraries_set_updated_at on public.libraries;
create trigger trg_libraries_set_updated_at
  before update on public.libraries
  for each row execute function public.set_updated_at();

-- ---------------------------------------------------------------------------
-- Authorization helpers for Phase 2 writes
-- ---------------------------------------------------------------------------

create or replace function public.library_write_access(
  p_library_id uuid
) returns boolean
language sql
stable
security definer
set search_path = public, pg_catalog
set row_security = off
as $$
  select exists (
    select 1
    from public.library_members
    where library_id = p_library_id
      and user_id = auth.uid()
      and approval_status = 'approved'
      and role in ('owner', 'staff')
  );
$$;

create or replace function public.is_library_owner(
  p_library_id uuid
) returns boolean
language sql
stable
security definer
set search_path = public, pg_catalog
set row_security = off
as $$
  select exists (
    select 1
    from public.library_members
    where library_id = p_library_id
      and user_id = auth.uid()
      and approval_status = 'approved'
      and role = 'owner'
  );
$$;

-- Raises unless the caller may write to the library. Used by the trusted
-- Phase 2 RPCs so that a bad library_id fails loudly instead of silently
-- affecting zero rows.
create or replace function public.assert_library_write_access(
  p_library_id uuid
) returns void
language plpgsql
stable
security definer
set search_path = public, pg_catalog
set row_security = off
as $$
begin
  if p_library_id is null then
    raise exception 'Library is required';
  end if;

  if auth.uid() is null then
    raise exception 'Not authenticated';
  end if;

  if not public.library_write_access(p_library_id) then
    raise exception 'You do not have permission to change this library';
  end if;
end;
$$;

revoke all on function public.library_write_access(uuid) from public;
revoke all on function public.is_library_owner(uuid) from public;
revoke all on function public.assert_library_write_access(uuid) from public;

grant execute on function public.library_write_access(uuid) to anon, authenticated;
grant execute on function public.is_library_owner(uuid) to anon, authenticated;
grant execute on function public.assert_library_write_access(uuid) to anon, authenticated;

comment on function public.library_write_access(uuid) is
  'True when the caller is an approved owner/staff member of the library.';
comment on function public.is_library_owner(uuid) is
  'True when the caller is an approved owner of the library.';

-- ---------------------------------------------------------------------------
-- RLS: owners and staff may edit their own library profile
-- ---------------------------------------------------------------------------

drop policy if exists "Approved staff can update their own library"
  on public.libraries;

create policy "Approved staff can update their own library"
  on public.libraries for update
  using (public.library_write_access(libraries.id))
  with check (public.library_write_access(libraries.id));

comment on policy "Approved staff can update their own library"
  on public.libraries is
  'Phase 2.1: library profile (name, capacity, hours, fee defaults) is editable only by an approved owner/staff member of that library.';

-- No INSERT/DELETE policy: libraries are created by register_owner() and are
-- never deleted by a client.
