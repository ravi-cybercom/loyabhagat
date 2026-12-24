# 05 · Sign-in setup (M2)

How to set up sign-in for a Supabase project, local or hosted. Nothing in this
document goes into git: client secrets and keys are entered in the Supabase
dashboard or in environment variables only.

## How sign-in works

| Who | How they sign in | Second step |
|---|---|---|
| Everyone | **Google** account, or a **6-digit code sent by email** | none |
| Admin, Restricted Admin (and any role with "Needs two-step verification") | as above | a 6-digit code from an **authenticator app** (Google Authenticator, Microsoft Authenticator and similar) |

- The app never asks for or stores a password.
- A new account has **no role** and sees only a "waiting for access" message
  until an admin gives it a role (Menu → Users).
- Admins can also add a person in advance (Menu → Users → Add user). The
  person then signs in with Google or an email code using that same address;
  Supabase links both sign-in methods to one account when the email matches.
- The second step is enforced **in the database**: until the session has
  passed it, an admin's token carries `aal1` and the database grants none of
  that role's permissions (`core.current_permissions`, migration
  `20261217110000_m2_auth_mfa_roles.sql`).
- If an admin loses their phone, another admin uses Menu → Users → the person
  → **Reset two-step verification**. Keep at least two admins for this reason.

## Hosted Supabase project (dashboard steps)

1. **Email codes**
   - Authentication → Sign In / Providers → Email: enabled. Confirm email can
     stay on.
   - With Supabase's **default email**, the message holds a link. Tapping it
     on the phone opens the app (`org.loyabhagat.app://login-callback`) and
     signs in; this needs the redirect URL in step 3. Nothing else to set.
   - Optional, needs custom SMTP: Authentication → Emails → Templates →
     **Magic Link** and **Confirm signup**: replace the link with the code, for example
     `Your sign-in code is {{ .Token }}`. (The local template is in
     `supabase/templates/email-code.html`.)
   - **Email delivery:** Supabase's built-in email sends only to members of
     your Supabase team and only 2 emails an hour. To send codes to devotees
     and staff, connect an email sending service under Authentication →
     Emails → SMTP settings. Several services have free tiers; choosing one
     is a decision for the sansthan. Google sign-in works without this.
2. **Google**
   - In Google Cloud Console → APIs & Services → Credentials, create an
     **OAuth client ID** of type **Web application**.
   - Authorised redirect URI: `https://<project-ref>.supabase.co/auth/v1/callback`.
   - Copy the client ID and client secret into Supabase → Authentication →
     Sign In / Providers → Google, and enable it.
   - The OAuth consent screen needs the app name, a support email and, before
     public launch, Google's verification of the consent screen.
3. **Redirect URL for the app**
   - Authentication → URL Configuration → Redirect URLs: add
     `org.loyabhagat.app://login-callback`. Google sign-in and the email link return to the app
     through this link (registered in `app/android/app/src/main/AndroidManifest.xml`).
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
7. **First admin**: sign in once in the app (Google or email code), then in
   the SQL editor run:
   ```sql
   select core.bootstrap_admin('their-email@example.org');
   ```
   Sign out and in again. The app asks the admin to set up their
   authenticator app before anything else.

## Local development

`supabase start` runs Auth locally with email codes and the authenticator
app enabled. Emails do not leave your computer: open Mailpit at
`http://127.0.0.1:54324` to read the code.

To try Google sign-in locally, set these two values in your shell (never in
git), turn `auth.external.google.enabled` on in `supabase/config.jsonc`, and
restart:

```bash
export SUPABASE_AUTH_EXTERNAL_GOOGLE_CLIENT_ID=...
export SUPABASE_AUTH_EXTERNAL_GOOGLE_SECRET=...
```

Serve the function locally with `supabase functions serve admin-users`.

## Where things are

| Part | File |
|---|---|
| Second-factor rule, role editing, admin helpers | `supabase/migrations/20261217110000_m2_auth_mfa_roles.sql` |
| Database tests | `supabase/tests/database/002_m2_mfa_roles.test.sql` |
| Invite, turn off, reset two-step verification | `supabase/functions/admin-users/` |
| App sign-in and session | `app/lib/core/auth/` |
| App screens | `app/lib/features/auth/`, `app/lib/features/admin/`, `app/lib/features/menu/` |
