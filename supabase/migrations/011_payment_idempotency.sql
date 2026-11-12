-- Phase 4 — protect payment recording from retries/double submission.
-- Existing historical payments receive distinct keys; clients must reuse a key
-- when retrying the same payment operation.

alter table public.payments add column if not exists idempotency_key uuid;
update public.payments set idempotency_key = gen_random_uuid() where idempotency_key is null;
alter table public.payments alter column idempotency_key set default gen_random_uuid();
alter table public.payments alter column idempotency_key set not null;
create unique index if not exists payments_idempotency_key_uidx
  on public.payments (idempotency_key);

-- Replace the old overload rather than leaving a callable RPC that bypasses
-- idempotency. Existing callers can omit the final arg and get a new key.
drop function if exists public.record_payment(uuid, uuid, uuid, numeric, text, date, text);

create or replace function public.record_payment(
  p_library_id uuid,
  p_student_id uuid,
  p_fee_record_id uuid,
  p_amount numeric,
  p_payment_method text,
  p_payment_date date default current_date,
  p_notes text default '',
  p_idempotency_key uuid default gen_random_uuid()
) returns jsonb
language plpgsql
security definer
set search_path = public, pg_catalog
set row_security = off
as $$
declare
  v_fee public.fee_records%rowtype;
  v_existing public.payments%rowtype;
  v_paid numeric(12,2);
  v_id uuid;
  v_date date := coalesce(p_payment_date, current_date);
  v_notes text := trim(coalesce(p_notes, ''));
begin
  perform public.assert_library_write_access(p_library_id);
  if p_idempotency_key is null then raise exception 'Payment request key is required'; end if;

  -- Serializes retries sharing a key, including requests that accidentally
  -- point at different fee rows.
  perform pg_advisory_xact_lock(hashtextextended(p_idempotency_key::text, 0));
  select * into v_existing from public.payments where idempotency_key = p_idempotency_key;
  if found then
    if v_existing.library_id = p_library_id
       and v_existing.student_id = p_student_id
       and v_existing.fee_record_id = p_fee_record_id
       and v_existing.amount = p_amount
       and v_existing.payment_method = p_payment_method
       and v_existing.payment_date = v_date
       and v_existing.notes = v_notes then
      return jsonb_build_object('id', v_existing.id, 'duplicate', true);
    end if;
    raise exception 'Payment request key was already used for a different payment';
  end if;

  select * into v_fee from public.fee_records where id = p_fee_record_id for update;
  if not found or v_fee.library_id <> p_library_id or v_fee.student_id <> p_student_id then
    raise exception 'Fee record does not belong to this student and library';
  end if;
  if not exists (
    select 1 from public.students s
    where s.id = p_student_id and s.library_id = p_library_id
  ) then raise exception 'Student does not belong to this library'; end if;
  if p_amount is null or p_amount <= 0 then raise exception 'Payment amount must be greater than zero'; end if;
  if p_payment_method not in ('Cash', 'UPI', 'Bank') then raise exception 'Invalid payment method'; end if;

  select coalesce(sum(amount), 0) into v_paid
  from public.payments where fee_record_id = p_fee_record_id;
  if v_paid + p_amount > v_fee.amount then
    raise exception 'Payment exceeds the remaining fee balance';
  end if;

  insert into public.payments (
    library_id, student_id, fee_record_id, amount, payment_method,
    payment_date, notes, idempotency_key
  ) values (
    p_library_id, p_student_id, p_fee_record_id, p_amount, p_payment_method,
    v_date, v_notes, p_idempotency_key
  ) returning id into v_id;

  return jsonb_build_object('id', v_id, 'duplicate', false);
end;
$$;

revoke all on function public.record_payment(uuid, uuid, uuid, numeric, text, date, text, uuid)
  from public, anon;
grant execute on function public.record_payment(uuid, uuid, uuid, numeric, text, date, text, uuid)
  to authenticated;
