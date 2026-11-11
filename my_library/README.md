# my_library — Flutter Owner App

Library Management SaaS — owner application for physical study libraries /
reading rooms. Built as part of the [Library Management SaaS](../project.md)
roadmap.

**Status:** Phase 1 — Foundation & Owner Onboarding (in progress)

## What this app does

- Lets a library owner register with library name, owner name, and mobile number.
- Sends an OTP via SMS (Supabase Auth + configured SMS provider) and verifies it.
- Creates the owner profile, library, and a `pending` membership through a
  trusted backend RPC (the user is derived from the verified session, never
  trusted from the client).
- Shows an approval-pending screen until a Super Admin approves the owner.
- Blocks protected data for pending / rejected / suspended owners (enforced by
  Row Level Security on the backend).

## Architecture

Feature-first structure under `lib/`:

```
lib/
  app/            # App shell, router (GoRouter), theme
  core/           # Config, errors, utils, shared widgets
  features/       # Feature modules (auth first; more in later phases)
```

- **State management:** Riverpod (`flutter_riverpod`)
- **Routing:** GoRouter (`go_router`) with auth-aware redirect guards
- **Backend:** Supabase (Auth, PostgreSQL, RLS) via `supabase_flutter`
- **Env config:** `flutter_dotenv` — `.env` (dev) / environment variables (prod)

## Backend (Supabase)

The initial schema, RLS policies, and the trusted `register_owner` RPC live in:

```
supabase/migrations/001_initial_schema.sql
```

Apply this migration to your Supabase project before running the app. It
creates `profiles`, `libraries`, `library_members`, `admin_users`, enables RLS,
and defines the registration RPC.

## Prerequisites

- [Flutter SDK](https://docs.flutter.dev/get-started/install) (3.13.7+)
- A Supabase project with the SMS provider configured (for OTP delivery)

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
   ```

   `.env` is gitignored — never commit real credentials.

3. **Apply the database migration:**

   ```bash
   # Via the Supabase CLI (recommended)
   supabase db reset

   # Or paste supabase/migrations/001_initial_schema.sql into the
   # Supabase SQL Editor.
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

> The Flutter SDK is not installed in this sandbox, so `flutter pub get`,
> `flutter analyze`, and `flutter test` must be run locally after setup.

## Security notes

- The Flutter app ships only the Supabase **public anon key**. No
  service-role / secret key is included.
- Owner registration creates records with `pending` approval through a
  `SECURITY DEFINER` RPC that derives `user_id` from `auth.uid()`.
- RLS policies scope every private table to the caller's `library_id`.
- Approval/suspension is enforced on the backend, not by UI hiding.

## Related

- `design.md` — app design document (screens, flows, data model, security)
- `project.md` — full 5-phase roadmap and acceptance criteria
- `admin_library/` — Next.js Super Admin website (Phase 5, deferred)
