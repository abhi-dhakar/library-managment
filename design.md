# Design Document — `my_library` Flutter Owner App

**Product:** Library Management SaaS — owner application  
**Project:** `my_library` (Flutter)  
**Backend:** Supabase (Auth, PostgreSQL, RLS, Edge Functions)  
**Status:** Phase 1 — Foundation & Owner Onboarding  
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
| Dashboard | `/dashboard` | Owner home (Phase 2+) — gated behind approval |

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

## 12. Security Summary

| Rule | Implementation |
|------|----------------|
| No service-role key in Flutter | Only anon key shipped; `.env` gitignored |
| Verified Google email ≠ access | Approval status checked in backend on every protected op |
| No client-trusted IDs | RPC derives `user_id` from `auth.uid()` |
| Multi-tenant isolation | RLS on all private tables, keyed by `library_id` + user membership |
| Approval enforced server-side | RLS + RPCs check `approval_status`; Flutter cannot bypass by changing UI |

## 13. Out of Scope (Phase 1)

- Super Admin website (`admin_library`) — Phase 5.
- Student, seat, batch, fee, payment, receipt, messaging features — Phases 2–4.
- Automated WhatsApp delivery — click-to-chat handoff only (Phase 4).
- Book inventory / issuing / returning — outside product scope.
