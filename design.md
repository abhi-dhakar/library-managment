# Design Document — `my_library` Flutter Owner App

**Product:** Library Management SaaS — owner application  
**Project:** `my_library` (Flutter)  
**Backend:** Supabase (Auth, PostgreSQL, RLS, Edge Functions)  
**Status:** Phase 2 — Student & Seat Management complete (2.1–2.6); Phase 3 next  
**Related:** `project.md` (project roadmap), `admin_library` (Phase 5, deferred)

---

## 1. Overview

`my_library` is a Flutter mobile application for **owners of physical study libraries / reading rooms**. It is **not** a book inventory or book-lending system.

A single Flutter app serves multiple independent library owners. Each owner signs in with **Google (OAuth via Supabase)**, registers their library, and awaits Super Admin approval. Once approved, the owner can manage their library's students, seats, batches, fees and payments.

The platform owner controls which library owners may use the app through approval/suspension in the Super Admin website (Phase 5).

## 2. Product Principles (from `project.md`)

| # | Principle |
|---|-----------|
| 1 | One shared backend serves all registered libraries. |
| 2 | Each library's business data is isolated by `library_id`. |
| 3 | A verified Google account ≠ platform access. Approval is required. |
| 4 | Newly registered owners wait for Super Admin approval (`pending`). |
| 5 | Approval and suspension enforced by the **backend** (RLS + trusted functions), not by UI hiding alone. |
| 6 | Flutter app never contains a Supabase service-role/secret key. Only the public anon key. |
| 7 | Payment history is append-only (Phase 3+). |
| 8 | Build and test the owner app before the Super Admin website. |

## 3. Users & Access Levels

| Actor | How they join | Access |
|-------|---------------|--------|
| **Library Owner** | Signs in with Google in the Flutter app → registers library → `pending` → Super Admin approves | Own libraries they are an approved, non-suspended member of |
| **Super Admin** | Provisioned securely by platform team (Phase 5) | All libraries, owner approvals, platform settings (website, not this app) |

## 4. Architecture

### 4.1 Layering (feature-first)

```
my_library/
  lib/
    main.dart                      # Entry point: config init, Supabase init, run app
    app/
      app.dart                     # MaterialApp + auth-aware routing shell
      router/
        app_router.dart            # GoRouter configuration with auth guards
      theme/
        app_theme.dart             # ThemeData, color tokens
        typography.dart            # TextTheme / font scale
        spacing.dart               # Spacing scale
        components.dart            # Reusable UI component factories (optional)
    core/
      config/
        app_config.dart            # Environment config (dev/prod) via flutter_dotenv
        env.dart                   # Supabase URL / anon key accessors
      errors/
        failure.dart               # Union of failure types (server, network, validation)
        app_exception.dart
      utils/
        validators.dart            # Form field validators
        network_info.dart          # Online/offline reachability
      widgets/
        app_button.dart            # Primary/outline/text button with loading state
        app_text_field.dart        # Labelled text field with validation message
        app_scaffold.dart          # Consistent scaffold wrapper
        loading_state.dart         # Loading indicator widget
        empty_state.dart           # Empty-list / no-data widget
        error_state.dart           # Error display + retry
        offline_state.dart         # Offline banner / indicator
    features/
      auth/
        data/
          supabase_client.dart     # Configured Supabase client (singleton)
          auth_datasource.dart     # Supabase Auth calls
          auth_repository.dart     # Auth business rules + registration RPC
        domain/
          user_model.dart          # Profile + library membership domain model
          auth_provider.dart       # Riverpod notifier for auth state
        presentation/
          login_page.dart          # "Continue with Google"
          auth_callback_page.dart  # OAuth hand-off / membership loading
          registration_page.dart   # Library name + optional contact mobile
          approval_pending_page.dart
      dashboard/                     # Phase 2.6: owner home (overview counts, quick actions)
        data/ domain/ presentation/
      library_profile/               # Phase 2.1: name, hours, capacity, fee defaults
        data/ domain/ presentation/
      batches/                       # Phase 2.2: configurable time slots
        data/ domain/ presentation/
      seats/                         # Phase 2.3/2.4: seats, allocations, matrix
        data/ domain/ presentation/(widgets/)
      students/                      # Phase 2.5: directory, profile, transfer, deactivation
        data/ domain/ presentation/(widgets/)
      onboarding/
      fees/
      payments/
      receipts/
      messaging/
      reports/
    main.dart
  test/                              # unit tests + fixtures captured from the backend
```

Phase 2 additions under `core/`:

```text
core/
  errors/failure_mapper.dart         # Supabase error -> Failure
  state/async_list_state.dart        # shared loading/empty/error/saving list state
  utils/time_format.dart             # time columns <-> minutes since midnight
  widgets/app_dropdown.dart          # labelled, validating dropdown
  widgets/app_time_field.dart        # time picker field
  widgets/app_bottom_sheet.dart      # sheet layout that survives the keyboard
  widgets/app_snackbar.dart          # consistent success/error feedback
  widgets/app_dialogs.dart           # confirmation for destructive actions
  widgets/stat_card.dart             # metric tile
```

### 4.2 State management

**Riverpod** (`flutter_riverpod`):
- `authProvider` — `AsyncValue<UserModel?>` representing signed-in user + membership/approval status.
- Feature providers added as needed (Phase 2+).
- Providers are scoped so the UI rebuilds on auth state changes (sign in, sign out, approval change).

### 4.3 Routing

**GoRouter** with redirect guards:
- Signed out → `login` (Google sign-in only)
- Signed in but membership not loaded yet → `auth-callback` (spinner)
- Signed in, no library membership → `registration` (onboarding)
- Registered but `pending`/`rejected`/`suspended` → the matching status screen (blocked from dashboard)
- `approved` → `dashboard`
- Sign out clears the Supabase session and routes back to `login`.

Auth guard reads the Riverpod `authProvider` and Supabase auth state stream.

### 4.4 Supabase integration

- Client initialized once in `main.dart` before `runApp`, using URL + anon key from env.
- Only the **public anon key** ships in the Flutter app. No service-role key.
- Auth: **Google OAuth only** — `signInWithOAuth(OAuthProvider.google, redirectTo: 'mylibrary://login-callback')`. No phone OTP, no passwords.
- `supabase_flutter` intercepts the `mylibrary://login-callback` deep link, exchanges the PKCE code, and emits the session on `onAuthStateChange`; `AuthNotifier` listens to that stream.
- After sign-in, a **trusted backend RPC** (`register_owner`) creates `profiles`, `libraries`, `library_members` (status `pending`) using `auth.uid()` — never client-supplied `user_id`/`role`/`library_id`. Owner name, email and avatar are read from `auth.users` (Google identity).
- Every protected DB read goes through RLS policies scoped to the user's `library_id`.

## 5. Registration & Approval Flow (Phase 1.2)

```
Login screen
  ("Continue with Google")
        ↓
Supabase Auth signInWithOAuth(OAuthProvider.google)
  → system browser opens Google consent screen
        ↓  [redirect to mylibrary://login-callback]
supabase_flutter exchanges the code → onAuthStateChange(signedIn)
        ↓
App loads membership for auth.uid()
  ├─ no membership → Registration (onboarding) screen
  │     (library name + optional contact mobile)
  │           ↓
  │     Trusted RPC: register_owner(library_name)
  │       → derives user_id, owner name, email, avatar from the verified
  │         session (auth.users) — never from the client
  │       → creates profile + library + library_members(pending)
  └─ membership exists → route by approval status
        ↓
Approval-Pending screen
  (status: pending; explanation; sign out option)
        ↓  [owner signs out / back in]
App checks approval status on launch
  pending → approval-pending screen
  approved → dashboard
  rejected → rejection screen + support guidance
  suspended → access-disabled message
```

### Security rules enforced
- Client never supplies `user_id`, `role`, `approval_status`, or `library_id` to the RPC.
- RPC reads `auth.uid()` from the verified session.
- `approval_status` default is `pending`; only the backend (Super Admin via trusted operation) can change it to `approved`/`rejected`/`suspended`.
- Flutter reads approval status via RLS-protected queries; UI reflects but does not enforce access.

## 6. Data Model (Phase 1.4 — initial schema)

See `supabase/migrations/001_initial_schema.sql` for the full DDL.

| Table | Purpose |
|-------|---------|
| `profiles` | Auth-linked user profile (`id` = auth user id, `full_name`, `email`, `avatar_url`, optional `mobile`) |
| `libraries` | Library records (`id`, `name`, timestamps) |
| `library_members` | Membership linking user ↔ library with `role` and `approval_status` |
| `admin_users` | Platform administrators (provisioned securely) |

### Phase 2 additions (2.1–2.6)

| Table | Purpose |
|-------|---------|
| `batches` | Configurable daily time slots (`name`, `start_time`, `end_time`, `is_active`, optional `capacity`). Active batches in a library may not overlap. |
| `seats` | Physical seats (`label` unique per library, `is_active`, optional `batch_id` restriction). |
| `students` | Full student record: contact, address, joining date, home batch, `monthly_fee`, `fee_due_day`, `status`, notes, and `deactivated_at` / `deactivation_reason` for soft deactivation. Never deleted. |
| `seat_allocations` | Append-only "student holds seat in batch" history; a row is only ever updated to record its release. |
| `libraries` (+ columns) | `address`, `contact_mobile`, `opening_time`, `closing_time`, `total_seat_capacity`, `default_monthly_fee`, `default_fee_due_day`. |

Trusted RPCs (all `SECURITY DEFINER`, all re-validating membership and
ownership of every id the client sends):

| Function | Purpose |
|----------|---------|
| `allocate_seat(library, seat, student, batch, started_on)` | One transactional allocation with every rule checked. |
| `transfer_seat(allocation, new_seat)` | Releases the old row and allocates the new seat atomically. |
| `release_seat(allocation, reason)` | Stamps `released_at` / `released_by` / `release_reason`. |
| `generate_seats(library, count, prefix, start, batch, padding)` | Bulk creation; skips existing labels; respects capacity. |
| `seat_matrix(library)` | Seats + active allocations + counts in one round trip. |
| `library_write_access(library)` / `is_library_owner(library)` | Authorization helpers for RLS and RPC guards. |
| `deactivate_student(student, release_seats, reason)` | Soft-delete: status → `inactive`, reason and `deactivated_at` stamped, seats released in the same transaction. Returns the number of seats released. |
| `activate_student(student)` | Brings a student back and clears the departure bookkeeping. |
| `transfer_student_batch(allocation, new_batch, new_seat)` | Release + allocate in one transaction, with every id re-validated and both conflict cases rejected. |
| `library_overview(library)` | Dashboard counts: seats, unique students, active allocations, per-batch counts, last five students. |

### Seat sharing policy (decision, project.md 2.2)

Seats are **shared between batches**; they are not permanently assigned to one
student.

- One student + one seat + one batch = one active allocation.
- Active batches in a library cannot overlap in time (trigger), so "one active
  allocation per `(seat, batch)`" is sufficient to prevent double-booking.
- Partial unique indexes enforce one active allocation per `(seat, batch)` and
  per `(student, batch)`.
- A seat may be restricted to a single batch (`seats.batch_id`); otherwise
  every batch may use it.
- Seat states are **derived**, never stored: `disabled` (`is_active = false`),
  `occupied` (≥1 active allocation), `available` (otherwise). "Reserved" is not
  enabled in Phase 2.
- Clients have no INSERT/UPDATE/DELETE policy on `seat_allocations`; seats and
  students are disabled/deactivated rather than deleted, so history survives.

### Student lifecycle (decision, project.md 2.5)

A student is **never deleted** — the app has no delete path for a student and
the database exposes none.

- `deactivate_student()` sets `status = 'inactive'`, stores the owner's reason,
  and stamps `deactivated_at`. It releases the student's active seats in the
  same transaction by stamping the allocation rows
  (`release_reason = 'student deactivated'`), never by removing them.
- A trigger (`trg_students_sync_status_bookkeeping`) keeps `deactivated_at` /
  `deactivation_reason` in sync when the `status` column is written directly,
  so the bookkeeping cannot drift out of step with the status.
- `activate_student()` reverses it and clears the departure fields. The student
  then needs a seat again — a reactivation does not resurrect an allocation.
- Editing a student cannot change the status: the form has no status field, so
  a departure always goes through the RPCs above.
- `transfer_student_batch()` is the only way to move a student between batches;
  it releases and re-allocates atomically, so there is no moment where the
  student is shown without a seat, and both rows stay in the history.

### Dashboard count semantics (decision, project.md 2.6)

One student can hold a seat in more than one batch, so the dashboard reports
two different numbers and says which is which:

- **Students** are counted once each, by `students.status`.
- **Seats** are counted per physical seat; a seat with two active allocations
  is still one occupied seat. Occupancy is measured over enabled seats only.
- **`active_allocations`** counts student + seat + batch pairs, and is the
  "seats in use" figure. It can exceed the active student count.
- **Each batch** reports `active_allocations` (seat planning) *and*
  `assigned_students` (unique active students whose home batch is that one —
  the billing headcount).

`library_overview()` computes all of it server-side in one call, so the
dashboard cannot drift from the database.

### Approval states
`pending` | `approved` | `rejected` | `suspended`

### Key constraints
- `library_members(user_id, library_id)` unique — prevents duplicate memberships.
- FKs: `library_members.library_id → libraries.id`, `library_members.user_id → auth.users.id`, `profiles.id → auth.users.id`.
- Indexes on `library_id` and `user_id` for lookup performance and RLS.

## 7. Screen Inventory (Phase 1)

| Screen | Route | Purpose |
|--------|-------|---------|
| Login | `/login` | Sign in with Google |
| Auth Callback | `/auth-callback` | Transient: completes Google sign-in, loads membership |
| Registration | `/register` | Signed in: enter library name + optional contact mobile |
| Approval Pending | `/approval-pending` | Show pending status; block app |
| Rejected | `/rejected` | Show rejection reason + guidance |
| Suspended / Access Disabled | `/suspended` | Show access-disabled message |
| Dashboard | `/dashboard` | Owner home: library info, seat occupancy, quick actions, batch overview |
| Library profile | `/library` | Phase 2.1 — name, address, contact, hours, capacity, fee defaults |
| Batches | `/batches` | Phase 2.2 — list, create, edit, activate/deactivate, delete |
| Seats | `/seats` | Phase 2.3 — seat list with search and filters, add seat, bulk generate |
| Seat matrix | `/seats/matrix` | Phase 2.4 — grid with legend, filters, tap for details and actions |
| Students | `/students` | Phase 2.5 — directory with search, batch/seat/status filters, add, profile, edit, transfer, activate/deactivate |

Modal sheets (not routes): batch form, seat form, bulk seat generation, seat
details (allocate / transfer / release / enable / edit), seat allocation
(batch + student + start date), seat transfer (pick a free seat in the batch),
student form (add / edit, Phase 2.5), student profile (contact, fee, seats,
history, deactivate / activate) and student transfer (pick a batch, then a
free seat in it)
and the student picker with quick add.

Routing note: the auth guard sends a pending/rejected/suspended owner to their
status screen from **any** location, while an approved owner may open any
protected screen (`/dashboard`, `/library`, `/batches`, `/seats`,
`/seats/matrix`).

## 8. Design System

### 8.1 Theme
- Primary color: deep teal / library-indigo (professional, education-appropriate).
- Surface variants for cards; error/success/warning semantic colors.
- Typography scale: display / headline / title / body / label / caption.
- Consistent border radius (12px cards, 8px inputs), 24px/16px/8px spacing scale.

### 8.2 Reusable components
- `AppButton` — filled / outline / text variants, with `isLoading` state.
- `AppTextField` — label, helper text, error text, obscure text, keyboard type.
- `AppScaffold` — app bar + body with safe-area padding.
- State widgets: `LoadingState`, `EmptyState`, `ErrorState` (with retry), `OfflineState`.

### 8.3 States
Every list/screen handles: **loading**, **empty**, **error**, **offline**, **content**.

## 9. Form Validation & Error Handling

- Validators in `core/utils/validators.dart`: required, mobile format, min length.
- All async calls wrapped consistently → `Failure` (server / network / validation / unknown).
- Errors shown via `ErrorState` / snackbars; never silently swallowed.
- Validation errors shown inline under the relevant field.

## 10. Environment Configuration

- `flutter_dotenv` loads `.env` (dev) / environment variables (prod).
- `AppConfig` exposes: Supabase URL, Supabase anon key, environment flavor, OAuth redirect URL (`AUTH_REDIRECT_URL`, default `mylibrary://login-callback`).
- `.env.example` committed (empty values); `.env` gitignored.
- No secrets in source code.

## 11. Offline Handling

- `connectivity_plus` (or `internet_connection_checker_plus`) monitors reachability.
- `NetworkInfo` abstraction exposes a stream; UI shows `OfflineState` when offline.
- Auth-dependent actions (registration) require online; offline disables submit with a clear message.

## 11.1 Testing

| Layer | Where | How to run |
|-------|-------|------------|
| Backend (schema, RLS, RPCs) | `supabase/tests/test_backend.py` | `.venv/bin/python supabase/tests/test_backend.py` — runs the real migrations against a disposable PostgreSQL 16 and asserts isolation, approval gating and allocation rules as the `authenticated` role. |
| Dart units (models, parsing, formatting, validators) | `my_library/test/` | `cd my_library && flutter test`. `test/fixtures/seat_matrix_fixture.dart` is real `seat_matrix` output, so the Dart models are checked against the actual backend payload. |

The Flutter SDK is not available in the development sandbox used for Phase 2,
so `flutter analyze` / `flutter test` **must be run locally** — the Dart side
of Phase 2 has not been compiled. The SQL side is verified by the harness
above (7 suites / 118 checks).

## 12. Security Summary

| Rule | Implementation |
|------|----------------|
| No service-role key in Flutter | Only anon key shipped; `.env` gitignored |
| Verified Google email ≠ access | Approval status checked in backend on every protected op |
| No client-trusted IDs | RPC derives `user_id` from `auth.uid()` |
| Multi-tenant isolation | RLS on all private tables, keyed by `library_id` + user membership |
| Approval enforced server-side | RLS + RPCs check `approval_status`; Flutter cannot bypass by changing UI |

## 13. Out of Scope (Phase 2)

- Super Admin website (`admin_library`) — Phase 5.
- Deleting a student. Departures are deactivations only, so the seat history
  and the Phase 3 fee ledger survive.
- Fee ledger, payments, receipts, messaging, reports — Phases 3–4.
- Automated WhatsApp delivery — click-to-chat handoff only (Phase 4).
- Book inventory / issuing / returning — outside product scope.

## 14. Fee & Payment Management (Phase 3)

The Phase 3 finance ledger is isolated by `library_id` and keeps fees separate
from the payment events that settle them. Migrations
`009_phase3_fees_and_payments.sql` and `010_recurring_student_monthly_fees.sql` create:

- `fee_records`: student, fee type (`Monthly`, `Admission`, `Other`), billing
  month/year, numeric(12,2) amount, fee date, notes and timestamps;
- `payments`: library/student/fee references, numeric(12,2) amount, method
  (`Cash`, `UPI`, `Bank`), payment date, notes and creation timestamp.

A new student with a configured `monthly_fee` gets the current billing cycle
seeded in the student-insert transaction. Each cycle uses that saved amount and
`fee_due_day` as its fee date. Before ledger/dashboard reads, an idempotent RPC
fills any missed months from `joined_on` through the current cycle for active
students. The Fees screen does not expose fee creation/editing; student details
remain the source of the recurring fee amount and due day.

A fee's paid amount is `sum(payments.amount)` and its remaining balance is
`fee_records.amount - paid`; no floating-point balance is persisted. The ledger
returns the derived Paid / Partially Paid / Pending status and all payment
history. Payment rows are append-only. The backend retains a guarded fee update
RPC, but the regular owner workflow records payments against generated dues.

Trusted functions are `create_fee_record`, `update_fee_record`,
`record_payment`, `student_fee_ledger`, and `fee_overview`. Writes verify the
approved owner/staff's library access and re-validate student, fee and library
ownership inside Postgres. `record_payment` serializes payments on the fee row
before checking the remaining balance, preventing concurrent overpayment.
RLS permits approved same-library members to read fee and payment rows; direct
client writes have no policy and are revoked. Dashboard values include today's
collection, current-month collection, current outstanding balance, students
with dues, and cash/online current-month collection.

Flutter's Fees tab provides student/cycle filtering, payment entry,
remaining/status display, payment history and collection statistics; there is no
manual Add Fee action. The dashboard surfaces a compact fee summary, and
student details link directly to that student's fee history. See
`supabase/tests/README.md` for backend isolation, validation and settlement
coverage.

## 15. Communication, Reports & Release (Phase 4)

Messaging is an explicit owner-controlled handoff: the app creates an encoded
`https://wa.me/<phone>?text=...` link for one student at a time. Recipient scopes
are individual, selected students, all active students, students with pending
fees, or active students in a selected batch. Templates cover fee reminders,
payment confirmations, announcements and custom text with `{name}` and
`{library}` substitutions. International phone normalization uses a user-editable
calling code. A permanent UI notice explains that each prefilled draft must be
reviewed and sent in WhatsApp; the app never sends bulk messages automatically.

Reports are built from current-library rows selected through Supabase RLS and
scoped again to the current `library_id`. Student/status, seat occupancy,
batch-wise students, collections, pending balances, payment history and
financial summaries support weekly, monthly, yearly and custom date ranges;
batch filters apply to the relevant reports. CSV output quotes and escapes
cells and neutralizes spreadsheet formula prefixes. A local PDF writer produces
paginated reports; Android's system Save As picker lets the owner choose where
to store a PDF or CSV.

Migration `011_payment_idempotency.sql` gives each payment submission a unique
request key. A retry with the same key and same payload returns the original
payment; key reuse with changed details is rejected. The payment screen retains
that request key for a retry after an uncertain network response.

Production configuration accepts public Supabase values through build-time
`--dart-define` settings. Android release signing uses a private, ignored
`key.properties` and a user-managed upload keystore; neither credentials nor a
keystore are committed. The Android application ID, signing key, production
Supabase project and final release build still require owner-supplied setup.
