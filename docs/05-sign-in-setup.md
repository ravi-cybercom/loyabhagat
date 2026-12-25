# 05 · Sign-in setup (M2)

How to set up sign-in for a Supabase project, local or hosted. Nothing in this
document goes into git: client secrets and keys are entered in the Supabase
dashboard or in environment variables only.

## How sign-in works

| Who | How they sign in | Second step |
|---|---|---|
| Everyone | **Email and password** | none |
| Admin, Restricted Admin (and any role with "Needs two-step verification") | as above | a 6-digit code from an **authenticator app** (Google Authenticator, Microsoft Authenticator and similar) |

- People stay signed in on their phone or browser until they sign out or
  remove the app.
- Passwords go straight to Supabase Auth, which keeps only a hash. The app
  asks for at least 8 characters and never stores or logs a password.
- **Create account** on the login screen makes a new account. It has **no
  role** and sees only registration until an admin gives it a role
  (Menu → Users).
- **Forgot password?** emails a link that opens the app and asks for a new
  password. Accounts made before passwords existed use it once to set their
  first one; their roles stay as they are. An admin gives the authenticator
  code before choosing the password.
- **Menu → Change password** changes it while signed in.
- Admins can also add a person in advance (Menu → Users → Add user). That
  person sets their password with "Forgot password?", so this needs working
  email (below). Without it, let the person create their own account in the
  app and then give it a role.
- The second step is enforced **in the database**: until the session has
  passed it, an admin's token carries `aal1` and the database grants none of
  that role's permissions (`core.current_permissions`, migration
  `20261217110000_m2_auth_mfa_roles.sql`).
- If an admin loses their phone, another admin uses Menu → Users → the person
  → **Reset two-step verification**. Keep at least two admins for this reason.

## Hosted Supabase project (dashboard steps)

1. **Email and password**
   - Authentication → Sign In / Providers → Email: enabled.
   - **Confirm email** decides whether a new account must tap an emailed link
     before its first login. Off: the account works at once, but nobody has
     checked that the email belongs to that person, so check who they are
     before giving a role. To turn it off without the dashboard, run
     **Actions → Deploy Supabase** with the action "turn off email
     confirmation". Its `SUPABASE_ACCESS_TOKEN` then also needs the
     permission to write the auth settings (`auth_config_write`); a token made
     only for migrations is refused.
   - **Email delivery:** Supabase's built-in email sends only to members of
     your Supabase team and only 2 emails an hour. For "Forgot password?" to
     reach devotees and staff, connect an email sending service under
     Authentication → Emails → SMTP settings. Several services have free
     tiers; choosing one is a decision for the sansthan.
2. **Google** is not offered in the app. If it is added later, turn "Confirm
   email" back on first: Supabase joins accounts with the same email, so an
   unchecked email must not count as proof.
3. **Redirect URL for the app**
   - Authentication → URL Configuration → Redirect URLs: add
     `org.loyabhagat.app://login-callback`. The emailed links return to the app
     through it (registered in `app/android/app/src/main/AndroidManifest.xml`).
   - For the website, also add its address,
     `https://ravi-cybercom.github.io/loyabhagat/` (see
     [09 · Website](09-website.md)).
4. **Authenticator app (TOTP)**: on by default on every project, free.
5. **Server function**: deploy the user-management function once, and after
   each change:
   ```bash
   supabase functions deploy admin-users
   ```
   It uses the URL and keys that Supabase provides to every function; there
   is nothing to configure.
6. **Database**: `supabase db push` applies the migrations.
7. **First admin**: create your account in the app, then in
   the SQL editor run:
   ```sql
   select core.bootstrap_admin('their-email@example.org');
   ```
   Sign out and in again. The app asks the admin to set up their
   authenticator app before anything else.

## Local development

`supabase start` runs Auth locally with email and password and the
authenticator app enabled; new accounts need no email check. Emails do not
leave your computer: open Mailpit at `http://127.0.0.1:54324` for the
"Forgot password?" link.

Serve the function locally with `supabase functions serve admin-users`.

## Where things are

| Part | File |
|---|---|
| Second-factor rule, role editing, admin helpers | `supabase/migrations/20261217110000_m2_auth_mfa_roles.sql` |
| Database tests | `supabase/tests/database/002_m2_mfa_roles.test.sql` |
| Invite, turn off, reset two-step verification | `supabase/functions/admin-users/` |
| App sign-in and session | `app/lib/core/auth/` |
| App screens | `app/lib/features/auth/`, `app/lib/features/admin/`, `app/lib/features/menu/` |
