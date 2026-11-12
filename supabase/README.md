# Supabase backend — Phases 1–3 (onboarding, library, seats, fees)

This folder contains the database migrations for the shared Supabase backend
used by the Flutter owner app (`my_library`) and (later) the Next.js Super
Admin website (`admin_library`).

## Migrations

Apply these in order to your Supabase project (via the Supabase CLI or the
SQL Editor in the Supabase Dashboard):

| Migration | Purpose |
|-----------|---------|
| `001_initial_schema.sql` | `profiles`, `libraries`, `library_members`, `admin_users` tables; indexes/FKs; RLS policies; `register_owner` and `set_member_approval_status` security-definer functions. |
| `002_approval_enforcement.sql` | Phase 1.3: gates protected reads on `approval_status = 'approved'` so a previously issued session cannot bypass suspension. |
| `003_google_oauth_auth.sql` | Phase 1.5: Google OAuth replaces phone OTP — adds `profiles.email` / `profiles.avatar_url`, optional unique contact `mobile`, redefines `register_owner(text)` to read the identity from `auth.users`, and adds `set_profile_contact_mobile`. |
| `004_fix_rls_policy_recursion.sql` | Replaces self-referencing policy subqueries with `is_approved_library_member()` / `is_platform_admin()` helpers. |
| `005_phase2_library_profile.sql` | Phase 2.1: library profile columns (address, contact, operating hours, seat capacity, fee defaults) + constraints, `set_updated_at()`, the `library_write_access()` / `is_library_owner()` / `assert_library_write_access()` helpers, and the approved-staff UPDATE policy on `libraries`. |
| `006_phase2_batches.sql` | Phase 2.2: `batches` table, RLS, non-overlapping active batches, and no deletion of a batch that is in use. |
| `007_phase2_seats_and_allocations.sql` | Phase 2.3/2.4: `students`, `seats`, `seat_allocations` tables, RLS, no-double-booking indexes, and the `allocate_seat` / `transfer_seat` / `release_seat` / `generate_seats` / `seat_matrix` RPCs. |
| `008_phase2_students_and_dashboard.sql` | Phase 2.5/2.6: student departure bookkeeping (`deactivated_at`, `deactivation_reason` + the trigger that keeps them in sync with `status`), and the `deactivate_student` / `activate_student` / `transfer_student_batch` / `library_overview` RPCs. |
| `009_phase3_fees_and_payments.sql` | Phase 3: numeric `fee_records` and append-only `payments`, approved-member RLS reads, validated trusted write RPCs, student fee ledger and fee dashboard summary. |
| `010_recurring_student_monthly_fees.sql` | Generates monthly dues from each student’s saved `monthly_fee` / `fee_due_day` at creation and idempotently fills any missed billing cycles before fee/dashboard reads. |
| `011_payment_idempotency.sql` | Adds unique request keys for payment writes so retries return the original payment instead of recording a duplicate. |

### Apply via Supabase CLI

```bash
# Log in and link your project
supabase login
supabase link --project-ref <project-ref>

# Reset local / apply to remote
supabase db reset
# or, to apply only new migrations to a remote project:
supabase db push
```

### Apply via SQL Editor

Open the Supabase Dashboard → SQL Editor and paste each migration file in
order (`001` … `010`), running them one at a time.

## Google OAuth provider setup

Authentication is Google-only (no SMS OTP, no passwords):

1. Google Cloud console → Credentials → OAuth client ID (Web application) with
   authorized redirect URI `https://<project-ref>.supabase.co/auth/v1/callback`.
2. Supabase dashboard → Authentication → Providers → **Google**: enable and add
   the Client ID / Client Secret (keep the secret in Supabase only — never in
   the Flutter app).
3. Supabase dashboard → Authentication → URL Configuration → Redirect URLs: add
   `mylibrary://login-callback` (matches `AUTH_REDIRECT_URL` and the Android
   manifest intent filter).
4. Phone / SMS provider can be disabled; it is no longer used.

## Schema overview

| Table | Purpose |
|-------|---------|
| `profiles` | Owner profile linked to Supabase Auth user (`id = auth.users.id`, `full_name`, `email`, `avatar_url`, optional unique `mobile`). |
| `libraries` | Library records: `name`, plus Phase 2.1 `address`, `contact_mobile`, `opening_time`, `closing_time`, `total_seat_capacity`, `default_monthly_fee`, `default_fee_due_day`. |
| `library_members` | Membership linking user ↔ library with `role` and `approval_status` (`pending`\|`approved`\|`rejected`\|`suspended`). Unique `(library_id, user_id)`. |
| `admin_users` | Platform administrators; provisioned securely (no public registration). |
| `batches` | Phase 2.2: configurable daily time slots (`name`, `start_time`, `end_time`, `is_active`, optional `capacity`). Unique name per library; active batches may not overlap. |
| `seats` | Phase 2.3: physical seats. Unique `label` per library, `is_active`, optional `batch_id` restriction. |
| `students` | Phase 2.3 prerequisite (extended in 2.5): student record, unique mobile per library, `status = active\|inactive`. |
| `seat_allocations` | Phase 2.3/2.4: append-only allocation history. One active row per `(seat, batch)` and per `(student, batch)`. |

### Seat sharing policy

Seats are **shared between batches** (see `project.md` 2.2). Because active
batches cannot overlap in time, one active allocation per seat + batch is
enough to make double-booking impossible, while the same chair can still serve
a morning and an evening student. Seat states are derived, never stored:
`disabled` (`seats.is_active = false`), `occupied` (has an active allocation),
`available` (otherwise).

## Trusted backend functions (database, not Edge Functions)

These run with `SECURITY DEFINER` and derive identity from `auth.uid()` — the
Flutter app never supplies `user_id`, `role`, `approval_status`, or
`library_id`.

- `register_owner(p_library_name)` — creates the profile, library, and a
  `pending` membership for the verified session user. Owner name, email and
  avatar are read from `auth.users` (Google identity), so they cannot be forged
  by the client.
- `set_profile_contact_mobile(p_mobile)` — stores the signed-in owner's optional
  contact number (profile data, not an auth factor) with uniqueness enforced.
- `set_member_approval_status(p_library_id, p_user_id, p_approval_status,
  p_rejection_reason)` — admin-only; approve/reject/suspend a member. Caller
  must be a row in `admin_users`.

Phase 2 functions:

- `allocate_seat(p_library_id, p_seat_id, p_student_id, p_batch_id,
  p_started_on)` — validates that the seat, the student and the batch all
  belong to the caller's library, that the seat is enabled and not reserved for
  another batch, that the student and batch are active, that the batch is not
  full, and that neither the seat nor the student is already booked in that
  batch. Then inserts one allocation row.
- `transfer_seat(p_allocation_id, p_new_seat_id, p_started_on)` — releases the
  current allocation (reason `transferred`) and allocates the new seat in the
  same transaction, so the history keeps both rows.
- `release_seat(p_allocation_id, p_reason)` — stamps `released_at`,
  `released_by` and `release_reason`. Rows are never deleted or overwritten.
- `generate_seats(p_library_id, p_count, p_prefix, p_start_number,
  p_batch_id, p_padding)` — bulk creation. Skips labels that already exist and
  refuses to exceed `libraries.total_seat_capacity`.
- `seat_matrix(p_library_id)` — returns every seat with its active allocations
  (student and batch details included) plus the occupancy counts, so the
  matrix screen needs one round trip. Refuses callers who are not an approved
  member of that library.
- `library_write_access(p_library_id)` / `is_library_owner(p_library_id)` —
  approved-member helpers used by the RLS write policies; `viewer` members can
  read but never write.
- `deactivate_student(p_student_id, p_release_seats, p_reason)` — Phase 2.5.
  Soft-deletes a student: sets `status = 'inactive'`, stores the reason, and
  (by default) releases every active seat in the same transaction by stamping
  the allocation rows. Returns how many allocations were released. **There is
  no hard delete for a student**, so the seat history and the Phase 3 fee
  ledger survive a departure.
- `activate_student(p_student_id)` — brings a student back and clears the
  departure bookkeeping. The student then needs a seat again.
- `transfer_student_batch(p_allocation_id, p_new_batch_id, p_new_seat_id)` —
  Phase 2.5. Moves a student to another batch and seat atomically (release +
  allocate), re-validating that the seat, the student and the batch belong to
  the caller's library and that the target is free. Refuses the same
  batch-and-seat combination and a target batch the student already sits in.
- `library_overview(p_library_id)` — Phase 2.6. One call for the dashboard:
  seat counts (total/active/disabled/occupied/available), student counts
  (total/active/inactive as **unique student records**), the active allocation
  count, per-batch `active_allocations` *and* `assigned_students`, and the last
  five students added. Refuses callers who are not an approved member of that
  library.
- `allocate_seat_internal(...)` — shared implementation for allocate and
  transfer; `REVOKE`d from `anon`, `authenticated` and `public` so it can only
  run through those RPCs.
- `create_fee_record(...)` / `update_fee_record(...)` — validate the student and
  library, fee type/cycle/amount, and prevent editing a fee below recorded
  payments.
- `record_payment(...)` — locks the fee row, validates all supplied IDs and
  the method, and rejects overpayment atomically. Payments are not editable or
  deletable.
- `student_fee_ledger(...)` — returns each fee, its payment history, paid and
  remaining totals, and the derived Paid / Partially Paid / Pending status;
  accepts optional billing-month and year filters.
- `fee_overview(p_library_id)` — first ensures monthly dues exist, then returns
  today's and this month's collections, total outstanding balances, number of
  students with dues, and cash/online monthly collections.
- `ensure_monthly_fee_records(p_library_id)` — idempotently creates each
  active student's monthly fee from their `monthly_fee`, `fee_due_day` and
  `joined_on`; insertion seeds the current month's fee immediately. Missed
  cycles are filled on the next Fees/dashboard read, and inactive students
  accrue no new dues.

## Row Level Security (RLS)

RLS is enabled on all private tables. Policies:

- `profiles`: users read/update their own row only.
- `libraries`: readable only by an **approved** member of that library
  (Phase 1.3 enforcement); updatable only by an approved `owner`/`staff` member
  (Phase 2.1). No client INSERT/DELETE.
- `library_members`: a user reads their own row always; reads other members of
  their own library only if the caller is **approved**.
- `admin_users`: readable only by existing admins.
- `batches`, `seats`, `students`, `seat_allocations`: readable by an approved
  member of the same library; `batches`/`seats`/`students` writable by an
  approved `owner`/`staff` member of that library. `seat_allocations` has **no
  write policy at all** — allocation, transfer and release only happen through
  the RPCs above.
- `fee_records` and `payments` are readable only by approved members of the
  same library. Direct client writes are not permitted; trusted RPCs perform
  writes after validating library/student/fee ownership. Payment rows are
  append-only; fee records can be edited only when the new total does not fall
  below payments already received.
- Seats and students are never deleted by a client (they are disabled or
  deactivated), and a batch in use cannot be deleted, so allocation history
  stays meaningful.

Clients cannot insert/update/delete `library_members` directly — only via the
trusted functions above.

## Provision the initial Super Admin

There is no public admin registration. Provision the first platform
administrator through a trusted, controlled process — e.g. insert a row into
`admin_users` for a known Supabase Auth user ID:

```sql
insert into public.admin_users (id, full_name, email)
values ('<auth-user-uuid>', 'Platform Owner', 'admin@example.com');
```

Do not store passwords, OAuth tokens, or any other secret in `admin_users` or any log.

## Backend tests

`supabase/tests/test_backend.py` runs every migration in this folder against a
disposable PostgreSQL server and asserts the behaviour that must not be wrong:
approval gating, cross-library isolation, the `viewer` role being read-only,
batch overlap rejection, seat capacity, bulk generation, double-booking
prevention, transfer/release history, the `seat_matrix` payload, the whole
student lifecycle (every 2.5 field, edit, batch transfer with both of its
conflict rules, deactivation with its seat release and preserved history,
reactivation, and the status/bookkeeping trigger), the `library_overview`
counts, and Phase 3 fee/payment validation, settlement, ledger, isolation and
summary checks.

Eight suites, 141 checks:

| Suite | Covers |
|-------|--------|
| `test_approval_gating` | pending/rejected/suspended members cannot read library data |
| `test_library_profile` | profile fields, capacity, write access by role |
| `test_batches` | CRUD, overlap rejection, no deletion while in use |
| `test_seats` | CRUD, bulk generation, capacity limits, enable/disable |
| `test_students_and_allocations` | allocation rules, double booking, transfer, release |
| `test_cross_library_isolation` | one library cannot read or write another's rows |
| `test_student_lifecycle` | Phase 2.5 fields and operations, and the 2.6 overview counts |
| `test_fees_and_payments` | fee/payment safety and settlement, ledger/history/filtering, isolation/dashboard totals, automatic monthly generation from student fee/due day, catch-up/idempotency, and duplicate payment-request retry protection |

All statements run as the `authenticated` role (never as the table owner), so
RLS is genuinely enforced.

```bash
python3 -m venv .venv
.venv/bin/pip install pgserver "psycopg[binary]"
.venv/bin/python supabase/tests/test_backend.py
```

The only difference from a real Supabase project is the `auth` schema, which
the harness stubs the way Supabase does (`auth.users`, `auth.uid()` reading
`request.jwt.claims`).

## Security notes

- The Flutter app ships only the Supabase **public anon key** — never a
  service-role / secret key (see `my_library/.env.example`).
- Approval and suspension are enforced in RLS, evaluated by Postgres on every
  query, so they cannot be bypassed from the Flutter UI.
- All migrations should be reviewed before applying to production.
