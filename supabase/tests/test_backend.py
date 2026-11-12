"""Backend tests for the shared Supabase schema (Phases 1–3).

These tests run the real migrations against a disposable PostgreSQL server and
exercise the parts of the product that must not be wrong: Row Level Security
(multi-tenant isolation, approval enforcement) and the trusted RPCs (seat
allocation, transfer, release, bulk seat generation).

Why a local PostgreSQL instead of Supabase: the same SQL runs on both. The only
difference is the `auth` schema, which this harness stubs the way Supabase does
(`auth.users`, `auth.uid()` reading `request.jwt.claims`), so RLS policies and
SECURITY DEFINER functions behave exactly as they do in production.

Setup (once):

    python3 -m venv .venv
    .venv/bin/pip install pgserver "psycopg[binary]"

Run:

    .venv/bin/python supabase/tests/test_backend.py

Every statement runs as the `authenticated` role (never as the table owner), so
RLS is genuinely enforced. Exits non-zero on the first failure.
"""

from __future__ import annotations

import datetime as dt
import json
import os
import re
import sys
import uuid
from pathlib import Path

import psycopg

try:
    import pgserver
except ImportError:  # pragma: no cover - dependency hint
    sys.exit(
        "pgserver is required: .venv/bin/pip install pgserver 'psycopg[binary]'"
    )

REPO_ROOT = Path(__file__).resolve().parents[2]
MIGRATIONS_DIR = REPO_ROOT / "supabase" / "migrations"
PGDATA = Path(os.environ.get("PGTEST_PGDATA", Path.home() / ".pgtest-data"))

# Roles that exist on every Supabase project.
ROLES = ("anon", "authenticated", "service_role", "authenticator")


class TestFailure(AssertionError):
    """A behavioural assertion failed."""


# ---------------------------------------------------------------------------
# Environment: disposable PostgreSQL + a Supabase-shaped `auth` schema
# ---------------------------------------------------------------------------

AUTH_SCHEMA = """
create schema if not exists auth;

create table if not exists auth.users (
  id uuid primary key,
  email text,
  phone text,
  raw_user_meta_data jsonb not null default '{}'::jsonb,
  created_at timestamptz not null default now()
);

-- Supabase derives the caller from the verified JWT. Tests set
-- request.jwt.claims on the session, exactly like PostgREST does.
create or replace function auth.jwt() returns jsonb
language sql stable as $$
  select coalesce(nullif(current_setting('request.jwt.claims', true), ''), '{}')::jsonb
$$;

create or replace function auth.uid() returns uuid
language sql stable as $$
  select coalesce(
    nullif(current_setting('request.jwt.claim.sub', true), ''),
    (nullif(current_setting('request.jwt.claims', true), '')::jsonb ->> 'sub')
  )::uuid
$$;

create or replace function auth.role() returns text
language sql stable as $$
  select coalesce(
    nullif(current_setting('request.jwt.claim.role', true), ''),
    (nullif(current_setting('request.jwt.claims', true), '')::jsonb ->> 'role')
  )
$$;
"""


def start_postgres() -> str:
    server = pgserver.get_server(str(PGDATA), cleanup_mode=None)
    return server.get_uri()


def prepare_database(uri: str) -> None:
    """Create roles + the stub `auth` schema the migrations depend on."""
    with psycopg.connect(uri, autocommit=True) as conn:
        for role in ROLES:
            # Role names come from the fixed ROLES tuple above, not from input.
            conn.execute(
                f"do $$ begin "
                f"if not exists (select 1 from pg_roles where rolname = '{role}') "
                f"then create role {role} nologin; end if; end $$;"
            )
        conn.execute(AUTH_SCHEMA)


def apply_migrations(uri: str) -> list[str]:
    """Apply every migration in order, as the schema owner."""
    files = sorted(MIGRATIONS_DIR.glob("*.sql"))
    if not files:
        raise TestFailure(f"No migrations found in {MIGRATIONS_DIR}")

    with psycopg.connect(uri, autocommit=True) as conn:
        # Disposable server: start from an empty public schema every run.
        conn.execute("drop schema if exists public cascade;")
        conn.execute("create schema public;")
        for path in files:
            sql = path.read_text()
            # `pgcrypto` is only needed for gen_random_uuid(), which is built
            # into PostgreSQL 13+. The disposable server image used by these
            # tests does not ship the extension control file.
            sql = re.sub(
                r"create extension if not exists pgcrypto;",
                "-- (skipped locally: gen_random_uuid() is core since PG13)",
                sql,
                flags=re.IGNORECASE,
            )
            try:
                conn.execute(sql)
            except psycopg.Error as exc:
                raise TestFailure(f"{path.name} failed to apply:\n{exc}") from exc

        conn.execute("grant usage on schema public to anon, authenticated;")
        conn.execute(
            "grant select, insert, update, delete on all tables in schema public "
            "to anon, authenticated;"
        )
        conn.execute(
            "grant usage, select on all sequences in schema public "
            "to anon, authenticated;"
        )
    return [path.name for path in files]


def connect_as(uri: str, user_id: uuid.UUID | None) -> psycopg.Connection:
    """A connection that behaves like a Supabase client for `user_id`."""
    conn = psycopg.connect(uri, autocommit=True)
    conn.execute("set role authenticated")
    if user_id is None:
        conn.execute("select set_config('request.jwt.claims', '{}', false)")
    else:
        conn.execute(
            "select set_config('request.jwt.claims', %s, false)",
            (json.dumps({"sub": str(user_id), "role": "authenticated"}),),
        )
    return conn


def create_auth_user(uri: str, email: str, name: str) -> uuid.UUID:
    user_id = uuid.uuid4()
    with psycopg.connect(uri, autocommit=True) as conn:
        conn.execute(
            "insert into auth.users (id, email, raw_user_meta_data) "
            "values (%s, %s, %s::jsonb)",
            (
                user_id,
                email,
                json.dumps({"full_name": name}),
            ),
        )
    return user_id


# ---------------------------------------------------------------------------
# Small assertion helpers
# ---------------------------------------------------------------------------

CHECKS: list[str] = []


def check(label: str, condition: bool, detail: str = "") -> None:
    if not condition:
        raise TestFailure(f"{label}{(' — ' + detail) if detail else ''}")
    CHECKS.append(label)


def expect_error(label: str, fn, needle: str) -> str:
    """Run `fn` and require it to fail with `needle` in the message."""
    try:
        fn()
    except psycopg.Error as exc:
        message = str(exc).strip().splitlines()[0]
        if needle.lower() not in message.lower():
            raise TestFailure(
                f"{label}: expected error containing {needle!r}, got {message!r}"
            ) from exc
        CHECKS.append(f"{label} (rejected: {message})")
        return message
    raise TestFailure(f"{label}: expected an error containing {needle!r}, none raised")


def expect_no_rows_changed(label: str, fn) -> int:
    """Run `fn` (an UPDATE/DELETE) and require that RLS hid every target row."""
    cursor = fn()
    if cursor.rowcount != 0:
        raise TestFailure(
            f"{label}: expected 0 rows affected, got {cursor.rowcount}"
        )
    CHECKS.append(f"{label} (0 rows affected)")
    return cursor.rowcount


def rpc(conn: psycopg.Connection, sql: str, params: tuple = ()):
    return conn.execute(sql, params).fetchone()[0]


def rows(conn: psycopg.Connection, sql: str, params: tuple = ()) -> list:
    return conn.execute(sql, params).fetchall()


# ---------------------------------------------------------------------------
# Fixture
# ---------------------------------------------------------------------------

class Fixture:
    def __init__(self, uri: str):
        self.uri = uri
        self.owner_a = create_auth_user(uri, "owner.a@example.com", "Owner A")
        self.owner_b = create_auth_user(uri, "owner.b@example.com", "Owner B")
        self.admin = create_auth_user(uri, "admin@example.com", "Platform Admin")
        self.viewer = create_auth_user(uri, "viewer@example.com", "Library Viewer")

        with psycopg.connect(uri, autocommit=True) as conn:
            conn.execute(
                "insert into public.admin_users (id, full_name, email) "
                "values (%s, 'Platform Admin', 'admin@example.com')",
                (self.admin,),
            )

        # Superuser connection: bypasses RLS, used only to provision
        # memberships the way the platform (not a client) would.
        self.root = psycopg.connect(uri, autocommit=True)

        self.a = connect_as(uri, self.owner_a)
        self.b = connect_as(uri, self.owner_b)
        self.admin_conn = connect_as(uri, self.admin)
        self.viewer_conn = connect_as(uri, self.viewer)
        self.anon = connect_as(uri, None)

        self.library_a = self.register(self.a, "Sunrise Study Room")
        self.library_b = self.register(self.b, "Moonlight Reading Hall")
        self.approve(self.library_a, self.owner_a)
        self.approve(self.library_b, self.owner_b)

    def register(self, conn: psycopg.Connection, name: str) -> uuid.UUID:
        result = rpc(conn, "select public.register_owner(%s)", (name,))
        check(
            f"register_owner({name}) returns pending",
            result["approval_status"] == "pending",
            str(result),
        )
        return result["library_id"]

    def approve(self, library_id: uuid.UUID, user_id: uuid.UUID) -> None:
        self.admin_conn.execute(
            "select public.set_member_approval_status(%s, %s, 'approved', null)",
            (library_id, user_id),
        )


# ---------------------------------------------------------------------------
# Tests
# ---------------------------------------------------------------------------

def test_approval_gating(f: Fixture) -> None:
    """Phase 1.3: a session alone is not access."""
    # A brand new, unapproved owner cannot read the library row.
    pending_user = create_auth_user(f.uri, "pending@example.com", "Pending Owner")
    pending = connect_as(f.uri, pending_user)
    library_id = f.register(pending, "Unapproved Library")

    check(
        "pending owner sees no library row",
        rows(pending, "select id from public.libraries where id = %s", (library_id,))
        == [],
    )
    check(
        "pending owner can still read their own membership status",
        rows(
            pending,
            "select approval_status from public.library_members where user_id = %s",
            (pending_user,),
        )[0][0]
        == "pending",
    )
    expect_error(
        "pending owner cannot open the seat matrix",
        lambda: rpc(pending, "select public.seat_matrix(%s)", (library_id,)),
        "permission",
    )

    # Suspending an approved owner immediately cuts protected access again.
    f.admin_conn.execute(
        "select public.set_member_approval_status(%s, %s, 'suspended', null)",
        (f.library_b, f.owner_b),
    )
    check(
        "suspended owner sees no seats",
        rows(f.b, "select id from public.seats where library_id = %s", (f.library_b,))
        == [],
    )
    expect_error(
        "suspended owner cannot generate seats",
        lambda: rpc(
            f.b,
            "select public.generate_seats(%s, 1, 'S-', 1, null, 0)",
            (f.library_b,),
        ),
        "permission",
    )
    f.admin_conn.execute(
        "select public.set_member_approval_status(%s, %s, 'approved', null)",
        (f.library_b, f.owner_b),
    )
    check(
        "reactivated owner can read their seats table again",
        rows(f.b, "select count(*) from public.seats where library_id = %s", (f.library_b,))
        == [(0,)],
    )


def test_library_profile(f: Fixture) -> None:
    """Phase 2.1: profile, capacity, operating hours, fee defaults."""
    f.a.execute(
        """
        update public.libraries
        set name = 'Sunrise Study Room',
            address = '12 Temple Road, Jaipur',
            contact_mobile = '+919876500001',
            opening_time = '06:00',
            closing_time = '22:00',
            total_seat_capacity = 4,
            default_monthly_fee = 750.50,
            default_fee_due_day = 5
        where id = %s
        """,
        (f.library_a,),
    )
    row = rows(
        f.a,
        """
        select name, address, opening_time, closing_time,
               total_seat_capacity, default_monthly_fee, default_fee_due_day
        from public.libraries where id = %s
        """,
        (f.library_a,),
    )[0]
    check("library profile saved", row[0] == "Sunrise Study Room", str(row))
    check("seat capacity saved", row[4] == 4, str(row))
    check("operating hours saved", str(row[2]) == "06:00:00", str(row))
    check("fee default stored as fixed precision", float(row[5]) == 750.50, str(row))

    expect_error(
        "closing time before opening time is rejected",
        lambda: f.a.execute(
            "update public.libraries set closing_time = '05:00' where id = %s",
            (f.library_a,),
        ),
        "libraries_operating_hours_check",
    )
    expect_error(
        "negative seat capacity is rejected",
        lambda: f.a.execute(
            "update public.libraries set total_seat_capacity = -1 where id = %s",
            (f.library_a,),
        ),
        "libraries_total_seat_capacity_check",
    )
    expect_error(
        "fee due day outside 1-28 is rejected",
        lambda: f.a.execute(
            "update public.libraries set default_fee_due_day = 31 where id = %s",
            (f.library_a,),
        ),
        "libraries_default_fee_due_day_check",
    )

    # Another owner cannot touch this library, and a viewer cannot write.
    # (RLS hides the row, so a cross-tenant UPDATE matches zero rows rather
    # than raising.)
    expect_no_rows_changed(
        "other owner cannot update the library profile",
        lambda: f.b.execute(
            "update public.libraries set name = 'Hijacked' where id = %s",
            (f.library_a,),
        ),
    )
    f.root.execute(
        "insert into public.library_members (library_id, user_id, role, approval_status) "
        "values (%s, %s, 'viewer', 'approved')",
        (f.library_a, f.viewer),
    )
    check(
        "viewer can read the library profile",
        rows(f.viewer_conn, "select name from public.libraries where id = %s", (f.library_a,))[0][0]
        == "Sunrise Study Room",
    )
    expect_no_rows_changed(
        "viewer cannot update the library profile",
        lambda: f.viewer_conn.execute(
            "update public.libraries set name = 'Nope' where id = %s",
            (f.library_a,),
        ),
    )
    check(
        "library name survived both blocked updates",
        rows(
            f.a,
            "select name from public.libraries where id = %s",
            (f.library_a,),
        )[0][0]
        == "Sunrise Study Room",
    )


def test_batches(f: Fixture) -> None:
    """Phase 2.2: configurable batches, no overlapping time slots."""
    for name, start, end in (
        ("Morning", "06:00", "12:00"),
        ("Evening", "14:00", "22:00"),
    ):
        f.a.execute(
            "insert into public.batches (library_id, name, start_time, end_time) "
            "values (%s, %s, %s, %s)",
            (f.library_a, name, start, end),
        )
    check(
        "two batches created",
        rows(
            f.a,
            "select count(*) from public.batches where library_id = %s",
            (f.library_a,),
        )[0][0]
        == 2,
    )

    expect_error(
        "overlapping active batch is rejected",
        lambda: f.a.execute(
            "insert into public.batches (library_id, name, start_time, end_time) "
            "values (%s, 'Midday', '11:00', '15:00')",
            (f.library_a,),
        ),
        "overlaps another active batch",
    )
    expect_error(
        "end time before start time is rejected",
        lambda: f.a.execute(
            "insert into public.batches (library_id, name, start_time, end_time) "
            "values (%s, 'Backwards', '20:00', '08:00')",
            (f.library_a,),
        ),
        "batches_time_range_check",
    )
    expect_error(
        "duplicate batch name is rejected",
        lambda: f.a.execute(
            "insert into public.batches (library_id, name, start_time, end_time) "
            "values (%s, 'morning', '12:30', '13:30')",
            (f.library_a,),
        ),
        "idx_batches_library_name",
    )

    # An inactive batch frees the time slot for another batch.
    f.a.execute(
        "insert into public.batches (library_id, name, start_time, end_time, is_active) "
        "values (%s, 'Paused', '07:00', '09:00', false)",
        (f.library_a,),
    )
    check("inactive batch may overlap the active schedule", True)

    # Cross-library writes are blocked by RLS.
    expect_error(
        "owner B cannot insert a batch into library A",
        lambda: f.b.execute(
            "insert into public.batches (library_id, name, start_time, end_time) "
            "values (%s, 'Sneaky', '12:30', '13:30')",
            (f.library_a,),
        ),
        "row-level security",
    )
    check(
        "library A gained no batch from owner B",
        rows(
            f.a,
            "select count(*) from public.batches where library_id = %s and name = 'Sneaky'",
            (f.library_a,),
        )[0][0]
        == 0,
    )
    check(
        "owner B cannot read library A batches",
        rows(
            f.b,
            "select id from public.batches where library_id = %s",
            (f.library_a,),
        )
        == [],
    )


def test_seats(f: Fixture) -> None:
    """Phase 2.3: bulk generation, duplicates, capacity, disable."""
    created = rpc(
        f.a,
        "select public.generate_seats(%s, 3, 'A-', 1, null, 1)",
        (f.library_a,),
    )
    check("bulk generation created 3 seats", created["created"] == 3, str(created))
    check("bulk generation skipped none", created["skipped"] == 0, str(created))
    check(
        "seat labels are prefixed and ordered",
        [r[0] for r in rows(f.a, "select label from public.seats where library_id = %s order by sort_order", (f.library_a,))]
        == ["A-1", "A-2", "A-3"],
    )

    repeated = rpc(
        f.a,
        "select public.generate_seats(%s, 3, 'A-', 1, null, 1)",
        (f.library_a,),
    )
    check("re-running generation skips existing labels", repeated["created"] == 0, str(repeated))
    check("re-running generation reports skips", repeated["skipped"] == 3, str(repeated))

    # Library capacity is 4 seats and 3 exist.
    expect_error(
        "generation beyond configured capacity is rejected",
        lambda: rpc(
            f.a,
            "select public.generate_seats(%s, 2, 'B-', 1, null, 1)",
            (f.library_a,),
        ),
        "exceed the configured capacity",
    )
    padded = rpc(
        f.a,
        "select public.generate_seats(%s, 1, 'B-', 4, null, 3)",
        (f.library_a,),
    )
    check("single seat generated at capacity", padded["created"] == 1, str(padded))
    check(
        "zero padding is applied",
        rows(f.a, "select label from public.seats where library_id = %s and label like 'B-%%'", (f.library_a,))[0][0]
        == "B-004",
    )
    expect_error(
        "fifth seat is rejected while capacity is 4",
        lambda: f.a.execute(
            "insert into public.seats (library_id, label) values (%s, 'C-1')",
            (f.library_a,),
        ),
        "seat capacity reached",
    )

    f.a.execute(
        "update public.libraries set total_seat_capacity = 10 where id = %s",
        (f.library_a,),
    )
    f.a.execute(
        "insert into public.seats (library_id, label) values (%s, 'C-1')",
        (f.library_a,),
    )
    check("raising capacity allows more seats", True)

    expect_error(
        "duplicate seat label is rejected with a friendly message",
        lambda: f.a.execute(
            "insert into public.seats (library_id, label) values (%s, 'a-1')",
            (f.library_a,),
        ),
        "already exists in this library",
    )

    # A seat may be restricted to one batch, but only to a batch of its library.
    morning = rows(
        f.a,
        "select id from public.batches where library_id = %s and name = 'Morning'",
        (f.library_a,),
    )[0][0]
    f.a.execute(
        "update public.seats set batch_id = %s where library_id = %s and label = 'A-2'",
        (morning, f.library_a),
    )
    foreign_batch = rows(
        f.b,
        "insert into public.batches (library_id, name, start_time, end_time) "
        "values (%s, 'Night Owl', '23:00', '23:59') returning id",
        (f.library_b,),
    )[0][0]
    expect_error(
        "seat cannot be restricted to another library's batch",
        lambda: f.a.execute(
            "update public.seats set batch_id = %s where library_id = %s and label = 'A-3'",
            (foreign_batch, f.library_a),
        ),
        "does not belong to this library",
    )

    # Disable / enable round-trip.
    f.a.execute(
        "update public.seats set is_active = false where library_id = %s and label = 'C-1'",
        (f.library_a,),
    )
    check(
        "seat can be disabled",
        rows(
            f.a,
            "select is_active from public.seats where library_id = %s and label = 'C-1'",
            (f.library_a,),
        )[0][0]
        is False,
    )

    expect_error(
        "owner B cannot create a seat in library A",
        lambda: f.b.execute(
            "insert into public.seats (library_id, label) values (%s, 'X-1')",
            (f.library_a,),
        ),
        "row-level security",
    )


def test_students_and_allocations(f: Fixture) -> None:
    """Phase 2.3: allocation rules, transfers, releases, history."""
    morning, evening = [
        r[0]
        for r in rows(
            f.a,
            "select id from public.batches where library_id = %s and name in ('Morning','Evening') order by start_time",
            (f.library_a,),
        )
    ]
    seats = {
        label: seat_id
        for label, seat_id in rows(
            f.a, "select label, id from public.seats where library_id = %s", (f.library_a,)
        )
    }

    def add_student(name: str, mobile: str) -> uuid.UUID:
        return rows(
            f.a,
            "insert into public.students (library_id, full_name, mobile, batch_id) "
            "values (%s, %s, %s, %s) returning id",
            (f.library_a, name, mobile, morning),
        )[0][0]

    ram = add_student("Ram Sharma", "98765 00001")
    geeta = add_student("Geeta Verma", "98765 00002")
    shyam = add_student("Shyam Lal", "98765 00003")

    expect_error(
        "duplicate student mobile is rejected",
        lambda: add_student("Duplicate Person", "9876500001"),
        "already exists in your library",
    )
    expect_error(
        "student mobile is required",
        lambda: add_student("No Phone", "123"),
        "valid student mobile number is required",
    )

    # --- allocate -----------------------------------------------------------
    first = rpc(
        f.a,
        "select public.allocate_seat(%s, %s, %s, %s, %s)",
        (f.library_a, seats["A-1"], ram, morning, dt.date(2026, 11, 1)),
    )
    check("allocation returns an id", bool(first["allocation_id"]), str(first))

    expect_error(
        "same seat + same batch cannot be allocated twice",
        lambda: rpc(
            f.a,
            "select public.allocate_seat(%s, %s, %s, %s, current_date)",
            (f.library_a, seats["A-1"], geeta, morning),
        ),
        "already allocated in batch",
    )

    evening_allocation = rpc(
        f.a,
        "select public.allocate_seat(%s, %s, %s, %s, current_date)",
        (f.library_a, seats["A-1"], geeta, evening),
    )
    check(
        "the same seat can serve a different batch (shared-seat policy)",
        bool(evening_allocation["allocation_id"]),
    )

    expect_error(
        "a student cannot hold two seats in one batch",
        lambda: rpc(
            f.a,
            "select public.allocate_seat(%s, %s, %s, %s, current_date)",
            (f.library_a, seats["A-3"], ram, morning),
        ),
        "already has a seat in batch",
    )

    expect_error(
        "a seat reserved for one batch cannot be allocated to another",
        lambda: rpc(
            f.a,
            "select public.allocate_seat(%s, %s, %s, %s, current_date)",
            (f.library_a, seats["A-2"], shyam, evening),
        ),
        "reserved for another batch",
    )

    expect_error(
        "a disabled seat cannot be allocated",
        lambda: rpc(
            f.a,
            "select public.allocate_seat(%s, %s, %s, %s, current_date)",
            (f.library_a, seats["C-1"], shyam, morning),
        ),
        "is disabled",
    )

    f.a.execute(
        "update public.students set status = 'inactive' where id = %s", (shyam,)
    )
    expect_error(
        "an inactive student cannot be allocated",
        lambda: rpc(
            f.a,
            "select public.allocate_seat(%s, %s, %s, %s, current_date)",
            (f.library_a, seats["A-3"], shyam, morning),
        ),
        "is inactive",
    )
    f.a.execute(
        "update public.students set status = 'active' where id = %s", (shyam,)
    )

    # Inactive batch: reactivate 'Paused' is impossible without freeing its
    # slot, so create a fresh batch and deactivate it instead.
    paused = rows(
        f.a,
        "select id from public.batches where library_id = %s and name = 'Paused'",
        (f.library_a,),
    )[0][0]
    expect_error(
        "an inactive batch cannot receive allocations",
        lambda: rpc(
            f.a,
            "select public.allocate_seat(%s, %s, %s, %s, current_date)",
            (f.library_a, seats["A-3"], shyam, paused),
        ),
        "is inactive and cannot receive new allocations",
    )

    # Batch capacity rule.
    f.a.execute(
        "insert into public.batches (library_id, name, start_time, end_time, capacity) "
        "values (%s, 'Late Night', '22:30', '23:30', 1)",
        (f.library_a,),
    )
    late = rows(
        f.a,
        "select id from public.batches where library_id = %s and name = 'Late Night'",
        (f.library_a,),
    )[0][0]
    rpc(
        f.a,
        "select public.allocate_seat(%s, %s, %s, %s, current_date)",
        (f.library_a, seats["A-3"], shyam, late),
    )
    expect_error(
        "batch capacity is enforced",
        lambda: rpc(
            f.a,
            "select public.allocate_seat(%s, %s, %s, %s, current_date)",
            (f.library_a, seats["B-004"], ram, late),
        ),
        "is full",
    )

    # Cross-library references are refused even when the caller owns a library.
    foreign_student = rows(
        f.b,
        "insert into public.students (library_id, full_name, mobile) "
        "values (%s, 'Other Library Student', '98000 11111') returning id",
        (f.library_b,),
    )[0][0]
    expect_error(
        "cannot allocate another library's student",
        lambda: rpc(
            f.a,
            "select public.allocate_seat(%s, %s, %s, %s, current_date)",
            (f.library_a, seats["B-004"], foreign_student, morning),
        ),
        "belongs to a different library",
    )
    expect_error(
        "cannot allocate into another library's seat",
        lambda: rpc(
            f.b,
            "select public.allocate_seat(%s, %s, %s, %s, current_date)",
            (f.library_b, seats["A-1"], foreign_student, morning),
        ),
        "belongs to a different library",
    )
    expect_error(
        "cannot allocate using another library's id",
        lambda: rpc(
            f.b,
            "select public.allocate_seat(%s, %s, %s, %s, current_date)",
            (f.library_a, seats["A-1"], foreign_student, morning),
        ),
        "permission",
    )

    # Clients cannot write allocation rows directly.
    expect_error(
        "direct insert into seat_allocations is denied",
        lambda: f.a.execute(
            "insert into public.seat_allocations (library_id, seat_id, student_id, batch_id) "
            "values (%s, %s, %s, %s)",
            (f.library_a, seats["B-004"], ram, morning),
        ),
        "row-level security",
    )

    # --- seat matrix --------------------------------------------------------
    matrix = rpc(f.a, "select public.seat_matrix(%s)", (f.library_a,))
    summary = matrix["summary"]
    check("matrix counts every seat", summary["total_seats"] == 5, str(summary))
    check("matrix counts disabled seats", summary["disabled_seats"] == 1, str(summary))
    check(
        "matrix counts occupied seats once even with two batches",
        summary["occupied_seats"] == 2,
        str(summary),
    )
    check(
        "matrix counts available seats",
        summary["available_seats"] == 2,
        str(summary),
    )
    check("matrix counts active allocations", summary["active_allocations"] == 3, str(summary))

    seat_a1 = next(s for s in matrix["seats"] if s["label"] == "A-1")
    check("matrix lists both allocations of a shared seat", len(seat_a1["allocations"]) == 2, str(seat_a1))
    check(
        "matrix allocation carries the student name",
        {a["student_name"] for a in seat_a1["allocations"]} == {"Ram Sharma", "Geeta Verma"},
        str(seat_a1),
    )
    check(
        "matrix allocation carries the batch window",
        {a["batch_name"] for a in seat_a1["allocations"]} == {"Morning", "Evening"},
        str(seat_a1),
    )

    # --- transfer and release ----------------------------------------------
    transferred = rpc(
        f.a,
        "select public.transfer_seat(%s, %s, null)",
        (first["allocation_id"], seats["B-004"]),
    )
    check("transfer creates a new allocation", bool(transferred["allocation_id"]), str(transferred))
    check(
        "transfer keeps the allocation history row",
        rows(
            f.a,
            "select release_reason from public.seat_allocations where id = %s",
            (first["allocation_id"],),
        )[0][0]
        == "transferred",
    )
    expect_error(
        "cannot transfer to the seat the student already occupies",
        lambda: rpc(
            f.a, "select public.transfer_seat(%s, %s, null)",
            (transferred["allocation_id"], seats["B-004"]),
        ),
        "already on that seat",
    )

    rpc(f.a, "select public.release_seat(%s, %s)", (transferred["allocation_id"], "left the library"))
    check(
        "release stamps the row instead of deleting it",
        rows(
            f.a,
            "select released_at is not null, release_reason from public.seat_allocations where id = %s",
            (transferred["allocation_id"],),
        )[0]
        == (True, "left the library"),
    )
    expect_error(
        "releasing twice is rejected",
        lambda: rpc(
            f.a, "select public.release_seat(%s, %s)", (transferred["allocation_id"], "")
        ),
        "not active",
    )

    after = rpc(f.a, "select public.seat_matrix(%s)", (f.library_a,))
    seat_b = next(s for s in after["seats"] if s["label"] == "B-004")
    check("released seat is available again", seat_b["allocations"] == [], str(seat_b))
    check(
        "allocation history survives the release",
        rows(
            f.a,
            "select count(*) from public.seat_allocations where seat_id = %s",
            (seats["B-004"],),
        )[0][0]
        == 1,
    )
    check(
        "the pre-transfer allocation row is still stored",
        rows(
            f.a,
            "select count(*) from public.seat_allocations where seat_id = %s",
            (seats["A-1"],),
        )[0][0]
        == 2,
    )

    # Batches in use cannot be deleted, only deactivated.
    expect_error(
        "a batch assigned to seats cannot be deleted",
        lambda: f.a.execute("delete from public.batches where id = %s", (morning,)),
        "assigned to one or more seats",
    )
    expect_error(
        "a batch with allocation history cannot be deleted",
        lambda: f.a.execute("delete from public.batches where id = %s", (late,)),
        "cannot be deleted",
    )


def test_cross_library_isolation(f: Fixture) -> None:
    """Shared rule: one library never reads or writes another library's data."""
    rows(f.b, "select public.generate_seats(%s, 2, 'M-', 1, null, 1)", (f.library_b,))

    check(
        "owner A cannot see library B seats",
        rows(f.a, "select id from public.seats where library_id = %s", (f.library_b,)) == [],
    )
    check(
        "owner A cannot see library B students",
        rows(f.a, "select id from public.students where library_id = %s", (f.library_b,)) == [],
    )
    check(
        "owner A cannot see library B allocations",
        rows(
            f.a,
            "select id from public.seat_allocations where library_id = %s",
            (f.library_b,),
        )
        == [],
    )
    expect_error(
        "owner A cannot open library B's seat matrix",
        lambda: rpc(f.a, "select public.seat_matrix(%s)", (f.library_b,)),
        "permission",
    )
    expect_error(
        "anonymous caller cannot open a seat matrix",
        lambda: rpc(f.anon, "select public.seat_matrix(%s)", (f.library_a,)),
        "permission",
    )


def test_student_lifecycle(f: Fixture) -> None:
    """Phase 2.5: add, edit, deactivate, reactivate and transfer students."""
    # A clean library so the counts asserted below are unambiguous.
    owner_c = create_auth_user(f.uri, "owner.c@example.com", "Owner C")
    conn = connect_as(f.uri, owner_c)
    library_c = f.register(conn, "Third Study Room")
    f.approve(library_c, owner_c)

    conn.execute(
        "select public.generate_seats(%s, 3, 'S-', 1, null, 1)", (library_c,)
    )
    conn.execute(
        "insert into public.batches (library_id, name, start_time, end_time) "
        "values (%s, 'Morning', '06:00', '12:00')",
        (library_c,),
    )
    conn.execute(
        "insert into public.batches (library_id, name, start_time, end_time) "
        "values (%s, 'Evening', '14:00', '22:00')",
        (library_c,),
    )
    morning = rows(
        conn,
        "select id from public.batches where library_id = %s and name = 'Morning'",
        (library_c,),
    )[0][0]
    evening = rows(
        conn,
        "select id from public.batches where library_id = %s and name = 'Evening'",
        (library_c,),
    )[0][0]
    seats = {
        label: seat_id
        for label, seat_id in rows(
            conn,
            "select label, id from public.seats where library_id = %s",
            (library_c,),
        )
    }

    # --- add a student with every Phase 2.5 field -------------------------
    anita = rows(
        conn,
        """
        insert into public.students
          (library_id, full_name, mobile, guardian_mobile, address, joined_on,
           batch_id, monthly_fee, fee_due_day)
        values (%s, 'Anita Rao', '98111 00001', '98111 00009', 'Jaipur',
                '2026-10-01', %s, 900.00, 7)
        returning id, joined_on, monthly_fee, fee_due_day, status, deactivated_at
        """,
        (library_c, morning),
    )[0]
    check("student stores the joining date", str(anita[1]) == "2026-10-01", str(anita))
    check("student stores the monthly fee", float(anita[2]) == 900.00, str(anita))
    check("student stores the fee due day", anita[3] == 7, str(anita))
    check("new student starts active", anita[4] == "active", str(anita))
    check("active student has no departure stamp", anita[5] is None, str(anita))

    # --- edit a student ----------------------------------------------------
    conn.execute(
        "update public.students set full_name = 'Anita R Rao', monthly_fee = 950 "
        "where id = %s",
        (anita[0],),
    )
    edited = rows(
        conn,
        "select full_name, monthly_fee from public.students where id = %s",
        (anita[0],),
    )[0]
    check("student details can be edited", edited[0] == "Anita R Rao", str(edited))
    check("monthly fee can be edited", float(edited[1]) == 950.0, str(edited))

    # --- allocate, then transfer to another batch --------------------------
    allocation = rpc(
        conn,
        "select public.allocate_seat(%s, %s, %s, %s, '2026-11-01')",
        (library_c, seats["S-1"], anita[0], morning),
    )
    moved = rpc(
        conn,
        "select public.transfer_student_batch(%s, %s, %s)",
        (allocation["allocation_id"], evening, seats["S-2"]),
    )
    check("batch transfer creates a new allocation", bool(moved["allocation_id"]), str(moved))
    check(
        "the released row records the batch transfer",
        rows(
            conn,
            "select release_reason, released_at is not null "
            "from public.seat_allocations where id = %s",
            (allocation["allocation_id"],),
        )[0]
        == ("batch transfer", True),
    )
    expect_error(
        "transferring to the same batch and seat is rejected",
        lambda: rpc(
            conn,
            "select public.transfer_student_batch(%s, %s, %s)",
            (moved["allocation_id"], evening, seats["S-2"]),
        ),
        "already in that batch on that seat",
    )

    # Give Anita a second seat (Morning), then try to move it into a batch
    # where she already holds one.
    second = rpc(
        conn,
        "select public.allocate_seat(%s, %s, %s, %s, '2026-11-01')",
        (library_c, seats["S-3"], anita[0], morning),
    )
    expect_error(
        "moving a student into a batch they already occupy is rejected",
        lambda: rpc(
            conn,
            "select public.transfer_student_batch(%s, %s, %s)",
            (second["allocation_id"], evening, seats["S-1"]),
        ),
        "already has a seat in the target batch",
    )
    rpc(
        conn,
        "select public.release_seat(%s, %s)",
        (second["allocation_id"], "test cleanup"),
    )
    expect_error(
        "an inactive allocation cannot be transferred",
        lambda: rpc(
            conn,
            "select public.transfer_student_batch(%s, %s, %s)",
            (allocation["allocation_id"], morning, seats["S-3"]),
        ),
        "not active",
    )

    # --- deactivate: seats released, history preserved ---------------------
    deactivated = rpc(
        conn,
        "select public.deactivate_student(%s, true, %s)",
        (anita[0], "Moved to another city"),
    )
    check("deactivate reports the released seats", deactivated["released_allocations"] == 1, str(deactivated))
    after = rows(
        conn,
        "select status, deactivated_at is not null, deactivation_reason "
        "from public.students where id = %s",
        (anita[0],),
    )[0]
    check("student is inactive", after[0] == "inactive", str(after))
    check("departure is stamped", after[1] is True, str(after))
    check("departure reason is stored", after[2] == "Moved to another city", str(after))
    check(
        "the allocation row survives the departure",
        rows(
            conn,
            "select release_reason from public.seat_allocations where id = %s",
            (moved["allocation_id"],),
        )[0][0]
        == "student deactivated",
    )
    expect_error(
        "a deactivated student cannot be given a seat",
        lambda: rpc(
            conn,
            "select public.allocate_seat(%s, %s, %s, %s, current_date)",
            (library_c, seats["S-3"], anita[0], morning),
        ),
        "is inactive",
    )

    # A direct status change keeps the same bookkeeping (trigger).
    conn.execute(
        "update public.students set status = 'inactive' where id = %s", (anita[0],)
    )
    conn.execute(
        "update public.students set status = 'active', joined_on = joined_on where id = %s",
        (anita[0],),
    )
    check(
        "reactivating through the status column clears the departure stamp",
        rows(
            conn,
            "select status, deactivated_at from public.students where id = %s",
            (anita[0],),
        )[0]
        == ("active", None),
    )

    # --- reactivate through the RPC ---------------------------------------
    conn.execute(
        "select public.deactivate_student(%s, false, %s)", (anita[0], "Fees pending")
    )
    reactivated = rpc(conn, "select public.activate_student(%s)", (anita[0],))
    check("activate returns the active status", reactivated["status"] == "active", str(reactivated))
    check(
        "activate reports no active allocations",
        reactivated["active_allocations"] == 0,
        str(reactivated),
    )

    # --- dashboard counts (Phase 2.6) -------------------------------------
    bharat = rows(
        conn,
        "insert into public.students (library_id, full_name, mobile, batch_id) "
        "values (%s, 'Bharat Singh', '98111 00002', %s) returning id",
        (library_c, morning),
    )[0][0]
    rpc(
        conn,
        "select public.allocate_seat(%s, %s, %s, %s, current_date)",
        (library_c, seats["S-1"], bharat, morning),
    )
    rpc(
        conn,
        "select public.allocate_seat(%s, %s, %s, %s, current_date)",
        (library_c, seats["S-1"], bharat, evening),
    )
    conn.execute(
        "update public.seats set is_active = false where id = %s", (seats["S-3"],)
    )

    overview = rpc(conn, "select public.library_overview(%s)", (library_c,))
    check("overview counts seats", overview["seats"]["total"] == 3, str(overview["seats"]))
    check("overview counts disabled seats", overview["seats"]["disabled"] == 1, str(overview["seats"]))
    check("overview counts occupied seats once", overview["seats"]["occupied"] == 1, str(overview["seats"]))
    check("overview counts available seats", overview["seats"]["available"] == 1, str(overview["seats"]))
    check("overview counts unique students", overview["students"]["total"] == 2, str(overview["students"]))
    check("overview counts active students", overview["students"]["active"] == 2, str(overview["students"]))
    check(
        "overview counts allocations separately from students",
        overview["active_allocations"] == 2,
        str(overview),
    )

    per_batch = {b["name"]: b for b in overview["batches"]}
    check("overview lists every batch", set(per_batch) == {"Morning", "Evening"}, str(per_batch))
    check(
        "batch counts allocations",
        per_batch["Morning"]["active_allocations"] == 1
        and per_batch["Evening"]["active_allocations"] == 1,
        str(per_batch),
    )
    check(
        "batch counts assigned students by home batch",
        per_batch["Morning"]["assigned_students"] == 2
        and per_batch["Evening"]["assigned_students"] == 0,
        str(per_batch),
    )

    # --- authorization ------------------------------------------------------
    expect_error(
        "another owner cannot deactivate this student",
        lambda: rpc(f.a, "select public.deactivate_student(%s, true, '')", (anita[0],)),
        "permission",
    )
    expect_error(
        "another owner cannot read this library's overview",
        lambda: rpc(f.a, "select public.library_overview(%s)", (library_c,)),
        "permission",
    )
    f.root.execute(
        "insert into public.library_members (library_id, user_id, role, approval_status) "
        "values (%s, %s, 'viewer', 'approved')",
        (library_c, f.viewer),
    )
    check(
        "a viewer can read the overview",
        rpc(f.viewer_conn, "select public.library_overview(%s)", (library_c,))["students"]["total"]
        == 2,
    )
    expect_error(
        "a viewer cannot deactivate a student",
        lambda: rpc(
            f.viewer_conn, "select public.deactivate_student(%s, true, '')", (anita[0],)
        ),
        "permission",
    )
    expect_no_rows_changed(
        "a viewer cannot edit a student",
        lambda: f.viewer_conn.execute(
            "update public.students set full_name = 'Nope' where id = %s", (anita[0],)
        ),
    )
    check(
        "the student name survived the blocked edit",
        rows(conn, "select full_name from public.students where id = %s", (anita[0],))[0][0]
        == "Anita R Rao",
    )


def test_fees_and_payments(f: Fixture) -> None:
    """Phase 3: fee records, partial payments, isolation and dashboard totals."""
    student_id = rows(
        f.a,
        "insert into public.students (library_id, full_name, mobile) values (%s, 'Fee Test Student', '98765000991') returning id",
        (f.library_a,),
    )[0][0]
    record = rpc(
        f.a,
        "select public.create_fee_record(%s,%s,'Monthly',11,2026,1000.00,%s,'November dues')",
        (f.library_a, student_id, dt.date(2026, 11, 1)),
    )["id"]
    check("fee record created with numeric amount", rows(f.a, "select amount from public.fee_records where id=%s", (record,))[0][0] == 1000)
    initial = rpc(f.a, "select public.student_fee_ledger(%s,%s,null,null)", (f.library_a, student_id))[0]
    check("unpaid fee starts pending", initial["status"] == "Pending" and float(initial["remaining"]) == 1000)

    payment_key = uuid.uuid4()
    payment_args = (f.library_a, student_id, record, dt.date.today(), payment_key)
    first_payment = rpc(f.a,
        "select public.record_payment(%s,%s,%s,300.00,'Cash',%s,'part payment',%s)", payment_args)
    retried_payment = rpc(f.a,
        "select public.record_payment(%s,%s,%s,300.00,'Cash',%s,'part payment',%s)", payment_args)
    check("retrying the same payment key returns the original payment", first_payment["id"] == retried_payment["id"] and retried_payment["duplicate"] is True)
    expect_error("reusing a payment key for changed details is rejected", lambda: rpc(f.a,
        "select public.record_payment(%s,%s,%s,301.00,'Cash',%s,'part payment',%s)", payment_args), "different payment")
    rpc(f.a, "select public.record_payment(%s,%s,%s,200.00,'UPI',%s,'second payment')",
        (f.library_a, student_id, record, dt.date.today()))
    ledger = rpc(f.a, "select public.student_fee_ledger(%s,%s,null,null)", (f.library_a, student_id))
    row = ledger[0]
    check("ledger reports total, paid and remaining", float(row["amount"]) == 1000 and float(row["paid"]) == 500 and float(row["remaining"]) == 500)
    check("ledger reports partial status and payment history", row["status"] == "Partially Paid" and len(row["payments"]) == 2)

    expect_error("overpayment is rejected", lambda: rpc(
        f.a, "select public.record_payment(%s,%s,%s,501.00,'Bank',current_date,'')",
        (f.library_a, student_id, record)), "exceeds the remaining")
    expect_error("fee cannot be edited below payments already received", lambda: rpc(
        f.a, "select public.update_fee_record(%s,'Monthly',11,2026,499.00,current_date,'')",
        (record,)), "less than payments")
    rpc(f.a, "select public.update_fee_record(%s,'Monthly',11,2026,1200.00,current_date,'adjusted')", (record,))
    pending = rpc(f.a, "select public.fee_overview(%s)", (f.library_a,))
    check("fee dashboard counts partial balances and students with dues", float(pending["total_pending"]) == 700 and pending["students_pending"] == 1)
    rpc(f.a, "select public.record_payment(%s,%s,%s,700.00,'Bank',current_date,'balance')",
        (f.library_a, student_id, record))
    final_row = rpc(f.a, "select public.student_fee_ledger(%s,%s,11,2026)", (f.library_a, student_id))[0]
    check("fully paid status after multiple methods", final_row["status"] == "Paid" and float(final_row["remaining"]) == 0)
    check("billing cycle filter returns matching fee", len(rpc(f.a, "select public.student_fee_ledger(%s,%s,10,2026)", (f.library_a, student_id))) == 0)

    expect_no_rows_changed("payment rows are append-only", lambda: f.a.execute("delete from public.payments where fee_record_id=%s", (record,)))
    expect_error("fee writes require RPC", lambda: f.a.execute("insert into public.fee_records(library_id,student_id,fee_type,billing_month,billing_year,amount) values (%s,%s,'Other',11,2026,1)", (f.library_a,student_id)), "row-level security")
    expect_error("payment writes require RPC", lambda: f.a.execute("insert into public.payments(library_id,student_id,fee_record_id,amount,payment_method) values (%s,%s,%s,1,'Cash')", (f.library_a,student_id,record)), "row-level security")
    expect_error("another library cannot charge this student", lambda: rpc(
        f.b, "select public.create_fee_record(%s,%s,'Other',11,2026,10,current_date,'')",
        (f.library_b, student_id)), "does not belong")
    expect_error("another library cannot view the fee ledger", lambda: rpc(
        f.b, "select public.student_fee_ledger(%s,%s,null,null)", (f.library_a, student_id)), "permission")
    dashboard = rpc(f.a, "select public.fee_overview(%s)", (f.library_a,))
    check("fee dashboard includes collection, pending and method totals", all(k in dashboard for k in
        ("today_collection", "month_collection", "total_pending", "students_pending", "cash_collection", "online_collection")))
    check("fee dashboard pending total is zero after settlement", float(dashboard["total_pending"]) == 0)
    check("fee dashboard collection and cash/online totals reconcile", float(dashboard["today_collection"]) == 1200 and float(dashboard["month_collection"]) == 1200 and float(dashboard["cash_collection"]) == 300 and float(dashboard["online_collection"]) == 900)

    recurring_owner = create_auth_user(f.uri, "recurring@example.com", "Recurring Owner")
    recurring_conn = connect_as(f.uri, recurring_owner)
    recurring_library = f.register(recurring_conn, "Recurring Fee Library")
    f.approve(recurring_library, recurring_owner)
    recurring_student = rows(recurring_conn,
        "insert into public.students (library_id, full_name, mobile, joined_on, monthly_fee, fee_due_day) "
        "values (%s, 'Recurring Fee Student', '98765000992', current_date - interval '2 months', 1500.00, 17) returning id",
        (recurring_library,))[0][0]
    expected_cycles = rows(recurring_conn,
        "select (extract(year from age(date_trunc('month', current_date), date_trunc('month', current_date - interval '2 months'))) * 12 + extract(month from age(date_trunc('month', current_date), date_trunc('month', current_date - interval '2 months'))))::integer + 1")[0][0]
    current_due = rows(recurring_conn,
        "select amount, fee_date from public.fee_records where student_id=%s and fee_type='Monthly' and billing_month=extract(month from current_date)::integer and billing_year=extract(year from current_date)::integer",
        (recurring_student,))[0]
    check("student creation immediately seeds the current monthly fee and due day", float(current_due[0]) == 1500 and current_due[1].day == 17)
    generated = rpc(recurring_conn, "select public.ensure_monthly_fee_records(%s)", (recurring_library,))
    check("monthly dues fill earlier months from the join month", generated["created_count"] == expected_cycles - 1)
    repeated = rpc(recurring_conn, "select public.ensure_monthly_fee_records(%s)", (recurring_library,))
    check("monthly fee generation is idempotent", repeated["created_count"] == 0 and rows(recurring_conn, "select count(*) from public.fee_records where student_id=%s and fee_type='Monthly'", (recurring_student,))[0][0] == expected_cycles)


def main() -> int:
    uri = start_postgres()
    prepare_database(uri)
    applied = apply_migrations(uri)
    print(f"Applied {len(applied)} migrations: {', '.join(applied)}")

    fixture = Fixture(uri)
    for test in (
        test_approval_gating,
        test_library_profile,
        test_batches,
        test_seats,
        test_students_and_allocations,
        test_cross_library_isolation,
        test_student_lifecycle,
        test_fees_and_payments,
    ):
        test(fixture)
        print(f"PASS {test.__name__}")

    print(f"\n{len(CHECKS)} checks passed.")
    return 0


if __name__ == "__main__":
    try:
        sys.exit(main())
    except TestFailure as failure:
        print(f"\nFAILED: {failure}", file=sys.stderr)
        sys.exit(1)
