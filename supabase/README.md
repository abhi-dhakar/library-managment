# Supabase backend — Phase 1 (Foundation & Owner Onboarding)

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
order (`001`, `002`, then `003`), running them one at a time.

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
| `libraries` | Library records (`id`, `name`, timestamps). |
| `library_members` | Membership linking user ↔ library with `role` and `approval_status` (`pending`\|`approved`\|`rejected`\|`suspended`). Unique `(library_id, user_id)`. |
| `admin_users` | Platform administrators; provisioned securely (no public registration). |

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

## Row Level Security (RLS)

RLS is enabled on all private tables. Policies:

- `profiles`: users read/update their own row only.
- `libraries`: readable only by an **approved** member of that library
  (Phase 1.3 enforcement).
- `library_members`: a user reads their own row always; reads other members of
  their own library only if the caller is **approved**.
- `admin_users`: readable only by existing admins.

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

## Security notes

- The Flutter app ships only the Supabase **public anon key** — never a
  service-role / secret key (see `my_library/.env.example`).
- Approval and suspension are enforced in RLS, evaluated by Postgres on every
  query, so they cannot be bypassed from the Flutter UI.
- All migrations should be reviewed before applying to production.
