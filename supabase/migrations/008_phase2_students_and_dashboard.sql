-- Phase 2.5 / 2.6 — Student management and dashboard counts
--
-- 2.5 Student management
--   * students gains departure bookkeeping (`deactivated_at`,
--     `deactivation_reason`) — a student is NEVER deleted, so the Phase 3 fee
--     ledger and the seat allocation history stay intact.
--   * `deactivate_student()` sets the status and optionally releases every
--     active seat in the same transaction (rows are stamped, not deleted).
--   * `activate_student()` brings a student back.
--   * `transfer_student_batch()` moves a student's allocation to another batch
--     (and seat) atomically — release + allocate in one transaction.
--
-- 2.6 Dashboard counts
--   * `library_overview()` returns seat counts, student counts and per-batch
--     counts in one call.
--   * COUNT SEMANTICS (project.md 2.6 asks for this to be defined):
--       - student counts are UNIQUE STUDENT RECORDS, by students.status;
--       - seat counts are per physical seat;
--       - because one student can hold a seat in more than one batch, each
--         batch reports BOTH `active_allocations` (student+seat+batch pairs, a
--         student in two batches counts twice) and `assigned_students`
--         (unique active students whose home batch is that batch).
--
-- Apply after 007_phase2_seats_and_allocations.sql.

-- ---------------------------------------------------------------------------
-- students: departure bookkeeping
-- ---------------------------------------------------------------------------

alter table public.students
  add column if not exists deactivated_at timestamptz,
  add column if not exists deactivation_reason text not null default '';

comment on column public.students.deactivated_at is
  'When the student left. Set automatically when the status becomes inactive.';
comment on column public.students.deactivation_reason is
  'Why the student left (owner supplied). Never a hard delete: history is kept.';
comment on column public.students.status is
  'active | inactive. Inactive students keep their allocation and fee history.';

-- Keeps the bookkeeping consistent even when a client updates the status
-- directly instead of going through the RPCs.
create or replace function public.students_sync_status_bookkeeping()
returns trigger
language plpgsql
as $$
begin
  if new.status = 'inactive' and new.deactivated_at is null then
    new.deactivated_at := now();
  end if;

  if new.status = 'active' then
    new.deactivated_at := null;
    new.deactivation_reason := '';
  end if;

  return new;
end;
$$;

drop trigger if exists trg_students_sync_status_bookkeeping on public.students;
create trigger trg_students_sync_status_bookkeeping
  before insert or update on public.students
  for each row execute function public.students_sync_status_bookkeeping();

-- ---------------------------------------------------------------------------
-- Trusted RPC: deactivate / activate a student
-- ---------------------------------------------------------------------------

create or replace function public.deactivate_student(
  p_student_id uuid,
  p_release_seats boolean default true,
  p_reason text default ''
) returns jsonb
language plpgsql
security definer
set search_path = public, pg_catalog
set row_security = off
as $$
declare
  v_student public.students%rowtype;
  v_released integer := 0;
begin
  select * into v_student from public.students where id = p_student_id;
  if not found then
    raise exception 'Student not found';
  end if;

  perform public.assert_library_write_access(v_student.library_id);

  update public.students
  set status = 'inactive',
      deactivation_reason = trim(coalesce(p_reason, ''))
  where id = p_student_id;

  -- Release the seats in the same transaction so the matrix cannot show a
  -- departed student. The rows are stamped, never deleted.
  if coalesce(p_release_seats, true) then
    update public.seat_allocations
    set released_at = now(),
        released_by = auth.uid(),
        release_reason = 'student deactivated'
    where student_id = p_student_id
      and released_at is null;

    get diagnostics v_released = row_count;
  end if;

  return jsonb_build_object(
    'student_id', p_student_id,
    'status', 'inactive',
    'released_allocations', v_released
  );
end;
$$;

create or replace function public.activate_student(
  p_student_id uuid
) returns jsonb
language plpgsql
security definer
set search_path = public, pg_catalog
set row_security = off
as $$
declare
  v_student public.students%rowtype;
begin
  select * into v_student from public.students where id = p_student_id;
  if not found then
    raise exception 'Student not found';
  end if;

  perform public.assert_library_write_access(v_student.library_id);

  update public.students
  set status = 'active'
  where id = p_student_id;

  return jsonb_build_object(
    'student_id', p_student_id,
    'status', 'active',
    'active_allocations', (
      select count(*) from public.seat_allocations a
      where a.student_id = p_student_id and a.released_at is null
    )
  );
end;
$$;

-- ---------------------------------------------------------------------------
-- Trusted RPC: move a student to another batch (and seat)
-- ---------------------------------------------------------------------------

create or replace function public.transfer_student_batch(
  p_allocation_id uuid,
  p_new_batch_id uuid,
  p_new_seat_id uuid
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

  if v_allocation.batch_id = p_new_batch_id
     and v_allocation.seat_id = p_new_seat_id then
    raise exception 'The student is already in that batch on that seat';
  end if;

  -- The student may already hold a seat in the target batch; that is a
  -- conflict the unique index would reject with a raw error, so say it here.
  if exists (
    select 1 from public.seat_allocations a
    where a.student_id = v_allocation.student_id
      and a.batch_id = p_new_batch_id
      and a.released_at is null
      and a.id <> p_allocation_id
  ) then
    raise exception 'The student already has a seat in the target batch';
  end if;

  update public.seat_allocations
  set released_at = now(),
      released_by = auth.uid(),
      release_reason = 'batch transfer'
  where id = p_allocation_id;

  v_new_allocation_id := public.allocate_seat_internal(
    v_allocation.library_id,
    p_new_seat_id,
    v_allocation.student_id,
    p_new_batch_id,
    v_allocation.started_on,
    auth.uid()
  );

  return jsonb_build_object(
    'allocation_id', v_new_allocation_id,
    'released_allocation_id', p_allocation_id,
    'batch_id', p_new_batch_id,
    'seat_id', p_new_seat_id
  );
end;
$$;

-- ---------------------------------------------------------------------------
-- Trusted RPC: dashboard overview (Phase 2.6)
-- ---------------------------------------------------------------------------

create or replace function public.library_overview(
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
    'seats', (
      select jsonb_build_object(
        'total', count(*),
        'active', count(*) filter (where s.is_active),
        'disabled', count(*) filter (where not s.is_active),
        'occupied', count(*) filter (
          where s.is_active and exists (
            select 1 from public.seat_allocations a
            where a.seat_id = s.id and a.released_at is null
          )
        ),
        'available', count(*) filter (
          where s.is_active and not exists (
            select 1 from public.seat_allocations a
            where a.seat_id = s.id and a.released_at is null
          )
        )
      )
      from public.seats s
      where s.library_id = p_library_id
    ),
    'students', (
      select jsonb_build_object(
        'total', count(*),
        'active', count(*) filter (where st.status = 'active'),
        'inactive', count(*) filter (where st.status <> 'active')
      )
      from public.students st
      where st.library_id = p_library_id
    ),
    'active_allocations', (
      select count(*) from public.seat_allocations a
      where a.library_id = p_library_id and a.released_at is null
    ),
    'batches', coalesce((
      select jsonb_agg(
        jsonb_build_object(
          'batch_id', b.id,
          'name', b.name,
          'start_time', b.start_time,
          'end_time', b.end_time,
          'is_active', b.is_active,
          'capacity', b.capacity,
          'active_allocations', (
            select count(*) from public.seat_allocations a
            where a.batch_id = b.id and a.released_at is null
          ),
          'assigned_students', (
            select count(*) from public.students st
            where st.batch_id = b.id and st.status = 'active'
          )
        )
        order by b.start_time
      )
      from public.batches b
      where b.library_id = p_library_id
    ), '[]'::jsonb),
    'recent_students', coalesce((
      select jsonb_agg(
        jsonb_build_object(
          'id', r.id,
          'full_name', r.full_name,
          'mobile', r.mobile,
          'status', r.status,
          'joined_on', r.joined_on
        )
        order by r.created_at desc
      )
      from (
        select s.id, s.full_name, s.mobile, s.status, s.joined_on, s.created_at
        from public.students s
        where s.library_id = p_library_id
        order by s.created_at desc
        limit 5
      ) r
    ), '[]'::jsonb)
  ) into v_result;

  return v_result;
end;
$$;

-- ---------------------------------------------------------------------------
-- Grants
-- ---------------------------------------------------------------------------

grant execute on function public.deactivate_student(uuid, boolean, text) to authenticated;
grant execute on function public.activate_student(uuid) to authenticated;
grant execute on function public.transfer_student_batch(uuid, uuid, uuid) to authenticated;
grant execute on function public.library_overview(uuid) to authenticated;

comment on function public.deactivate_student(uuid, boolean, text) is
  'Soft-deletes a student (never a hard delete) and optionally releases their seats in the same transaction.';
comment on function public.transfer_student_batch(uuid, uuid, uuid) is
  'Moves a student''s active allocation to another batch and seat atomically.';
comment on function public.library_overview(uuid) is
  'Dashboard counts: seats, students (unique records) and per-batch allocation/student counts.';
