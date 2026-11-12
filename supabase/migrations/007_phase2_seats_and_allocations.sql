-- Phase 2.3 / 2.4 — Seats, students and seat allocations
--
-- Tables:
--   students         minimal student record (full student management is 2.5)
--   seats            a physical chair/desk, optionally restricted to one batch
--   seat_allocations append-only history of "student X holds seat Y in batch Z"
--
-- Seat states are DERIVED, never stored:
--   disabled  seats.is_active = false
--   occupied  at least one active (released_at is null) allocation
--   available active seat with no active allocation
-- ("Reserved" from project.md 2.3 is intentionally not enabled in Phase 2.)
--
-- Allocation safety:
--   * one active allocation per (seat, batch)  — partial unique index
--   * one active allocation per (student, batch) — partial unique index
--   * active batches never overlap in time (006) => no double-booking
--   * clients cannot write seat_allocations at all; allocation, transfer and
--     release only happen through the SECURITY DEFINER RPCs below, which
--     re-validate that the seat, the student and the batch all belong to the
--     caller's library. IDs sent by the client are never trusted.
--
-- Apply after 006_phase2_batches.sql.

-- ---------------------------------------------------------------------------
-- students (minimal: enough to allocate a seat; Phase 2.5 extends the UI)
-- ---------------------------------------------------------------------------

create table if not exists public.students (
  id uuid not null default gen_random_uuid(),
  library_id uuid not null references public.libraries(id) on delete cascade,
  full_name text not null,
  mobile text not null,
  guardian_mobile text not null default '',
  address text not null default '',
  joined_on date not null default current_date,
  batch_id uuid references public.batches(id) on delete set null,
  monthly_fee numeric(12,2),
  fee_due_day integer,
  status text not null default 'active'
    check (status in ('active', 'inactive')),
  notes text not null default '',
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  primary key (id),
  constraint students_monthly_fee_check check (monthly_fee is null or monthly_fee >= 0),
  constraint students_fee_due_day_check check (fee_due_day is null or (fee_due_day between 1 and 28))
);

alter table public.students enable row level security;

comment on table public.students is
  'Students of a library. Deactivated (status = inactive) rather than deleted so fee and allocation history survives.';

create unique index if not exists idx_students_library_mobile
  on public.students (library_id, regexp_replace(mobile, '\s', '', 'g'));
create index if not exists idx_students_library_id on public.students(library_id);
create index if not exists idx_students_library_status on public.students(library_id, status);
create index if not exists idx_students_batch_id on public.students(batch_id);

drop trigger if exists trg_students_set_updated_at on public.students;
create trigger trg_students_set_updated_at
  before update on public.students
  for each row execute function public.set_updated_at();

create or replace function public.students_validate()
returns trigger
language plpgsql
security definer
set search_path = public, pg_catalog
set row_security = off
as $$
begin
  new.full_name := trim(new.full_name);
  new.mobile := regexp_replace(coalesce(new.mobile, ''), '\s', '', 'g');

  if length(new.full_name) = 0 then
    raise exception 'Student name is required';
  end if;

  if length(new.mobile) < 7 then
    raise exception 'A valid student mobile number is required';
  end if;

  if new.batch_id is not null and not exists (
    select 1 from public.batches b
    where b.id = new.batch_id and b.library_id = new.library_id
  ) then
    raise exception 'The selected batch does not belong to this library';
  end if;

  if exists (
    select 1 from public.students s
    where s.library_id = new.library_id
      and s.id <> new.id
      and regexp_replace(s.mobile, '\s', '', 'g') = new.mobile
  ) then
    raise exception 'A student with this mobile number already exists in your library';
  end if;

  return new;
end;
$$;

drop trigger if exists trg_students_validate on public.students;
create trigger trg_students_validate
  before insert or update on public.students
  for each row execute function public.students_validate();

-- ---------------------------------------------------------------------------
-- seats
-- ---------------------------------------------------------------------------

create table if not exists public.seats (
  id uuid not null default gen_random_uuid(),
  library_id uuid not null references public.libraries(id) on delete cascade,
  label text not null,
  sort_order integer not null default 0,
  is_active boolean not null default true,
  batch_id uuid references public.batches(id) on delete set null,
  notes text not null default '',
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  primary key (id)
);

alter table public.seats enable row level security;

comment on table public.seats is
  'Physical seats of a library. Seats are shared between batches unless batch_id restricts them.';
comment on column public.seats.is_active is
  'false = Disabled seat: kept for history, never allocatable.';
comment on column public.seats.batch_id is
  'Optional restriction: when set, only that batch may allocate this seat. NULL = usable by every batch.';

create unique index if not exists idx_seats_library_label
  on public.seats (library_id, lower(label));
create index if not exists idx_seats_library_id on public.seats(library_id);
create index if not exists idx_seats_batch_id on public.seats(batch_id);

drop trigger if exists trg_seats_set_updated_at on public.seats;
create trigger trg_seats_set_updated_at
  before update on public.seats
  for each row execute function public.set_updated_at();

create or replace function public.seats_validate()
returns trigger
language plpgsql
security definer
set search_path = public, pg_catalog
set row_security = off
as $$
declare
  v_capacity integer;
  v_seat_count integer;
begin
  new.label := trim(new.label);

  if length(new.label) = 0 then
    raise exception 'Seat number/name is required';
  end if;

  if exists (
    select 1 from public.seats s
    where s.library_id = new.library_id
      and s.id <> new.id
      and lower(s.label) = lower(new.label)
  ) then
    raise exception 'Seat "%" already exists in this library', new.label;
  end if;

  if new.batch_id is not null and not exists (
    select 1 from public.batches b
    where b.id = new.batch_id and b.library_id = new.library_id
  ) then
    raise exception 'The selected batch does not belong to this library';
  end if;

  -- Configured seat capacity is only checked when seats are added.
  if tg_op = 'INSERT' then
    select l.total_seat_capacity into v_capacity
    from public.libraries l
    where l.id = new.library_id;

    if v_capacity is not null then
      select count(*) into v_seat_count
      from public.seats s
      where s.library_id = new.library_id;

      if v_seat_count + 1 > v_capacity then
        raise exception
          'Seat capacity reached (% seats configured). Increase the capacity in the library profile first.',
          v_capacity;
      end if;
    end if;
  end if;

  return new;
end;
$$;

drop trigger if exists trg_seats_validate on public.seats;
create trigger trg_seats_validate
  before insert or update on public.seats
  for each row execute function public.seats_validate();

-- ---------------------------------------------------------------------------
-- seat_allocations (append-only history)
-- ---------------------------------------------------------------------------

create table if not exists public.seat_allocations (
  id uuid not null default gen_random_uuid(),
  library_id uuid not null references public.libraries(id) on delete cascade,
  seat_id uuid not null references public.seats(id) on delete restrict,
  student_id uuid not null references public.students(id) on delete restrict,
  batch_id uuid not null references public.batches(id) on delete restrict,
  allocated_by uuid references auth.users(id),
  allocated_at timestamptz not null default now(),
  started_on date not null default current_date,
  released_at timestamptz,
  released_by uuid references auth.users(id),
  release_reason text not null default '',
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  primary key (id),
  constraint seat_allocations_release_after_allocation
    check (released_at is null or released_at >= allocated_at)
);

alter table public.seat_allocations enable row level security;

comment on table public.seat_allocations is
  'Seat allocation history. A row is never updated except to record its release; corrections are new rows.';

-- No double-booking: one active allocation per seat+batch ...
create unique index if not exists idx_seat_allocations_active_seat_batch
  on public.seat_allocations (seat_id, batch_id)
  where released_at is null;

-- ... and one seat per student per batch.
create unique index if not exists idx_seat_allocations_active_student_batch
  on public.seat_allocations (student_id, batch_id)
  where released_at is null;

create index if not exists idx_seat_allocations_library_id
  on public.seat_allocations(library_id);
create index if not exists idx_seat_allocations_seat_id
  on public.seat_allocations(seat_id);
create index if not exists idx_seat_allocations_student_id
  on public.seat_allocations(student_id);
create index if not exists idx_seat_allocations_active
  on public.seat_allocations(library_id) where released_at is null;

drop trigger if exists trg_seat_allocations_set_updated_at on public.seat_allocations;
create trigger trg_seat_allocations_set_updated_at
  before update on public.seat_allocations
  for each row execute function public.set_updated_at();

-- ---------------------------------------------------------------------------
-- Trusted RPC: allocate a seat
-- ---------------------------------------------------------------------------

-- Shared implementation so allocate_seat() and transfer_seat() enforce exactly
-- the same rules. Not callable by clients (no grant).
create or replace function public.allocate_seat_internal(
  p_library_id uuid,
  p_seat_id uuid,
  p_student_id uuid,
  p_batch_id uuid,
  p_started_on date,
  p_allocated_by uuid
) returns uuid
language plpgsql
security definer
set search_path = public, pg_catalog
set row_security = off
as $$
declare
  v_seat public.seats%rowtype;
  v_student public.students%rowtype;
  v_batch public.batches%rowtype;
  v_active_in_batch integer;
  v_allocation_id uuid;
begin
  select * into v_seat from public.seats where id = p_seat_id;
  if not found then
    raise exception 'Seat not found';
  end if;
  if v_seat.library_id <> p_library_id then
    raise exception 'That seat belongs to a different library';
  end if;
  if not v_seat.is_active then
    raise exception 'Seat "%" is disabled and cannot be allocated', v_seat.label;
  end if;

  select * into v_student from public.students where id = p_student_id;
  if not found then
    raise exception 'Student not found';
  end if;
  if v_student.library_id <> p_library_id then
    raise exception 'That student belongs to a different library';
  end if;
  if v_student.status <> 'active' then
    raise exception 'Student "%" is inactive. Activate the student before allocating a seat.',
      v_student.full_name;
  end if;

  select * into v_batch from public.batches where id = p_batch_id;
  if not found then
    raise exception 'Batch not found';
  end if;
  if v_batch.library_id <> p_library_id then
    raise exception 'That batch belongs to a different library';
  end if;
  if not v_batch.is_active then
    raise exception 'Batch "%" is inactive and cannot receive new allocations', v_batch.name;
  end if;

  if v_seat.batch_id is not null and v_seat.batch_id <> p_batch_id then
    raise exception 'Seat "%" is reserved for another batch', v_seat.label;
  end if;

  if v_batch.capacity is not null then
    select count(*) into v_active_in_batch
    from public.seat_allocations a
    where a.batch_id = p_batch_id and a.released_at is null;

    if v_active_in_batch + 1 > v_batch.capacity then
      raise exception 'Batch "%" is full (% seats)', v_batch.name, v_batch.capacity;
    end if;
  end if;

  if exists (
    select 1 from public.seat_allocations a
    where a.seat_id = p_seat_id
      and a.batch_id = p_batch_id
      and a.released_at is null
  ) then
    raise exception 'Seat "%" is already allocated in batch "%"', v_seat.label, v_batch.name;
  end if;

  if exists (
    select 1 from public.seat_allocations a
    where a.student_id = p_student_id
      and a.batch_id = p_batch_id
      and a.released_at is null
  ) then
    raise exception '% already has a seat in batch "%"', v_student.full_name, v_batch.name;
  end if;

  insert into public.seat_allocations
    (library_id, seat_id, student_id, batch_id, allocated_by, started_on)
  values
    (p_library_id, p_seat_id, p_student_id, p_batch_id, p_allocated_by,
     coalesce(p_started_on, current_date))
  returning id into v_allocation_id;

  return v_allocation_id;
end;
$$;

create or replace function public.allocate_seat(
  p_library_id uuid,
  p_seat_id uuid,
  p_student_id uuid,
  p_batch_id uuid,
  p_started_on date default current_date
) returns jsonb
language plpgsql
security definer
set search_path = public, pg_catalog
set row_security = off
as $$
declare
  v_allocation_id uuid;
begin
  perform public.assert_library_write_access(p_library_id);

  v_allocation_id := public.allocate_seat_internal(
    p_library_id, p_seat_id, p_student_id, p_batch_id,
    coalesce(p_started_on, current_date), auth.uid()
  );

  return jsonb_build_object(
    'allocation_id', v_allocation_id,
    'seat_id', p_seat_id,
    'student_id', p_student_id,
    'batch_id', p_batch_id
  );
end;
$$;

-- ---------------------------------------------------------------------------
-- Trusted RPC: release a seat
-- ---------------------------------------------------------------------------

create or replace function public.release_seat(
  p_allocation_id uuid,
  p_reason text default ''
) returns jsonb
language plpgsql
security definer
set search_path = public, pg_catalog
set row_security = off
as $$
declare
  v_allocation public.seat_allocations%rowtype;
begin
  select * into v_allocation
  from public.seat_allocations
  where id = p_allocation_id and released_at is null;

  if not found then
    raise exception 'That seat allocation is not active';
  end if;

  perform public.assert_library_write_access(v_allocation.library_id);

  update public.seat_allocations
  set released_at = now(),
      released_by = auth.uid(),
      release_reason = trim(coalesce(p_reason, ''))
  where id = p_allocation_id;

  return jsonb_build_object(
    'allocation_id', p_allocation_id,
    'seat_id', v_allocation.seat_id,
    'released', true
  );
end;
$$;

-- ---------------------------------------------------------------------------
-- Trusted RPC: transfer a student to another seat (same batch)
-- ---------------------------------------------------------------------------

create or replace function public.transfer_seat(
  p_allocation_id uuid,
  p_new_seat_id uuid,
  p_started_on date default null
) returns jsonb
language plpgsql
security definer
set search_path = public, pg_catalog
set row_security = off
as $$
declare
  v_allocation public.seat_allocations%rowtype;
  v_new_allocation_id uuid;
begin
  select * into v_allocation
  from public.seat_allocations
  where id = p_allocation_id and released_at is null;

  if not found then
    raise exception 'That seat allocation is not active';
  end if;

  perform public.assert_library_write_access(v_allocation.library_id);

  if v_allocation.seat_id = p_new_seat_id then
    raise exception 'The student is already on that seat';
  end if;

  -- Release first so the partial unique indexes cannot collide, then allocate
  -- the new seat through the same validated path.
  update public.seat_allocations
  set released_at = now(),
      released_by = auth.uid(),
      release_reason = 'transferred'
  where id = p_allocation_id;

  v_new_allocation_id := public.allocate_seat_internal(
    v_allocation.library_id,
    p_new_seat_id,
    v_allocation.student_id,
    v_allocation.batch_id,
    coalesce(p_started_on, v_allocation.started_on),
    auth.uid()
  );

  return jsonb_build_object(
    'allocation_id', v_new_allocation_id,
    'released_allocation_id', p_allocation_id,
    'seat_id', p_new_seat_id
  );
end;
$$;

-- ---------------------------------------------------------------------------
-- Trusted RPC: bulk seat generation
-- ---------------------------------------------------------------------------

create or replace function public.generate_seats(
  p_library_id uuid,
  p_count integer,
  p_prefix text default '',
  p_start_number integer default 1,
  p_batch_id uuid default null,
  p_padding integer default 2
) returns jsonb
language plpgsql
security definer
set search_path = public, pg_catalog
set row_security = off
as $$
declare
  v_labels text[] := '{}';
  v_numbers integer[] := '{}';
  v_capacity integer;
  v_existing integer;
  v_new_count integer;
  v_created integer;
  v_label text;
  v_number integer;
  i integer;
begin
  perform public.assert_library_write_access(p_library_id);

  if p_count is null or p_count < 1 or p_count > 500 then
    raise exception 'Enter a number of seats between 1 and 500';
  end if;

  if p_start_number is null or p_start_number < 0 then
    raise exception 'The starting number must be 0 or more';
  end if;

  if p_padding is null or p_padding < 0 or p_padding > 6 then
    raise exception 'Digit padding must be between 0 and 6';
  end if;

  if p_batch_id is not null and not exists (
    select 1 from public.batches b
    where b.id = p_batch_id and b.library_id = p_library_id
  ) then
    raise exception 'The selected batch does not belong to this library';
  end if;

  -- Build the requested labels first, so the capacity check counts only the
  -- seats that would actually be created (existing labels are skipped).
  for i in 0 .. p_count - 1 loop
    v_number := p_start_number + i;
    v_label := trim(coalesce(p_prefix, '')) ||
      case
        when p_padding > 0 then lpad(v_number::text, p_padding, '0')
        else v_number::text
      end;
    v_labels := v_labels || v_label;
    v_numbers := v_numbers || v_number;
  end loop;

  select count(*) into v_new_count
  from unnest(v_labels) as requested(label)
  where not exists (
    select 1 from public.seats s
    where s.library_id = p_library_id
      and lower(s.label) = lower(requested.label)
  );

  if v_new_count = 0 then
    return jsonb_build_object(
      'created', 0,
      'skipped', p_count,
      'total_seats', (select count(*) from public.seats s where s.library_id = p_library_id)
    );
  end if;

  select l.total_seat_capacity into v_capacity
  from public.libraries l
  where l.id = p_library_id;

  if v_capacity is not null then
    select count(*) into v_existing
    from public.seats s
    where s.library_id = p_library_id;

    if v_existing + v_new_count > v_capacity then
      raise exception
        'This would exceed the configured capacity of % seats (% already created)',
        v_capacity, v_existing;
    end if;
  end if;

  insert into public.seats (library_id, label, batch_id, sort_order)
  select p_library_id, requested.label, p_batch_id, requested.number
  from unnest(v_labels, v_numbers) as requested(label, number)
  where not exists (
    select 1 from public.seats s
    where s.library_id = p_library_id
      and lower(s.label) = lower(requested.label)
  );

  get diagnostics v_created = row_count;

  return jsonb_build_object(
    'created', v_created,
    'skipped', p_count - v_created,
    'total_seats', (select count(*) from public.seats s where s.library_id = p_library_id)
  );
end;
$$;

-- ---------------------------------------------------------------------------
-- Trusted RPC: seat matrix (one round trip for the matrix + list screens)
-- ---------------------------------------------------------------------------

create or replace function public.seat_matrix(
  p_library_id uuid
) returns jsonb
language plpgsql
stable
security definer
set search_path = public, pg_catalog
set row_security = off
as $$
declare
  v_result jsonb;
begin
  if not public.is_approved_library_member(p_library_id) then
    raise exception 'You do not have permission to view this library';
  end if;

  select jsonb_build_object(
    'library_id', p_library_id,
    'summary', (
      select jsonb_build_object(
        'total_seats', count(*),
        'active_seats', count(*) filter (where s.is_active),
        'disabled_seats', count(*) filter (where not s.is_active),
        'occupied_seats', count(*) filter (
          where s.is_active and exists (
            select 1 from public.seat_allocations a
            where a.seat_id = s.id and a.released_at is null
          )
        ),
        'available_seats', count(*) filter (
          where s.is_active and not exists (
            select 1 from public.seat_allocations a
            where a.seat_id = s.id and a.released_at is null
          )
        ),
        'active_allocations', (
          select count(*) from public.seat_allocations a
          where a.library_id = p_library_id and a.released_at is null
        )
      )
      from public.seats s
      where s.library_id = p_library_id
    ),
    'seats', coalesce((
      select jsonb_agg(
        jsonb_build_object(
          'id', s.id,
          'label', s.label,
          'sort_order', s.sort_order,
          'is_active', s.is_active,
          'notes', s.notes,
          'batch_id', s.batch_id,
          'batch_name', sb.name,
          'allocations', coalesce((
            select jsonb_agg(
              jsonb_build_object(
                'id', a.id,
                'student_id', a.student_id,
                'student_name', st.full_name,
                'student_mobile', st.mobile,
                'student_status', st.status,
                'batch_id', a.batch_id,
                'batch_name', ab.name,
                'batch_start_time', ab.start_time,
                'batch_end_time', ab.end_time,
                'started_on', a.started_on,
                'allocated_at', a.allocated_at,
                'allocated_by_name', pr.full_name
              )
              order by ab.start_time
            )
            from public.seat_allocations a
            join public.students st on st.id = a.student_id
            join public.batches ab on ab.id = a.batch_id
            left join public.profiles pr on pr.id = a.allocated_by
            where a.seat_id = s.id
              and a.released_at is null
          ), '[]'::jsonb)
        )
        order by s.sort_order, lower(s.label)
      )
      from public.seats s
      left join public.batches sb on sb.id = s.batch_id
      where s.library_id = p_library_id
    ), '[]'::jsonb)
  ) into v_result;

  return v_result;
end;
$$;

-- ---------------------------------------------------------------------------
-- Grants
-- ---------------------------------------------------------------------------

grant execute on function public.allocate_seat(uuid, uuid, uuid, uuid, date) to authenticated;
grant execute on function public.release_seat(uuid, text) to authenticated;
grant execute on function public.transfer_seat(uuid, uuid, date) to authenticated;
grant execute on function public.generate_seats(uuid, integer, text, integer, uuid, integer) to authenticated;
grant execute on function public.seat_matrix(uuid) to authenticated;

-- Internal helper: callable only from the SECURITY DEFINER RPCs above (they run
-- as the function owner), never directly by a client.
revoke all on function public.allocate_seat_internal(uuid, uuid, uuid, uuid, date, uuid)
  from public, anon, authenticated;

-- ---------------------------------------------------------------------------
-- RLS policies
-- ---------------------------------------------------------------------------

-- students
drop policy if exists "Approved members can view students of their library"
  on public.students;
create policy "Approved members can view students of their library"
  on public.students for select
  using (public.is_approved_library_member(students.library_id));

drop policy if exists "Approved staff can insert students"
  on public.students;
create policy "Approved staff can insert students"
  on public.students for insert
  with check (public.library_write_access(students.library_id));

drop policy if exists "Approved staff can update students"
  on public.students;
create policy "Approved staff can update students"
  on public.students for update
  using (public.library_write_access(students.library_id))
  with check (public.library_write_access(students.library_id));

-- No DELETE policy: students are deactivated (status = 'inactive') so their
-- allocation and (Phase 3) fee history is preserved.

-- seats
drop policy if exists "Approved members can view seats of their library"
  on public.seats;
create policy "Approved members can view seats of their library"
  on public.seats for select
  using (public.is_approved_library_member(seats.library_id));

drop policy if exists "Approved staff can insert seats"
  on public.seats;
create policy "Approved staff can insert seats"
  on public.seats for insert
  with check (public.library_write_access(seats.library_id));

drop policy if exists "Approved staff can update seats"
  on public.seats;
create policy "Approved staff can update seats"
  on public.seats for update
  using (public.library_write_access(seats.library_id))
  with check (public.library_write_access(seats.library_id));

-- No DELETE policy: seats are disabled, never deleted, so allocation history
-- stays meaningful.

-- seat_allocations: readable history; writes only through the RPCs above.
drop policy if exists "Approved members can view allocations of their library"
  on public.seat_allocations;
create policy "Approved members can view allocations of their library"
  on public.seat_allocations for select
  using (public.is_approved_library_member(seat_allocations.library_id));
