-- Phase 2.2 — Batch management
--
-- A "batch" is a configurable daily time slot of the study library
-- (e.g. Morning 06:00-12:00, Evening 14:00-22:00). Batches are never hardcoded.
--
-- SEAT SHARING POLICY (decision required by project.md 2.2):
--   Seats are SHARED BETWEEN BATCHES, not permanently assigned to one student.
--   One student + one seat + one batch = one active allocation. Because active
--   batches in a library may not overlap in time (enforced below), the
--   guarantee "at most one active allocation per (seat, batch)" is enough to
--   make double-booking impossible: the same chair can serve a morning and an
--   evening student, but never two students at the same moment.
--   A seat may optionally be restricted to a single batch (seats.batch_id);
--   otherwise it is usable by every batch.
--
-- Apply after 005_phase2_library_profile.sql.

-- ---------------------------------------------------------------------------
-- batches
-- ---------------------------------------------------------------------------

create table if not exists public.batches (
  id uuid not null default gen_random_uuid(),
  library_id uuid not null references public.libraries(id) on delete cascade,
  name text not null,
  start_time time not null,
  end_time time not null,
  is_active boolean not null default true,
  capacity integer,
  sort_order integer not null default 0,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  primary key (id),
  constraint batches_time_range_check check (end_time > start_time),
  constraint batches_capacity_check check (capacity is null or capacity > 0)
);

alter table public.batches enable row level security;

comment on table public.batches is
  'Configurable daily time slots (batches) of a library. Phase 2.2.';
comment on column public.batches.capacity is
  'Optional maximum number of active students in the batch. NULL = unlimited (bounded by the seats that exist).';
comment on column public.batches.is_active is
  'Inactive batches cannot receive new allocations but keep their history.';

create unique index if not exists idx_batches_library_name
  on public.batches (library_id, lower(name));
create index if not exists idx_batches_library_id on public.batches(library_id);
create index if not exists idx_batches_library_active
  on public.batches(library_id, is_active);

drop trigger if exists trg_batches_set_updated_at on public.batches;
create trigger trg_batches_set_updated_at
  before update on public.batches
  for each row execute function public.set_updated_at();

-- ---------------------------------------------------------------------------
-- Batch integrity triggers
-- ---------------------------------------------------------------------------

-- Active batches must not overlap in time, otherwise two students could hold
-- the same seat at the same moment. SECURITY DEFINER + row_security = off so
-- the check sees every batch of the library, not only RLS-visible rows.
create or replace function public.batches_prevent_time_overlap()
returns trigger
language plpgsql
security definer
set search_path = public, pg_catalog
set row_security = off
as $$
begin
  new.name := trim(new.name);
  if length(new.name) = 0 then
    raise exception 'Batch name is required';
  end if;

  if new.is_active and exists (
    select 1
    from public.batches b
    where b.library_id = new.library_id
      and b.id <> new.id
      and b.is_active
      and b.start_time < new.end_time
      and new.start_time < b.end_time
  ) then
    raise exception
      'This batch overlaps another active batch. Adjust the timings or deactivate the other batch first.';
  end if;

  return new;
end;
$$;

drop trigger if exists trg_batches_prevent_time_overlap on public.batches;
create trigger trg_batches_prevent_time_overlap
  before insert or update on public.batches
  for each row execute function public.batches_prevent_time_overlap();

-- A batch that is referenced by a seat or by any allocation history must not
-- be deleted; deactivate it instead.
create or replace function public.batches_prevent_delete_when_used()
returns trigger
language plpgsql
security definer
set search_path = public, pg_catalog
set row_security = off
as $$
begin
  if exists (select 1 from public.seats s where s.batch_id = old.id) then
    raise exception
      'This batch is assigned to one or more seats. Remove the seat assignment or deactivate the batch instead of deleting it.';
  end if;

  if exists (select 1 from public.seat_allocations a where a.batch_id = old.id) then
    raise exception
      'This batch has seat allocation history and cannot be deleted. Deactivate it instead.';
  end if;

  return old;
end;
$$;

drop trigger if exists trg_batches_prevent_delete_when_used on public.batches;
create trigger trg_batches_prevent_delete_when_used
  before delete on public.batches
  for each row execute function public.batches_prevent_delete_when_used();

-- ---------------------------------------------------------------------------
-- RLS: batches
-- ---------------------------------------------------------------------------

drop policy if exists "Approved members can view batches of their library"
  on public.batches;
create policy "Approved members can view batches of their library"
  on public.batches for select
  using (public.is_approved_library_member(batches.library_id));

drop policy if exists "Approved staff can insert batches"
  on public.batches;
create policy "Approved staff can insert batches"
  on public.batches for insert
  with check (public.library_write_access(batches.library_id));

drop policy if exists "Approved staff can update batches"
  on public.batches;
create policy "Approved staff can update batches"
  on public.batches for update
  using (public.library_write_access(batches.library_id))
  with check (public.library_write_access(batches.library_id));

drop policy if exists "Approved staff can delete unused batches"
  on public.batches;
create policy "Approved staff can delete unused batches"
  on public.batches for delete
  using (public.library_write_access(batches.library_id));
