-- Phase 3 follow-up — monthly fees are generated from each student's saved
-- monthly_fee and fee_due_day; owners record payments rather than adding dues.

create or replace function public.ensure_monthly_fee_records(p_library_id uuid)
returns jsonb
language plpgsql
security definer
set search_path = public, pg_catalog
set row_security = off
as $$
declare
  v_student public.students%rowtype;
  v_cycle date;
  v_start date;
  v_created integer := 0;
  v_students integer := 0;
begin
  if not public.is_approved_library_member(p_library_id) then
    raise exception 'You do not have permission to view this library';
  end if;

  -- Serialize generation per library so simultaneous dashboard/fees loads
  -- cannot create duplicate monthly rows for the same billing cycle.
  perform pg_advisory_xact_lock(hashtextextended(p_library_id::text, 0));

  for v_student in
    select * from public.students s
    where s.library_id = p_library_id
      and s.status = 'active'
      and s.monthly_fee is not null
      and s.monthly_fee > 0
      and s.joined_on <= current_date
  loop
    v_students := v_students + 1;
    v_start := greatest(date_trunc('month', v_student.joined_on)::date, date '2000-01-01');

    for v_cycle in
      select generate_series(v_start, date_trunc('month', current_date)::date, interval '1 month')::date
    loop
      if not exists (
        select 1 from public.fee_records f
        where f.library_id = p_library_id
          and f.student_id = v_student.id
          and f.fee_type = 'Monthly'
          and f.billing_month = extract(month from v_cycle)::integer
          and f.billing_year = extract(year from v_cycle)::integer
      ) then
        insert into public.fee_records (
          library_id, student_id, fee_type, billing_month, billing_year,
          amount, fee_date, notes
        ) values (
          p_library_id, v_student.id, 'Monthly',
          extract(month from v_cycle)::integer,
          extract(year from v_cycle)::integer,
          v_student.monthly_fee,
          make_date(extract(year from v_cycle)::integer,
                    extract(month from v_cycle)::integer,
                    coalesce(v_student.fee_due_day, 1)),
          'Automatically generated from student monthly fee'
        );
        v_created := v_created + 1;
      end if;
    end loop;
  end loop;

  return jsonb_build_object('created_count', v_created, 'students_checked', v_students);
end;
$$;

grant execute on function public.ensure_monthly_fee_records(uuid) to authenticated;

-- Seed the current billing cycle in the same transaction as student creation.
-- The ensure RPC fills any earlier cycles on the next Fees/dashboard read.
create or replace function public.seed_new_student_monthly_fee()
returns trigger
language plpgsql
security definer
set search_path = public, pg_catalog
set row_security = off
as $$
begin
  if new.status = 'active'
     and new.monthly_fee is not null
     and new.monthly_fee > 0
     and new.joined_on <= current_date then
    perform pg_advisory_xact_lock(hashtextextended(new.library_id::text, 0));
    if not exists (
      select 1 from public.fee_records f
      where f.library_id = new.library_id
        and f.student_id = new.id
        and f.fee_type = 'Monthly'
        and f.billing_month = extract(month from current_date)::integer
        and f.billing_year = extract(year from current_date)::integer
    ) then
      insert into public.fee_records (
        library_id, student_id, fee_type, billing_month, billing_year,
        amount, fee_date, notes
      ) values (
        new.library_id, new.id, 'Monthly',
        extract(month from current_date)::integer,
        extract(year from current_date)::integer,
        new.monthly_fee,
        make_date(extract(year from current_date)::integer,
                  extract(month from current_date)::integer,
                  coalesce(new.fee_due_day, 1)),
        'Automatically generated from student monthly fee'
      );
    end if;
  end if;
  return new;
end;
$$;
revoke all on function public.seed_new_student_monthly_fee() from public, anon, authenticated;
drop trigger if exists trg_students_seed_monthly_fee on public.students;
create trigger trg_students_seed_monthly_fee
  after insert on public.students
  for each row execute function public.seed_new_student_monthly_fee();

-- Generate dues before calculating dashboard totals, keeping those totals
-- correct even if the owner opens the dashboard before the Fees screen.
create or replace function public.fee_overview(p_library_id uuid) returns jsonb
language plpgsql security definer
set search_path = public, pg_catalog
set row_security = off
as $$
declare
  v_today date := current_date;
  v_month_start date := date_trunc('month', current_date)::date;
begin
  if not public.is_approved_library_member(p_library_id) then
    raise exception 'You do not have permission to view this library';
  end if;

  perform public.ensure_monthly_fee_records(p_library_id);

  return jsonb_build_object(
    'today_collection', (select coalesce(sum(amount), 0) from public.payments where library_id = p_library_id and payment_date = v_today),
    'month_collection', (select coalesce(sum(amount), 0) from public.payments where library_id = p_library_id and payment_date >= v_month_start and payment_date < (v_month_start + interval '1 month')),
    'total_pending', (select coalesce(sum(f.amount - coalesce(p.paid, 0)), 0) from public.fee_records f left join (select fee_record_id, sum(amount) paid from public.payments group by fee_record_id) p on p.fee_record_id = f.id where f.library_id = p_library_id),
    'students_pending', (select count(distinct f.student_id) from public.fee_records f left join (select fee_record_id, sum(amount) paid from public.payments group by fee_record_id) p on p.fee_record_id = f.id where f.library_id = p_library_id and f.amount > coalesce(p.paid, 0)),
    'cash_collection', (select coalesce(sum(amount), 0) from public.payments where library_id = p_library_id and payment_date >= v_month_start and payment_date < (v_month_start + interval '1 month') and payment_method = 'Cash'),
    'online_collection', (select coalesce(sum(amount), 0) from public.payments where library_id = p_library_id and payment_date >= v_month_start and payment_date < (v_month_start + interval '1 month') and payment_method in ('UPI', 'Bank'))
  );
end;
$$;

grant execute on function public.fee_overview(uuid) to authenticated;
