# 06 · Deployment runbook (M15)

How to set up production, release the Android app, back up and restore the
data, and roll back. Nothing secret goes into git: keys and passwords live in
the Supabase dashboard, a password manager, or environment variables.

Steps marked **(sansthan)** cost money, accept terms, or create accounts in
the sansthan's name, so a person from the sansthan does them.

## 1. Production Supabase project

1. **(sansthan)** Create a Supabase organisation and a project in the Mumbai
   region (`ap-south-1`). Use the **Pro plan** from go-live: the Free plan
   keeps no backups and pauses after a week without use (planning report,
   sections 3 and 14). Keep the database password in the password manager.
2. Turn on two-step verification for every person in the Supabase
   organisation (Account → Security). Give dashboard access to as few people
   as possible.
3. Apply the migrations and deploy the server function. Either:
   - **From GitHub (no tools needed):** add two repository secrets under
     Settings → Secrets and variables → Actions: `SUPABASE_ACCESS_TOKEN` (make
     one at https://supabase.com/dashboard/account/tokens) and
     `SUPABASE_DB_PASSWORD` (the project's database password). Then run
     **Actions → Deploy Supabase → Run workflow**. Tick "dry run" first to see
     which migrations it would apply. The project ref defaults to
     `lgdipxpesoeqwyrmxfvj`.
   - **From a developer computer:**
     ```bash
     supabase link --project-ref <project-ref>
     supabase db push          # applies supabase/migrations in order
     supabase functions deploy admin-users
     ```
4. Re-run the workflow (or `supabase db push`) after every new migration.
5. Set up sign-in exactly as in [05 · Sign-in setup](05-sign-in-setup.md):
   email codes (with an SMTP service for real users), Google, the app
   redirect URL, and the first admin with `core.bootstrap_admin`.
6. Check the storage buckets exist and are **private**: `devotee-photos`,
   `sant-photos`, `imports` (Storage in the dashboard). The migrations create
   them; the security test `016_security_review.test.sql` fails if any is
   public.
7. Leave "Allow new users to sign up" on (Authentication → Sign In /
   Providers): new accounts get no access until an admin gives them a role
   or approves their registration.
8. In App settings (Menu → App settings, ADM-10), check that registration is
   on or off as the sansthan wants, the map opens on the right area, and the
   consent text in use is the approved wording.

### Environment file for the app

Copy `app/env/prod.example.json` to `app/env/prod.json` (ignored by git) and
paste the publishable key. It should look like:

```json
{
  "APP_ENV": "prod",
  "SUPABASE_URL": "https://<project-ref>.supabase.co",
  "SUPABASE_PUBLISHABLE_KEY": "<publishable key from Settings → API Keys>"
}
```

Only the publishable key goes in the app. Never put the secret key or the
service-role key in any file under `app/`; CI fails if it finds one.

### Sharp satellite photos (optional, renew every year)

With a free Esri key the satellite map shows single houses. Without one the
app uses photos that need no account but are coarser.

1. Sign in or sign up at https://location.arcgis.com (no card needed; without
   one the service pauses at the monthly limit instead of charging).
2. **My portal → Content → My content → New item → Developer credentials →
   API key credentials**. Choose **Public application**, no item access, and
   only the **Basemap styles service** privilege. Set the longest expiry
   (one year) and leave the referrers empty: a phone app sends none.
3. Copy the key; it is shown once. Save it as the repository secret
   `ESRI_API_KEY`. Actions → Build APK checks it before building.
4. For the Play Store build, also add `"ESRI_API_KEY": "<key>"` to
   `app/env/prod.json`.

The key can be read out of the app, as any map key can, so give it no other
privilege. When it expires the satellite map stops loading on every phone:
make a new key and release a new build before then.

## 2. Android release

### Upload key (once)

1. **(sansthan)** Create the Google Play developer account (one-time fee,
   identity checks) and the app listing. The package name is
   `org.loyabhagat.loya_bhagat`; it cannot change after the first upload.
2. Make the upload key on a trusted computer (Java's `keytool`):
   ```bash
   keytool -genkeypair -keystore loya-bhagat-upload.jks -storetype PKCS12 \
     -alias upload -keyalg RSA -keysize 4096 -validity 10000 \
     -dname "CN=Loya Bhagat"
   ```
3. Keep `loya-bhagat-upload.jks` and its passwords in two safe places (the
   password manager and an offline copy). Never commit it; `*.jks`,
   `*.keystore` and `key.properties` are ignored, and CI fails if one is
   committed.
4. Use **Play App Signing** (the default for new apps): Google keeps the app
   signing key, and this upload key only proves the upload is yours. If the
   upload key is lost, the account owner can ask Google to reset it.

### Building a release

1. Raise the version in `app/pubspec.yaml`: `version: 1.2.0+12` means
   version name 1.2.0 and version code 12. The version code must go up with
   every upload.
2. Tell the build where the key is, either with
   `app/android/key.properties` (copy `key.properties.example`), or with
   environment variables:
   ```bash
   export LB_KEYSTORE_PATH=/secure/path/loya-bhagat-upload.jks
   export LB_KEYSTORE_PASSWORD=...   LB_KEY_ALIAS=upload   LB_KEY_PASSWORD=...
   ```
3. Build the bundle for the Play Store. `LB_REQUIRE_RELEASE_SIGNING=true`
   makes the build stop if no upload key was found, so a debug-signed file
   can never be uploaded:
   ```bash
   cd app
   LB_REQUIRE_RELEASE_SIGNING=true flutter build appbundle --release \
     --dart-define-from-file=env/prod.json
   ```
   The file is `app/build/app/outputs/bundle/release/app-release.aab`.
4. Check it is signed with the upload key:
   ```bash
   keytool -printcert -jarfile build/app/outputs/bundle/release/app-release.aab
   ```
5. **(sansthan)** Upload to the internal testing track first, try it on a
   phone (sign in, open a devotee, the map, a photo), then promote to
   production with a staged rollout (for example 20%).
6. The Play listing needs a privacy policy link and the Data safety form.
   Drafts are in [07](07-privacy-policy.md) and [08](08-play-store-listing.md).
   Play also asks for a public account deletion page: fill in and host
   [site/delete-account.html](../site/delete-account.html) with the policy.
   The app collects names, phone numbers, addresses, photos and location of
   homes, keeps them on Supabase servers, and shares them with no one else.
   **(sansthan)** fills in and submits those forms.

CI builds a release APK on every push with a throwaway key made in the run
and checks its signature, so a broken signing setup shows up before release
day.

## 3. Backups

| What | Where | How often | Kept |
|---|---|---|---|
| Database (Supabase Pro) | Supabase | daily, automatic | 7 days |
| Database, off-site copy | sansthan's own storage, encrypted | weekly | at least 8 weeks |
| Photos and import files | sansthan's own storage, encrypted | weekly | at least 8 weeks |

Point-in-time recovery is a paid add-on; consider it once there is daily data
entry.

### Weekly off-site copy

From a trusted computer with the Supabase CLI, using the database connection
string from the dashboard (Connect → Session pooler). Keep the string in the
password manager, never in a file in this repository.

```bash
export PROD_DB_URL='postgresql://postgres.<ref>:<password>@<pooler-host>:5432/postgres'
day=$(date +%F)
supabase db dump --db-url "$PROD_DB_URL" -f "roles-$day.sql" --role-only
supabase db dump --db-url "$PROD_DB_URL" -f "schema-$day.sql"
supabase db dump --db-url "$PROD_DB_URL" -f "data-$day.sql" --use-copy --data-only
```

Photos and import files are files in Storage, not rows in the database, so
copy the three buckets too, either with `supabase storage cp -r
ss:///devotee-photos ./devotee-photos --experimental` (and the same for
`sant-photos` and `imports`) or with any S3-compatible tool and the project's
Storage S3 keys. Encrypt the folder (for example with `age` or a 7-Zip
password) before it leaves the computer.

### Restore

1. Create a **new** project (never restore over the damaged one, so nothing
   more is lost).
2. Restore the dump:
   ```bash
   psql --single-transaction --variable ON_ERROR_STOP=1 \
     --file roles.sql --file schema.sql \
     --command 'SET session_replication_role = replica' \
     --file data.sql --dbname "$NEW_DB_URL"
   ```
   Or, with Supabase's own daily backups, use Database → Backups → Restore
   in the dashboard.
3. Copy the bucket folders back into Storage.
4. Run the security tests against the new project
   (`supabase test db --db-url "$NEW_DB_URL"`) and check in the app that an
   admin can sign in and open a devotee with a photo.
5. Point the app at the new project: update `env/prod.json`, build and
   release (section 2), or swap the project's custom domain if one is used.

### Restore drill

`scripts/backup-restore-drill.sh` rehearses the whole cycle on scratch
databases: it builds a database from the migrations with 50,000 seeded
devotees, backs it up with `pg_dump`, restores it into an empty database and
checks that every table has the same rows (count and checksum), that Row Level
Security, grants and triggers are the same, that the activity log still
refuses changes, and that an admin's requests still answer.

```bash
PGHOST=... PGPORT=... PGUSER=postgres scripts/backup-restore-drill.sh
```

Last run (18 Dec 2026, PostgreSQL 16): backup 29 MB in 4 s, restore in 6 s,
46 tables and 700,498 rows identical, PASS. Repeat the drill against a real
backup copy before go-live and then every few months.

## 4. Rolling back

- **App:** in Play Console, halt the staged rollout. To go back, build the
  previous code with a **higher** version code and release it; Play does not
  accept a lower one.
- **Database:** migrations only move forward. Undo a change with a new
  migration that reverses it, tested locally with
  `scripts/test-db-plain-postgres.sh`, then `supabase db push`. Never edit a
  migration that has already been applied to production.
- **Lost or damaged data:** restore a backup into a new project (section 3)
  and compare. The activity log (Menu → Activity log) shows who changed what
  and when, with old and new values, which is often enough to put a few
  records right by hand without a restore.

## 5. Checks before each release

All of these run in CI on every push; check they are green on the commit you
release.

| Check | What it proves |
|---|---|
| `flutter analyze`, `flutter test` | app code and screens (260 tests at M15) |
| `supabase test db` | every permission rule, female-photo rule, history rule, plus `016_security_review`: RLS on every table, no direct table grants, every definer function pins `search_path`, anon can call nothing, all buckets private, every data table logged |
| Server function tests | user invite and turn-off function |
| Signed release APK | the signing setup works |
| Secrets check | no secret key, env file or signing key committed |

Speed checks (run by hand on scratch databases, results from 18 Dec 2026):

| Script | Data | Slowest request |
|---|---|---|
| `scripts/perf-dashboard.sh` | 50,000 devotees | under 1 s (M13) |
| `scripts/perf-audit.sh` | 50,000 devotees, 1.35 million activity rows | 41 ms |
