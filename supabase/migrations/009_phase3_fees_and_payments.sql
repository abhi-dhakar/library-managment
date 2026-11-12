-- Phase 3 — Fee & Payment Management
-- Financial records are immutable except fee details; all writes use trusted RPCs.

create table if not exists public.fee_records (
  id uuid primary key default gen_random_uuid(),
  library_id uuid not null references public.libraries(id) on delete restrict,
  student_id uuid not null references public.students(id) on delete restrict,
  fee_type text not null,
  billing_month integer not null,
  billing_year integer not null,
  amount numeric(12,2) not null,
  fee_date date not null default current_date,
  notes text not null default '',
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  constraint fee_records_type_check check (fee_type in ('Monthly', 'Admission', 'Other')),
  constraint fee_records_month_check check (billing_month between 1 and 12),
  constraint fee_records_year_check check (billing_year between 2000 and 2200),
  constraint fee_records_amount_check check (amount > 0)
);

create table if not exists public.payments (
  id uuid primary key default gen_random_uuid(),
  library_id uuid not null references public.libraries(id) on delete restrict,
  student_id uuid not null references public.students(id) on delete restrict,
  fee_record_id uuid not null references public.fee_records(id) on delete restrict,
  amount numeric(12,2) not null,
  payment_method text not null,
  payment_date date not null default current_date,
  notes text not null default '',
  created_at timestamptz not null default now(),
  constraint payments_method_check check (payment_method in ('Cash', 'UPI', 'Bank')),
  constraint payments_amount_check check (amount > 0)
);

create index if not exists fee_records_library_student_cycle_idx
  on public.fee_records (library_id, student_id, billing_year desc, billing_month desc);
create index if not exists payments_library_date_idx
  on public.payments (library_id, payment_date desc);
create index if not exists payments_fee_record_idx on public.payments (fee_record_id);

alter table public.fee_records enable row level security;
alter table public.payments enable row level security;

drop policy if exists fee_records_member_read on public.fee_records;
create policy fee_records_member_read on public.fee_records
  for select to authenticated using (public.is_approved_library_member(library_id));
drop policy if exists payments_member_read on public.payments;
create policy payments_member_read on public.payments
  for select to authenticated using (public.is_approved_library_member(library_id));
-- Deliberately no direct write privileges or policies: all changes go through RPCs.
revoke all on public.fee_records, public.payments from public, anon, authenticated;
grant select on public.fee_records, public.payments to authenticated;

drop trigger if exists trg_fee_records_updated_at on public.fee_records;
create trigger trg_fee_records_updated_at before update on public.fee_records
  for each row execute function public.set_updated_at();

create or replace function public.create_fee_record(
  p_library_id uuid, p_student_id uuid, p_fee_type text,
  p_billing_month integer, p_billing_year integer, p_amount numeric,
  p_fee_date date default current_date, p_notes text default ''
) returns jsonb
language plpgsql security definer set search_path = public, pg_catalog set row_security = off
as $$
declare v_id uuid;
begin
  perform public.assert_library_write_access(p_library_id);
  if not exists (select 1 from public.students s where s.id = p_student_id and s.library_id = p_library_id) then
    raise exception 'Student does not belong to this library';
  end if;
  if p_fee_type not in ('Monthly', 'Admission', 'Other') then raise exception 'Invalid fee type'; end if;
  if p_billing_month not between 1 and 12 or p_billing_year not between 2000 and 2200 then raise exception 'Invalid billing month or year'; end if;
  if p_amount is null or p_amount <= 0 then raise exception 'Fee amount must be greater than zero'; end if;
  insert into public.fee_records(library_id, student_id, fee_type, billing_month, billing_year, amount, fee_date, notes)
  values (p_library_id, p_student_id, p_fee_type, p_billing_month, p_billing_year, p_amount, coalesce(p_fee_date, current_date), trim(coalesce(p_notes, '')))
  returning id into v_id;
  return jsonb_build_object('id', v_id);
end;
$$;

create or replace function public.update_fee_record(
  p_fee_record_id uuid, p_fee_type text, p_billing_month integer,
  p_billing_year integer, p_amount numeric, p_fee_date date, p_notes text default ''
) returns jsonb
language plpgsql security definer set search_path = public, pg_catalog set row_security = off
as $$
declare v_fee public.fee_records%rowtype; v_paid numeric(12,2);
begin
  select * into v_fee from public.fee_records where id = p_fee_record_id for update;
  if not found then raise exception 'Fee record not found'; end if;
  perform public.assert_library_write_access(v_fee.library_id);
  if p_fee_type not in ('Monthly', 'Admission', 'Other') then raise exception 'Invalid fee type'; end if;
  if p_billing_month not between 1 and 12 or p_billing_year not between 2000 and 2200 then raise exception 'Invalid billing month or year'; end if;
  if p_amount is null or p_amount <= 0 then raise exception 'Fee amount must be greater than zero'; end if;
  select coalesce(sum(amount), 0) into v_paid from public.payments where fee_record_id = p_fee_record_id;
  if p_amount < v_paid then raise exception 'Fee amount cannot be less than payments already recorded'; end if;
  update public.fee_records set fee_type = p_fee_type, billing_month = p_billing_month,
    billing_year = p_billing_year, amount = p_amount, fee_date = p_fee_date,
    notes = trim(coalesce(p_notes, '')) where id = p_fee_record_id;
  return jsonb_build_object('id', p_fee_record_id);
end;
$$;

create or replace function public.record_payment(
  p_library_id uuid, p_student_id uuid, p_fee_record_id uuid,
  p_amount numeric, p_payment_method text, p_payment_date date default current_date,
  p_notes text default ''
) returns jsonb
language plpgsql security definer set search_path = public, pg_catalog set row_security = off
as $$
declare v_fee public.fee_records%rowtype; v_paid numeric(12,2); v_id uuid;
begin
  perform public.assert_library_write_access(p_library_id);
  select * into v_fee from public.fee_records where id = p_fee_record_id for update;
  if not found or v_fee.library_id <> p_library_id or v_fee.student_id <> p_student_id then
    raise exception 'Fee record does not belong to this student and library';
  end if;
  if not exists (select 1 from public.students s where s.id = p_student_id and s.library_id = p_library_id) then
    raise exception 'Student does not belong to this library';
  end if;
  if p_amount is null or p_amount <= 0 then raise exception 'Payment amount must be greater than zero'; end if;
  if p_payment_method not in ('Cash', 'UPI', 'Bank') then raise exception 'Invalid payment method'; end if;
  select coalesce(sum(amount), 0) into v_paid from public.payments where fee_record_id = p_fee_record_id;
  if v_paid + p_amount > v_fee.amount then raise exception 'Payment exceeds the remaining fee balance'; end if;
  insert into public.payments(library_id, student_id, fee_record_id, amount, payment_method, payment_date, notes)
  values (p_library_id, p_student_id, p_fee_record_id, p_amount, p_payment_method, coalesce(p_payment_date, current_date), trim(coalesce(p_notes, '')))
  returning id into v_id;
  return jsonb_build_object('id', v_id);
end;
$$;

create or replace function public.student_fee_ledger(
  p_library_id uuid, p_student_id uuid, p_billing_month integer default null, p_billing_year integer default null
) returns jsonb
language plpgsql stable security definer set search_path = public, pg_catalog set row_security = off
as $$
begin
  if not public.is_approved_library_member(p_library_id) then raise exception 'You do not have permission to view this library'; end if;
  if not exists (select 1 from public.students s where s.id = p_student_id and s.library_id = p_library_id) then raise exception 'Student does not belong to this library'; end if;
  return coalesce((
    select jsonb_agg(jsonb_build_object(
      'id', f.id, 'library_id', f.library_id, 'student_id', f.student_id, 'fee_type', f.fee_type,
      'billing_month', f.billing_month, 'billing_year', f.billing_year, 'amount', f.amount,
      'fee_date', f.fee_date, 'notes', f.notes, 'created_at', f.created_at,
      'paid', coalesce(x.paid, 0), 'remaining', f.amount - coalesce(x.paid, 0),
      'status', case when coalesce(x.paid, 0) = 0 then 'Pending' when x.paid >= f.amount then 'Paid' else 'Partially Paid' end,
      'payments', coalesce(x.rows, '[]'::jsonb)
    ) order by f.billing_year desc, f.billing_month desc, f.fee_date desc)
    from public.fee_records f
    left join lateral (
      select sum(p.amount) as paid, jsonb_agg(jsonb_build_object('id', p.id, 'amount', p.amount,
        'payment_method', p.payment_method, 'payment_date', p.payment_date, 'notes', p.notes,
        'created_at', p.created_at) order by p.payment_date desc, p.created_at desc) as rows
      from public.payments p where p.fee_record_id = f.id
    ) x on true
    where f.library_id = p_library_id and f.student_id = p_student_id
      and (p_billing_month is null or f.billing_month = p_billing_month)
      and (p_billing_year is null or f.billing_year = p_billing_year)
  ), '[]'::jsonb);
end;
$$;

create or replace function public.fee_overview(p_library_id uuid) returns jsonb
language plpgsql stable security definer set search_path = public, pg_catalog set row_security = off
as $$
declare v_today date := current_date; v_month_start date := date_trunc('month', current_date)::date;
begin
  if not public.is_approved_library_member(p_library_id) then raise exception 'You do not have permission to view this library'; end if;
  return jsonb_build_object(
    'today_collection', (select coalesce(sum(amount),0) from public.payments where library_id=p_library_id and payment_date=v_today),
    'month_collection', (select coalesce(sum(amount),0) from public.payments where library_id=p_library_id and payment_date>=v_month_start and payment_date < (v_month_start + interval '1 month')),
    'total_pending', (select coalesce(sum(f.amount-coalesce(p.paid,0)),0) from public.fee_records f left join (select fee_record_id,sum(amount) paid from public.payments group by fee_record_id) p on p.fee_record_id=f.id where f.library_id=p_library_id),
    'students_pending', (select count(distinct f.student_id) from public.fee_records f left join (select fee_record_id,sum(amount) paid from public.payments group by fee_record_id) p on p.fee_record_id=f.id where f.library_id=p_library_id and f.amount>coalesce(p.paid,0)),
    'cash_collection', (select coalesce(sum(amount),0) from public.payments where library_id=p_library_id and payment_date>=v_month_start and payment_date < (v_month_start + interval '1 month') and payment_method='Cash'),
    'online_collection', (select coalesce(sum(amount),0) from public.payments where library_id=p_library_id and payment_date>=v_month_start and payment_date < (v_month_start + interval '1 month') and payment_method in ('UPI','Bank'))
  );
end;
$$;

grant execute on function public.create_fee_record(uuid,uuid,text,integer,integer,numeric,date,text) to authenticated;
grant execute on function public.update_fee_record(uuid,text,integer,integer,numeric,date,text) to authenticated;
grant execute on function public.record_payment(uuid,uuid,uuid,numeric,text,date,text) to authenticated;
grant execute on function public.student_fee_ledger(uuid,uuid,integer,integer) to authenticated;
grant execute on function public.fee_overview(uuid) to authenticated;
