# Backend tests (schema, RLS and trusted RPCs)

`test_backend.py` runs the real migrations in `supabase/migrations` against a
disposable PostgreSQL server and checks the behaviour that the product cannot
get wrong:

- approval gating: a `pending` owner sees no library data, a `suspended` owner
  loses it again even while holding a valid session;
- cross-library isolation: another owner cannot read or write a library's
  profile, batches, seats, students or allocations, and cannot open its seat
  matrix (nor can an anonymous caller);
- roles: a `viewer` member can read but never write;
- library profile constraints (operating hours, capacity, fee due day);
- batches: configurable slots, overlapping active batches rejected, duplicate
  names rejected, a batch in use cannot be deleted;
- seats: bulk generation with prefixes/padding, existing labels skipped,
  configured seat capacity enforced, duplicate labels rejected with a readable
  message, a seat cannot be tied to another library's batch, seats can be
  disabled;
- allocations: double-booking rejected, one seat per student per batch, a seat
  reserved for one batch cannot be given to another, disabled seats and
  inactive students/batches cannot be allocated, batch capacity enforced,
  cross-library ids rejected, direct client writes to `seat_allocations`
  denied;
- transfer and release keep the allocation history (rows are stamped, never
  deleted or overwritten);
- `seat_matrix` returns the seats, their active allocations and the counts;
- students (Phase 2.5): every field of the spec round-trips (guardian mobile,
  address, joining date, batch, monthly fee, due day), edits are saved, a
  batch transfer releases the old allocation and creates the new one in one
  transaction, and both of its conflict cases are rejected with a readable
  message;
- deactivation (Phase 2.5): the student becomes inactive, their seats are
  released with a reason, the history survives, an inactive student cannot be
  allocated a seat, the status trigger keeps `deactivated_at` in sync both
  ways, and `activate_student` brings them back;
- `library_overview` (Phase 2.6): seat counts, unique student counts,
  per-batch allocation and student counts, and the same authorisation as every
  other read (another library's owner and a `viewer` get nothing extra);
- fees and payments (Phase 3): numeric fee records, cash/UPI/bank partial
  payments and settlement, overpayment rejection, ledger history/status/month
  filtering, append-only payment rows, RPC-only writes, cross-library ownership,
  and fee dashboard summary;
- recurring dues (Phase 3): creating a student with a monthly fee and due day
  seeds the current fee immediately; the ensure RPC fills previous cycles from
  the join month and remains idempotent;
- payment retry safety (Phase 4): repeating the same idempotency key returns
  the original payment without changing its amount, while reusing a key with
  different payment details is rejected.

Every statement runs as the `authenticated` role — never as the table owner —
so Row Level Security is actually enforced, exactly as it is for the Flutter
app.

## Run

```bash
python3 -m venv .venv
.venv/bin/pip install pgserver "psycopg[binary]"
.venv/bin/python supabase/tests/test_backend.py
```

Expected output:

```
Applied 11 migrations: 001_initial_schema.sql, … , 011_payment_idempotency.sql
PASS test_approval_gating
PASS test_library_profile
PASS test_batches
PASS test_seats
PASS test_students_and_allocations
PASS test_cross_library_isolation
PASS test_student_lifecycle
PASS test_fees_and_payments

141 checks passed.
```

The exit code is non-zero on the first failed check.

## How it works

- `pgserver` (PyPI) provides a self-contained PostgreSQL 16 server; the data
  directory defaults to `~/.pgtest-data` (override with `PGTEST_PGDATA`).
- The `public` schema is dropped and recreated on every run, then every
  migration file is applied in filename order.
- The `auth` schema is stubbed the way Supabase provides it: `auth.users`,
  `auth.jwt()` and `auth.uid()` reading `request.jwt.claims`. Tests set that
  setting per connection, which is how PostgREST passes the verified user to
  Postgres in production.
- `create extension if not exists pgcrypto` is skipped locally because the
  disposable server image has no extension control files; `gen_random_uuid()`
  has been built into PostgreSQL core since version 13, so the migrations
  behave identically.
- Platform-admin actions (provisioning `admin_users`, approving a member) run
  through the real admin-only RPC, so the approval path is exercised too.

Nothing in these tests touches a real Supabase project or any credentials.
