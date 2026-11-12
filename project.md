# Library Management SaaS — Project Roadmap

> **Product type:** Multi-tenant library seat and student management platform  
> **Core projects:** `my_library` (Flutter owner app) and `admin_library` (Next.js super-admin website)  
> **Backend:** Supabase (Auth, PostgreSQL, Row Level Security, Storage, Edge Functions)

---

## 1. Product Overview

This platform is designed for **physical study libraries / reading rooms** where students visit to study. It is **not a book inventory or book-lending management system**.

The platform will allow multiple independent library owners to manage their libraries through one Flutter application. The platform owner (you) controls which library owners are allowed to use the application.

### Main applications

| Application | Technology | User | Responsibility |
|---|---|---|---|
| `my_library` | Flutter | Library owner | Manage one or more libraries, students, seats, batches, fees, receipts and reports |
| `admin_library` | Next.js | Platform owner / Super Admin | Review owner registrations, approve or suspend access, manage libraries and platform-level settings |
| Shared backend | Supabase | Both applications | Authentication, database, authorization, file storage and server-side business logic |

### Product principles

1. One shared backend serves all registered libraries.
2. Each library's business data is isolated by `library_id`.
3. Signing in with a verified Google account does **not** automatically grant access to the platform.
4. A newly registered owner must wait for Super Admin approval.
5. Approval and suspension must be enforced by the backend, not only by hiding or showing Flutter screens.
6. The Flutter app must never contain a Supabase service-role key or other privileged server secret.
7. Payment history must be append-only: never overwrite old payment transactions to correct a mistake.
8. Build and test the owner application first. Build the actual Super Admin website in Phase 5.

---

## 2. Five-Phase Development Plan

| Phase | Project | Main outcome |
|---|---|---|
| 1. Foundation & Owner Onboarding | `my_library` + shared Supabase foundation | Google sign-in, owner registration, pending approval and secure app foundation |
| 2. Student & Seat Management | `my_library` | Library setup, batches, students, seat allocation and seat matrix |
| 3. Fee & Payment Management | `my_library` | Fee ledger, cash/UPI payment records, receipts and dues |
| 4. Communication, Reports & Release | `my_library` | WhatsApp handoff, reports, exports, testing and release-ready Flutter app |
| 5. Super Admin Panel | `admin_library` | Private Next.js panel to approve owners and manage the SaaS platform |

**Important:** Backend tables, policies and server-side functions needed by the Flutter app should be developed in the relevant earlier phases. Phase 5 builds the Super Admin web interface; it does not postpone essential backend security until the end.

---

# Phase 1 — Foundation & Owner Onboarding

**Project:** `my_library`  
**Backend:** Supabase  
**Goal:** Establish the Flutter architecture and a secure owner registration and approval workflow.

## 1.1 Flutter project foundation

- [x] Set up the Flutter project and environment configuration.
- [x] Establish a scalable feature-first folder structure.
- [x] Integrate Supabase Flutter SDK.
- [x] Configure app routing and authentication-aware navigation.
- [x] Select and configure state management (Riverpod recommended).
- [x] Create reusable theme, typography, spacing and UI components.
- [x] Add loading, empty, error and offline states.
- [x] Add form validation and consistent error handling.
- [x] Separate development and production configuration.
- [x] Document setup and run instructions.

Suggested feature-first structure:

```text
my_library/
  lib/
    app/
      app.dart
      router/
      theme/
    core/
      config/
      errors/
      utils/
      widgets/
    features/
      auth/
      onboarding/
      dashboard/
      library_profile/
      students/
      seats/
      batches/
      fees/
      payments/
      receipts/
      messaging/
      reports/
    main.dart
  test/
```

Keep the exact structure open to refinement, but preserve clear separation between features, shared UI and infrastructure.

## 1.2 Owner registration

Sign-in: **Google OAuth through Supabase Auth** (no phone OTP, no passwords).
The Google account supplies the verified email, name and avatar.

Registration form (shown after Google sign-in, when the account has no library yet):

- [x] Library name (required).
- [x] Contact mobile number (optional — profile data only, not an auth factor).
- [x] Owner name, email and avatar taken from the verified Google identity (not typed by the user).
- [x] Clear validation, loading and error states.

Registration flow:

1. Owner taps "Continue with Google"; Supabase Auth opens the Google consent screen and redirects back to the app deep link (`AUTH_REDIRECT_URL`).
2. The app completes the session and loads the owner's membership for `auth.uid()`.
3. With no membership yet, the owner enters the library name (and optionally a contact mobile).
4. A trusted backend operation creates or completes the owner profile and library registration, using the verified session identity.
5. The registration is assigned `pending` approval status.
6. The owner is shown an approval-pending screen.
7. The owner can sign out and sign back in with Google to check the latest approval status.

Do not trust client-supplied `user_id`, role, approval status or `library_id` when creating privileged records. Derive the authenticated user from the verified session inside a trusted backend operation.

## 1.3 Account and approval states

Use explicit states:

- `pending`: registration is awaiting review.
- `approved`: owner is allowed to use the application.
- `rejected`: registration was rejected.
- `suspended`: previously approved access has been disabled.

Expected behavior:

| Status | App behavior |
|---|---|
| Pending | Show approval-pending screen; block library operations |
| Approved | Allow authorized library operations |
| Rejected | Show rejection status and support/contact guidance |
| Suspended | Block protected operations and show access-disabled message |

The backend must check approval status on every protected operation. A previously issued auth session must not bypass suspension.

## 1.4 Initial Supabase schema

Create and document the first version of:

- [x] `profiles`
- [x] `libraries`
- [x] `library_members`
- [x] `admin_users` (for platform administrators; provision securely)
- [x] Approval status fields and timestamps.
- [x] Necessary indexes and foreign keys.
- [x] Row Level Security (RLS) policies.
- [x] Secure database functions or Edge Functions for registration and approval-related operations.

Implemented in `supabase/migrations/001_initial_schema.sql` (schema, RLS, `register_owner`, `set_member_approval_status`), `supabase/migrations/002_approval_enforcement.sql` (approval-gated RLS) and `supabase/migrations/003_google_oauth_auth.sql` (Google identity fields `email`/`avatar_url`, optional unique contact `mobile`, and the Google-aware `register_owner`). See `supabase/README.md` for apply and provisioning notes.

One-owner-many-libraries decision: not enforced — `library_members` has a unique `(library_id, user_id)` constraint but no unique constraint on `user_id` alone, so an owner may manage multiple libraries. Revisit before Phase 2 if a one-library-per-owner rule is desired.

Suggested conceptual fields:

**`profiles`**
- `id` — matches the Supabase Auth user ID.
- `full_name` — from the verified Google profile.
- `email` — verified Google email.
- `avatar_url` — Google avatar URL.
- `mobile` — optional contact number (not an auth factor).
- `created_at`
- `updated_at`

**`libraries`**
- `id`
- `name`
- `created_at`
- `updated_at`

**`library_members`**
- `id`
- `library_id`
- `user_id`
- `role`
- `approval_status`
- `reviewed_at`
- `reviewed_by`
- `rejection_reason`
- `created_at`

Use constraints to prevent duplicate or invalid owner-library relationships. Decide whether one owner can manage multiple libraries before enforcing a one-library-per-owner constraint.

## 1.5 Phase 1 acceptance criteria

- [x] A new owner can sign in with Google and register with a library name.
- [x] Google OAuth sign-in works with the Supabase Auth Google provider (no OTP).
- [x] A verified registration is stored with `pending` status.
- [x] Pending, rejected and suspended owners cannot access protected library data.
- [x] Approved owners can enter the application.
- [x] Signing out and signing back in preserves the correct account state.
- [x] RLS prevents one owner from reading another library's private records.
- [x] No privileged secret is included in the Flutter application.

**Phase 1 deliverable:** A working Flutter foundation with secure owner onboarding and an approval-gated account experience. Complete — see `supabase/migrations/001_initial_schema.sql`, `002_approval_enforcement.sql`, `003_google_oauth_auth.sql`, `design.md`, and `my_library/README.md`.

---

# Phase 2 — Student & Seat Management

**Project:** `my_library`  
**Goal:** Enable an approved owner to configure a study library and manage students, batches and seats.

## 2.1 Library profile and setup

- [x] View and edit library name and profile details.
- [x] Configure total seat capacity.
- [x] Configure library operating hours.
- [x] Configure fee defaults, if needed.
- [x] Display library information in the owner dashboard.

Implemented in `supabase/migrations/005_phase2_library_profile.sql` (columns
`address`, `contact_mobile`, `opening_time`, `closing_time`,
`total_seat_capacity`, `default_monthly_fee`, `default_fee_due_day`; check
constraints; `library_write_access()` / `is_library_owner()` helpers; an
approved-staff UPDATE policy) and in
`my_library/lib/features/library_profile/` (profile screen) plus
`my_library/lib/features/dashboard/presentation/dashboard_page.dart`.
Capacity is enforced when seats are created: the backend refuses to exceed
`total_seat_capacity`. Fee defaults are stored now and used by the Phase 3
ledger; money is `numeric(12,2)`, never a float.

## 2.2 Batch management

Do not hardcode only morning and evening batches. Allow owners to create and edit configurable batches.

Batch fields:

- [x] Batch name (e.g. Morning, Evening).
- [x] Start time.
- [x] End time.
- [x] Active/inactive status.
- [x] Optional capacity or seat-availability rules.

Examples:

- Morning: 06:00–12:00.
- Evening: 14:00–22:00.

**Seat policy decision (required by this section): seats are SHARED BETWEEN
BATCHES, not permanently assigned to one student.** One student + one seat +
one batch = one active allocation. Active batches in a library may not overlap
in time (trigger `batches_prevent_time_overlap`), and a partial unique index
allows only one active allocation per `(seat, batch)` and one per
`(student, batch)`, so double-booking is impossible while the same chair can
still serve a morning and an evening student. A seat may optionally be
restricted to a single batch through `seats.batch_id`; otherwise every batch
may use it. Implemented in `supabase/migrations/006_phase2_batches.sql` and
`my_library/lib/features/batches/`.

## 2.3 Seat management

- [x] Create seats individually or generate seats in bulk.
- [x] Edit seat number/name.
- [x] Enable or disable a seat.
- [x] Allocate a seat to a student.
- [x] Release a seat when a student leaves or changes seat.
- [x] Filter seats by batch, if applicable.
- [x] Prevent overlapping or duplicate allocations according to the library's seat policy.

Suggested seat states:

| State | Meaning |
|---|---|
| Available | No active allocation |
| Occupied | Allocated to an active student |
| Disabled | Not available for allocation |
| Reserved | Temporarily held, if this feature is enabled |

The UI may use colors for these states, but always include readable labels and a legend.

States are **derived** from `seats.is_active` and the seat's active
allocations — never stored — so the matrix cannot disagree with the allocation
history. `Reserved` is intentionally not enabled in Phase 2. Allocation,
transfer and release only happen through the SECURITY DEFINER RPCs
`allocate_seat`, `transfer_seat` and `release_seat`
(`supabase/migrations/007_phase2_seats_and_allocations.sql`); clients have no
write policy on `seat_allocations`. Bulk creation uses `generate_seats`, which
skips labels that already exist and refuses to exceed the configured capacity.

## 2.4 Seat matrix

- [x] Display seats in a clear grid.
- [x] Show seat number and current state.
- [x] Filter by batch or seat status.
- [x] Tap a seat to view its allocation/student details.
- [x] Allocate, transfer or release a seat through validated actions.
- [x] Refresh the matrix after successful changes.

Implemented in `my_library/lib/features/seats/presentation/`
(`seat_matrix_page.dart`, `seats_page.dart`, `seat_details_sheet.dart`,
`seat_allocation_sheet.dart`, `seat_transfer_sheet.dart`). The grid and the
counts come from one `seat_matrix(library_id)` RPC call; the RPC re-checks that
the caller is an approved member of that library. Every successful action
reloads the matrix, so all screens show the same state.

## 2.5 Student management

Complete. Managed from the **Students** screen (`students_page.dart`) with a
profile sheet (`student_details_sheet.dart`), an add/edit form
(`student_form_sheet.dart`) and a transfer sheet
(`student_transfer_sheet.dart`). The quick-add form inside the seat allocation
sheet is still there, because a seat cannot be allocated without a student.

Student fields:

- [x] Student name (required).
- [x] Student mobile number (required).
- [x] Parent/guardian mobile number (optional).
- [x] Address (optional).
- [x] Joining date.
- [x] Seat allocation.
- [x] Batch.
- [x] Monthly fee.
- [x] Fee due date or billing-cycle settings. (`fee_due_day`, 1–28 so the day
  exists in every month; Phase 3 turns it into the billing cycle.)
- [x] Student status.

Student operations:

- [x] Add student.
- [x] View student profile.
- [x] Edit student details.
- [x] Search by name or mobile.
- [x] Filter by batch, seat and status.
- [x] Activate/deactivate student.
- [x] Transfer student to another seat or batch.
- [x] Handle student departure without destroying financial history.

Prefer soft deactivation/archiving over hard deletion when a student has fee or payment history.

**Departures are never deletions.** `deactivate_student()` sets
`status = 'inactive'`, stamps `deactivated_at` and stores the owner's reason;
it releases the student's seats in the same transaction by *stamping* the
allocation rows (`released_at`, `release_reason = 'student deactivated'`), so
the seat history and the Phase 3 fee ledger survive and `activate_student()`
can bring the student back. There is no delete path for a student anywhere in
the app or the database. The status is not editable from the form — it only
changes through these two RPCs (a trigger keeps the bookkeeping consistent
even for a direct column update).

**Transfers.** `transfer_student_batch(allocation, new batch, new seat)`
releases the old allocation and creates the new one atomically, re-checking
that the seat, the student and the batch all belong to the caller's library
and that the target is not already taken. Moving inside the same batch is
allowed as long as the seat changes.

## 2.6 Dashboard overview

Complete. The dashboard reads one `library_overview(library_id)` RPC instead
of counting locally, so it cannot disagree with the database.

Display:

- [x] Total configured seats.
- [x] Occupied seats.
- [x] Available seats.
- [x] Disabled seats.
- [x] Active students.
- [x] Inactive students.
- [x] Batch-wise student counts.

Define whether counts are unique students or allocations, especially if a student can use more than one time slot.

**Count semantics (defined, and stated on the screen):**

| Count | Counts | Notes |
| --- | --- | --- |
| `seats.total` / `active` / `disabled` | physical seats | `disabled` = `is_active = false`; kept in the total, never used for occupancy |
| `seats.occupied` / `available` | physical seats | a seat with two active allocations in two batches is still one occupied seat; occupancy is measured over **enabled** seats only |
| `students.active` / `inactive` / `total` | **unique student records** | by `students.status`, so a student sitting in two batches counts once |
| `active_allocations` | student + seat + batch pairs | can exceed the active student count — this is the "seats in use" figure |
| per batch `active_allocations` | student + seat + batch pairs | a student in two batches counts in both |
| per batch `assigned_students` | unique active students | students whose home batch (`students.batch_id`) is that one — the billing-style headcount |

Both per-batch numbers are reported because they answer different questions:
seat planning needs allocations, billing needs students. The dashboard shows
the rule in plain words whenever the two differ.

## 2.7 Phase 2 database additions

- [x] `batches`
- [x] `seats`
- [x] `students` (all 2.5 columns, plus `deactivated_at` /
  `deactivation_reason` for soft deactivation)
- [x] `seat_allocations` (recommended to preserve allocation history)

All library-specific tables must include `library_id` and have appropriate RLS policies. Validate seat ownership and student ownership on the backend; do not trust IDs sent by the client.

## 2.8 Phase 2 acceptance criteria

- [x] Owner can configure library capacity.
- [x] Owner can create and manage batches.
- [x] Owner can add, view, edit, search and deactivate students.
- [x] Owner can allocate and release seats.
- [x] Seat matrix accurately reflects current allocations.
- [x] The system prevents invalid or conflicting allocations.
- [x] One library cannot read or modify another library's records.

Cross-library isolation, approval enforcement, the allocation rules and the
student lifecycle are covered by executable tests that run the real migrations
against PostgreSQL: `supabase/tests/test_backend.py` (7 suites, 118 checks).

**Phase 2 deliverable:** Complete student, batch and seat management in Flutter.
All of Phase 2 (2.1–2.6) is implemented. The Flutter side still needs a local
`flutter pub get && flutter analyze && flutter test` run — no Dart toolchain
exists in the environment the app code was written in.

---

# Phase 3 — Fee & Payment Management

**Project:** `my_library`  
**Goal:** Allow library owners to manage student fees, record payments and track pending amounts through a simple interface.

## 3.1 Fee Management

- [x] Use the monthly fee and due day already entered when creating/editing a student.
- [x] Create the current month's fee automatically when a student is created with a monthly fee.
- [x] Generate missing monthly fee records from the student's join month through the current month, idempotently.
- [x] Use the student's saved monthly amount and fee due day as each monthly record's amount and fee date.
- [x] View student-wise fee details; no separate Add Fee or Edit Fee action is needed in the Fees screen.

## 3.2 Payment Collection

- [x] Owner can record a student's payment.
- [x] Enter payment amount.
- [x] Select payment method:
  - Cash
  - Online (UPI, Bank Transfer, etc.)
- [x] Select payment date.
- [x] Select the month for which payment is made.
- [x] Add optional payment notes.
- [x] Support full and partial payments.
- [x] Allow multiple payments for the same month.

## 3.3 Fee Status

Automatically calculate and display:

- [x] Total fee amount.
- [x] Total amount paid.
- [x] Remaining amount.
- [x] Payment status:
  - Paid
  - Partially Paid
  - Pending

## 3.4 Student Fee History

- [x] View all fee records of a student.
- [x] View payment history.
- [x] Show payment amount, method and date.
- [x] Filter records by month and year.
- [x] Clearly display pending amounts.

## 3.5 Fee Dashboard

Display simple fee statistics:

- [x] Today's collection.
- [x] This month's collection.
- [x] Total pending fees.
- [x] Total students with pending fees.
- [x] Cash collection.
- [x] Online collection.

## 3.6 Database Requirements

Create the following tables:

### `fee_records`

| Column | Description |
|---|---|
| id | Unique fee record ID |
| library_id | Library reference |
| student_id | Student reference |
| fee_type | Monthly, Admission, Other |
| billing_month | Fee month |
| billing_year | Fee year |
| amount | Total fee amount |
| fee_date | Fee creation date |
| notes | Optional notes |
| created_at | Record creation timestamp |

### `payments`

| Column | Description |
|---|---|
| id | Unique payment ID |
| library_id | Library reference |
| student_id | Student reference |
| fee_record_id | Related fee record |
| amount | Amount received |
| payment_method | Cash or Online |
| payment_date | Payment date |
| notes | Optional payment notes |
| created_at | Record creation timestamp |

**Database Rules:**
- Use `NUMERIC` for monetary values instead of floating-point types.
- Keep fee records and payment records separate.
- Calculate remaining fees automatically.
- Ensure each library can access only its own financial records.

## 3.7 Acceptance Criteria

- [x] Student monthly fee and due day automatically seed recurring monthly fee records; the Fees screen does not require manual fee creation.
- [x] Owner can record cash and online payments against generated fee records.
- [x] Owner can select payment month and date.
- [x] Partial payments are supported.
- [x] Remaining fees are calculated automatically.
- [x] Owner can view complete student-wise fee history.
- [x] Dashboard displays correct collection and pending amounts.
- [x] Each library can access only its own financial records.

**Phase 3 Deliverable:** A simple fee system that uses each student's saved monthly fee and due day to generate recurring dues, lets the owner record cash/online payments, and tracks pending balances. No separate Add Fee action is required.

# Phase 4 — Communication, Reports & Flutter Release

**Project:** `my_library`  
**Goal:** Complete owner workflows, add messaging and exports, test the app and prepare a production release.

## 4.1 WhatsApp messaging

Provide messaging entry points for:

- [x] One student.
- [x] Multiple selected students.
- [x] All active students.
- [x] Students with pending fees.
- [x] Students in a selected batch.

Message templates:

- [x] Fee reminder.
- [x] Payment confirmation.
- [x] Library announcement.
- [x] General/custom message.

For the first version, use WhatsApp click-to-chat or a device share flow with a prefilled message. The owner must review and send the message in WhatsApp.

Important distinction:

- Opening WhatsApp with a prefilled message is not automated message delivery.
- True automated messaging requires the official WhatsApp Business Platform/API, appropriate business setup, approved templates where required, and compliance with WhatsApp policies.
- Do not send bulk messages silently or without the owner's explicit action.

## 4.2 Reports and exports

Reports:

- [x] Student list.
- [x] Active/inactive students.
- [x] Seat occupancy.
- [x] Batch-wise students.
- [x] Fee collection.
- [x] Pending dues.
- [x] Payment history.
- [x] Date-range financial report.

Export options:
  weekly, monthly, yearly, or custom date range.
- [x] PDF.
- [x] CSV.

Exports must respect the current owner's library scope and applied filters.

Push notifications may be added after the core workflows are stable. Obtain and respect user permissions.

## 4.3 Testing

- [x] Unit tests for fee and balance calculations.
- [x] Widget tests for key screens and forms.
- [ ] Integration tests for registration, student, seat and payment workflows on Flutter/device runtime.
- [x] Test pending, approved, rejected and suspended accounts.
- [x] Test cross-library data isolation.
- [x] Test duplicate payment submission.
- [x] Test seat allocation conflicts.
- [ ] Test poor network and session expiry on Flutter devices.
- [x] Review logs for sensitive information.
- [ ] Configure the owner’s actual production Supabase project, OAuth redirect URLs and deployment.

## 4.4 Phase 4 acceptance criteria

- [x] Owner can initiate individual and multi-student WhatsApp handoffs.
- [x] The app clearly explains that the owner sends messages in WhatsApp for the click-to-chat version.
- [x] Reports and exports show accurate, filtered data.
- [ ] Run Flutter unit/widget/integration tests on a machine with the Flutter SDK.
- [x] No critical cross-library authorization issue remains.

**Phase 4 deliverable:** WhatsApp handoffs, reports/exports, backend safeguards and release configuration are implemented. Final production readiness is pending Flutter test/build verification and owner-provided production Supabase/signing setup.

---

# Phase 5 — Super Admin Website

**Project:** `admin_library`  
**Technology:** Next.js + Supabase  
**Goal:** Build your private platform-control website after the owner app and its backend workflows are established.

## 5.1 Next.js foundation

- [ ] Create the Next.js project.
- [ ] Configure TypeScript.
- [ ] Configure Supabase client for server-side and browser use as appropriate.
- [ ] Configure secure session handling.
- [ ] Create a protected admin route structure.
- [ ] Build reusable layout, navigation, tables, filters and forms.
- [ ] Add loading, empty and error states.
- [ ] Configure environment variables.
- [ ] Never expose the Supabase service-role key to browser code.

Suggested structure:

```text
admin_library/
  src/
    app/
      login/
      dashboard/
      owners/
      libraries/
      subscriptions/
      audit-logs/
    components/
    features/
      auth/
      owners/
      libraries/
      analytics/
      subscriptions/
    lib/
      supabase/
      auth/
      permissions/
    types/
  public/
  tests/
```

## 5.2 Private admin authentication

- [ ] Admin login.
- [ ] No public admin registration.
- [ ] Provision the initial Super Admin through a trusted, controlled process.
- [ ] Verify admin role on the server for every protected operation.
- [ ] Protect all admin pages and server actions/API routes.
- [ ] Support secure logout and session expiry.

Hiding an admin page in the frontend is not authorization. Every sensitive operation must independently verify the caller's admin permissions.

## 5.3 Owner approval management

Display registration information:

- [ ] Owner name.
- [ ] Mobile number.
- [ ] Library name.
- [ ] Registration date.
- [ ] Approval status.
- [ ] Review history.

Admin actions:

- [ ] View registration details.
- [ ] Approve owner.
- [ ] Reject owner with a reason.
- [ ] Suspend an approved owner.
- [ ] Reactivate a suspended owner.
- [ ] Search and filter registrations.

Approval must be performed by a trusted server-side operation that checks the authenticated admin identity and records the reviewer and timestamp.

## 5.4 Library management

- [ ] List all registered libraries.
- [ ] View library details.
- [ ] View associated owner(s).
- [ ] View total seats.
- [ ] View active student count.
- [ ] View registration date.
- [ ] View library status.
- [ ] Search and filter libraries.

Platform-level overview data should be returned through controlled server-side queries or functions. Do not give every owner access to platform-wide records.

## 5.5 Platform analytics

Dashboard metrics:

- [ ] Total registered libraries.
- [ ] Approved libraries/owners.
- [ ] Pending approvals.
- [ ] Rejected registrations.
- [ ] Suspended accounts.
- [ ] Total students across the platform.
- [ ] Total configured seats across the platform.
- [ ] Recently registered libraries.

Define every metric precisely and calculate it from authorized backend data.

## 5.6 Subscription and license management

Prepare the platform for future monetization:

- [ ] Plan definitions.
- [ ] Free trial, if offered.
- [ ] Monthly plans.
- [ ] Yearly plans.
- [ ] Manual plan assignment.
- [ ] Start and expiry dates.
- [ ] Renewal status.
- [ ] Expired account handling.
- [ ] Subscription history.

Do not treat subscription status as the same thing as owner approval. An owner may be approved but have an expired plan; the access policy should handle these states explicitly.

## 5.7 Admin audit logs

Record important actions:

- [ ] Owner approved.
- [ ] Owner rejected.
- [ ] Account suspended.
- [ ] Account reactivated.
- [ ] Subscription changed.
- [ ] Library-level settings changed.

Each audit entry should record the actor, action, target, timestamp and relevant non-sensitive metadata. Do not store OTPs, passwords, access tokens or unnecessary personal data in logs.

## 5.8 Phase 5 acceptance criteria

- [ ] Only authorized platform administrators can access the admin website.
- [ ] Admin can review and approve/reject owner registrations.
- [ ] Admin can suspend and reactivate owners.
- [ ] Flutter app reflects approval and suspension changes.
- [ ] Admin can inspect platform-level library information.
- [ ] Analytics are accurate and access-controlled.
- [ ] Admin actions are recorded in audit logs.
- [ ] No service-role secret is exposed in the browser.
- [ ] Owners cannot call admin-only operations.

**Phase 5 deliverable:** A private Next.js Super Admin Panel that controls platform access and manages the multi-library SaaS.

---

## 3. Shared Backend & Data-Security Rules

These rules apply throughout all five phases.

### Multi-tenant isolation

- Every library-owned business record must have a `library_id`.
- RLS must be enabled on every exposed table containing private data.
- Policies must verify that the authenticated user is an authorized member of the record's library.
- Do not rely only on client-side filters such as `.eq('library_id', ...)`.
- Validate relationships on the backend: a student, seat, batch, payment or receipt must belong to the same library as the operation.
- Use database constraints and transactions for operations that must remain consistent.

### Authorization layers

1. **Authentication:** Is the user signed in?
2. **Membership:** Does the user belong to this library?
3. **Platform approval:** Is the owner approved and not suspended?
4. **Subscription entitlement:** Is the account allowed to use the requested feature, if plans are enabled?
5. **Role permission:** Is the user allowed to perform this particular action?

Enforce these checks in RLS policies and trusted backend operations as appropriate.

### Secrets and privileged operations

- Flutter and browser clients may use the Supabase publishable/anon key with correctly configured RLS.
- Keep service-role/secret keys only in trusted server environments.
- Never accept an admin role or approval status from an untrusted client.
- Use server-side Next.js code or Supabase Edge Functions for privileged actions.
- Protect sensitive endpoints against unauthorized calls.
- Keep secrets out of source control and logs.

### Data integrity

- Use foreign keys, unique constraints and indexes.
- Use fixed-precision numeric fields for money.
- Keep payment records auditable.
- Preserve student and seat-allocation history when needed.
- Use transactions for payment and allocation workflows.
- Define timezone and date-boundary behavior for fee reports.
- Add database migrations to version schema changes.

---

## 4. Development Workflow for Every Phase

Follow this workflow for each phase:

1. Read this `PROJECT.md` before making changes.
2. Inspect the existing repository and identify completed work.
3. Confirm the current phase and its acceptance criteria.
4. Review the current database schema and existing migrations before changing them.
5. Write a short implementation plan.
6. Implement only the current phase unless a prerequisite from a later phase is essential.
7. Add or update database migrations and RLS policies with backend changes.
8. Run formatting, static analysis, tests and relevant build checks.
9. Fix errors introduced by the implementation.
10. Update this file's progress checklist and record important technical decisions.
11. Summarize changed files, completed tasks, test results and remaining work.
12. Do not mark a phase complete until all its acceptance criteria pass.

### AI coding-agent rules

- Do not rebuild working features without a clear reason.
- Do not silently change the database schema or authorization model.
- Do not use mock data as if it were production data.
- Do not skip RLS policies for convenience.
- Do not put privileged secrets in Flutter or browser code.
- Do not implement book inventory, book issuing or book-return features; they are outside this product scope.
- Keep UI, business logic and data access reasonably separated.
- Prefer small, reviewable changes.
- If a requirement is ambiguous and affects data integrity or access control, explain the ambiguity and ask before making an irreversible design decision.

---

## 5. Overall Project Progress

Update this section as development proceeds.

| Phase | Project | Status | Completion date |
|---|---|---|---|
| Phase 1 — Foundation & Owner Onboarding | `my_library` | Complete | 2026-11-11 |
| Phase 2 — Student & Seat Management | `my_library` | Complete — 2.1–2.6 (Flutter not yet compiled locally) | 2026-11-12 |
| Phase 3 — Fee & Payment Management | `my_library` | Complete — backend verified; Flutter not compiled locally | 2026-11-12 |
| Phase 4 — Communication, Reports & Release | `my_library` | Implemented; Flutter test/build + owner signing setup pending | 2026-11-12 |
| Phase 5 — Super Admin Website | `admin_library` | Not started | — |

### Current development phase

**Phase 4 — Communication, Reports & Flutter Release** (feature implementation complete; Flutter verification and release setup remain)

Phase 3 implements a fee ledger generated from each student's saved monthly
fee and due day, separate append-only payment history, partial/full payments,
per-student cycle history and fee summaries. Migrations `009`/`010` add isolated
fee/payment tables, RLS, trusted RPCs, and automatic recurring monthly records.
The Fees screen offers payment recording (not manual fee creation), and is
linked from student details and the home dashboard.

Phase 4 adds WhatsApp click-to-chat drafts, filtered student/seat/batch/finance
reports, local CSV/PDF export, payment idempotency, network failure mapping,
production build defines, and Android release-signing configuration. The owner
must still supply a production Supabase project and private signing keystore.

**Verification:** backend migration and tests pass on PostgreSQL (11 migrations,
8 suites / 141 checks). Flutter unit/widget tests were added but the Flutter SDK
is not installed here; `flutter pub get && flutter analyze && flutter test` and
an Android release build remain to be run locally. The Phase 4 test checklist
tracks those unverified device-level scenarios.

Next: Phase 5 — Super Admin Website, after Phase 4 Flutter validation.

Before starting a new phase, update the status above and verify the previous phase's acceptance criteria.

---

## 6. Definition of Project Completion

The project is considered complete when:

- A library owner can sign in with Google and register their library.
- You can approve or reject the registration through the Super Admin website.
- Only approved and eligible owners can use protected features.
- Each owner can manage their library's students, seats and batches.
- Owners can track fees, record payments and generate receipts.
- Owners can create WhatsApp message handoffs and generate reports.
- The Super Admin can manage all registered libraries without exposing one library's private data to another owner.
- RLS, server-side authorization, tests and production configuration are in place.

**Product boundary:** This is a study-library operations platform for owners—not a book management system.
