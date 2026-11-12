# my_library — Flutter Owner App

Library Management SaaS — owner application for physical study libraries /
reading rooms. Built as part of the [Library Management SaaS](../project.md)
roadmap.

**Status:** Phase 2 — Student & Seat Management complete (2.1 library setup,
2.2 batches, 2.3 seats, 2.4 seat matrix, 2.5 students, 2.6 dashboard counts)

## What this app does

- Signs a library owner in with **Google** (Supabase Auth OAuth). No OTP, no
  passwords.
- After the first sign-in, asks for the library name (and an optional contact
  mobile) to complete registration.
- Creates the owner profile, library, and a `pending` membership through a
  trusted backend RPC. Owner name, email and avatar come from the verified
  Google identity — never trusted from the client.
- Shows an approval-pending screen until a Super Admin approves the owner.
- Blocks protected data for pending / rejected / suspended owners (enforced by
  Row Level Security on the backend).
- **Phase 2 (2.1–2.4):** configure the library (name, address, contact,
  operating hours, seat capacity, fee defaults), manage configurable batches
  (time slots), manage seats (add, bulk generate, edit, enable/disable) and run
  the library from a seat matrix — allocate, transfer and release seats with
  every rule enforced by the backend.
- **Phase 2.5:** manage students — add, open a profile, edit, search by name or
  mobile, filter by batch / seat / status, transfer to another batch and seat,
  and deactivate or reactivate. A departure is never a delete: the record, its
  reason and its seat history stay, so the Phase 3 fee ledger survives.
- **Phase 2.6:** a dashboard of live counts — total / occupied / available /
  disabled seats, active and inactive students, per-batch counts and the most
  recently added students, all from one backend call.

## Architecture

Feature-first structure under `lib/`:

```
lib/
  app/            # App shell, router (GoRouter), theme
  core/           # Config, errors, state, utils, shared widgets
  features/       # auth, dashboard, library_profile, batches, seats, students
```

Each feature keeps `data/` (Supabase calls), `domain/` (models, repositories,
Riverpod providers) and `presentation/` (screens and sheets) separate.

### Phase 2 screens

| Route | Screen |
|-------|--------|
| `/dashboard` | Library summary, seat occupancy, quick actions, batch overview |
| `/library` | Library profile and setup (2.1) |
| `/batches` | Batch management (2.2) |
| `/seats` | Seat list: search, filters, add seat, bulk generation (2.3) |
| `/seats/matrix` | Seat matrix grid with legend and filters (2.4) |
| `/students` | Student directory: search, filters, add, profile, transfer, deactivate (2.5) |

Sheets: batch form, seat form, bulk seat generation, seat details
(allocate / transfer / release / enable / edit), seat allocation and seat
transfer, a student picker with quick add, the student form (add / edit), the
student profile (contact, fee, seats, history, deactivate / activate) and
student transfer (pick a batch, then a free seat in it).

**Seat policy:** seats are shared between batches — one student per seat per
batch. Active batches cannot overlap, so a chair can serve a morning and an
evening student but never two students at the same moment.

- **State management:** Riverpod (`flutter_riverpod`)
- **Routing:** GoRouter (`go_router`) with auth-aware redirect guards
- **Backend:** Supabase (Auth, PostgreSQL, RLS) via `supabase_flutter`
- **Env config:** `flutter_dotenv` — `.env` (dev) / environment variables (prod)

## Backend (Supabase)

Schema, RLS policies and the trusted RPCs live in `supabase/migrations/`
(`001` … `008`). Apply them **in order** to your Supabase project before
running the app — see [`supabase/README.md`](../supabase/README.md).

| Migration | Adds |
|-----------|------|
| `001`–`003` | Phase 1: `profiles`, `libraries`, `library_members`, `admin_users`, `register_owner`, Google OAuth fields |
| `004` | RLS helper functions (no recursive policies) |
| `005` | Phase 2.1: library profile columns + write policy |
| `006` | Phase 2.2: `batches` |
| `007` | Phase 2.3/2.4: `students`, `seats`, `seat_allocations`, allocation RPCs, `seat_matrix` |
| `008` | Phase 2.5/2.6: student deactivation bookkeeping, `deactivate_student` / `activate_student` / `transfer_student_batch`, `library_overview` |

The app never writes `seat_allocations` directly: allocation, transfer and
release go through SECURITY DEFINER RPCs that re-check that the seat, the
student and the batch all belong to your library.

## Prerequisites

- [Flutter SDK](https://docs.flutter.dev/get-started/install) (3.13.7+)
- A Supabase project with the **Google** auth provider enabled and
  `mylibrary://login-callback` in the allowed redirect URLs

## Setup

1. **Get your Supabase credentials** — project URL and public **anon key**
   (never the service-role key).

2. **Create the environment file:**

   ```bash
   cp my_library/.env.example my_library/.env
   ```

   Edit `my_library/.env` and fill in:

   ```
   SUPABASE_URL=https://your-project-ref.supabase.co
   SUPABASE_ANON_KEY=your-project-anon-key
   APP_ENV=dev
   AUTH_REDIRECT_URL=mylibrary://login-callback
   ```

   `.env` is gitignored — never commit real credentials.

3. **Apply the database migrations:**

   ```bash
   # Via the Supabase CLI (recommended)
   supabase db push

   # Or paste 001 … 008 into the Supabase SQL Editor, one at a time, in order.
   ```

4. **Install dependencies:**

   ```bash
   cd my_library
   flutter pub get
   ```

## Run

```bash
cd my_library
flutter run
```

- Development uses `.env` (via `flutter_dotenv`).
- For production, set `SUPABASE_URL`, `SUPABASE_ANON_KEY`, and `APP_ENV=prod`
  as environment variables instead of `.env`.

## Analyze & test

```bash
cd my_library
flutter analyze
flutter test
```

`test/` covers the pure logic: time parsing/formatting, the new form
validators, batch windows and overlap detection, seat state derivation and
filtering, money formatting, the student directory filters (search, batch,
seat, status), the student payload and its deactivation bookkeeping, the
library profile payload, and the `library_overview` counts.
`test/fixtures/seat_matrix_fixture.dart` is a real `seat_matrix` response
captured from the migrations, so the Dart models are checked against the actual
backend payload.

The backend itself (schema, RLS, allocation RPCs) is tested separately:

```bash
.venv/bin/python supabase/tests/test_backend.py   # see supabase/tests/README.md
```

> The Flutter SDK is not installed in this sandbox, so `flutter pub get`,
> `flutter analyze`, and `flutter test` must be run locally after setup.

## Security notes

- The Flutter app ships only the Supabase **public anon key**. No
  service-role / secret key is included.
- Sign-in is Google OAuth only; the app never handles Google passwords or
  tokens and never sends SMS OTPs.
- Owner registration creates records with `pending` approval through a
  `SECURITY DEFINER` RPC that derives `user_id`, name, email and avatar from the
  verified session (`auth.uid()` + `auth.users`).
- The optional contact mobile is profile data only — it is not an
  authentication factor.
- RLS policies scope every private table to the caller's `library_id`.
- Approval/suspension is enforced on the backend, not by UI hiding.
- Phase 2 writes require an **approved** `owner`/`staff` membership
  (`library_write_access`); `viewer` members are read-only.
- Seat allocation, transfer and release run in SECURITY DEFINER RPCs that
  validate every id the client sends against the caller's library, so a
  tampered request cannot book another library's seat or student.
- Allocation history is append-only: releasing or transferring a seat stamps
  the old row instead of deleting or overwriting it.
- Students are deactivated, never deleted: the app has no delete path for a
  student and the database exposes none, so fee and seat history survive.
- Status changes and batch transfers run in SECURITY DEFINER RPCs
  (`deactivate_student`, `activate_student`, `transfer_student_batch`) that
  re-check library ownership, so the bookkeeping cannot be forged from the
  client.
- The dashboard reads `library_overview()`, which re-checks that the caller is
  an approved member of that library before returning any count.

## Related

- `design.md` — app design document (screens, flows, data model, security)
- `project.md` — full 5-phase roadmap and acceptance criteria
- `admin_library/` — Next.js Super Admin website (Phase 5, deferred)
