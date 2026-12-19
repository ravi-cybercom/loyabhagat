# Loya Bhagat · Devotee Management System

Devotee management app for the Swaminarayan Sampraday: devotees, families, branches, geography, Sants, seva, map and dashboards. Flutter (Android first) with a Supabase (PostgreSQL) backend and free OpenStreetMap-based maps.

**Current stage:** plan approved 17 Dec 2026. Built so far: M0 (project setup), M1 (database foundation: roles, permissions, audit log, security tests), M2 (sign-in with Google or an email code, two-step verification for admins, user and role management), M3 (geography tree, branches with coverage history, staff areas) M4 (devotee records, contacts, languages, vehicles, branch history, archive), M5 (addresses with history and the free map location picker) M6 (photos, with female photos closed to the Restricted Admin in the database and storage), M7 (marking a devotee deceased, admin-only association status and admin notes, each with history) M8 (categories with history, Sants with branches and photos, seva types, and their links to devotees) M9 (families, relationships with their reverses and history, and marriages that keep the birth family) M10 (search by name, phone, family or place with combined filters, paging and saved searches) M11 (self-registration with approval and duplicate checks, devotee Home and My Family, and change requests applied only on approval) M12 (devotee map with pin groups, filters and a summary card with Navigate, on free OpenStreetMap tiles) M13 (dashboard with counts, charts and a tap through to the devotees behind each number) M14 (bulk import from CSV or Excel with column matching, row checks, duplicate review and a file of the rows not saved) M15 (activity log, devotee history, app settings with versioned consent texts, an automatic security review, a backup and restore drill, and the signed release build) and M16 (account deletion for Google Play: a request in the app, an Admin queue to erase or reject, erase from the profile, and a public request page in `site/`). The app also has its own design system (docs/03, section 4). All planned modules are built; going live needs the steps in the deployment runbook. Open questions are in the planning report, section 17.

## Repository layout

| Path | Contents |
|---|---|
| `docs/` | Approved planning documents (see below) |
| `app/` | Flutter Android app ([app/README.md](app/README.md)) |
| `supabase/migrations/` | Database migrations, applied in filename order |
| `supabase/tests/database/` | pgTAP tests for tables, permissions and security rules |
| `supabase/functions/` | Server functions (Deno), e.g. `admin-users` for invites and turning accounts off |
| `web/` | Records website on GitHub Pages, with its data kept as files in `data/` ([web/README.md](web/README.md)) |
| `data/` | The website's records as JSON files (sample data for now) |
| `scripts/` | Developer scripts |
| `.github/workflows/pages.yml` | Publishes `web/` and `site/` to GitHub Pages (never `data/`) |
| `.github/workflows/ci.yml` | CI: app format/analyze/test, signed release build, database and security tests, server function tests, secret check |

## Planning documents

| Document | Contents |
|---|---|
| [01 · Planning report](docs/01-planning-report.md) | Understanding, stack, architecture, permissions, photo security, import, maps, security, costs, risks, open questions |
| [02 · Database design](docs/02-database-design.md) | ER diagrams, table definitions, business rules, how permissions are enforced |
| [03 · Screen inventory](docs/03-screen-inventory.md) | Navigation, all screens by role, key user flows |
| [04 · Roadmap](docs/04-roadmap.md) | Modules in build order with scope, dependencies, tests and acceptance criteria |
| [05 · Sign-in setup](docs/05-sign-in-setup.md) | Google and email-code sign-in, two-step verification, first admin, hosted project steps |
| [06 · Deployment runbook](docs/06-deployment-runbook.md) | Production project, Android release and signing, backups, restore, rollback, release checks |
| [07 · Privacy policy (draft)](docs/07-privacy-policy.md) | Draft privacy policy for review |
| [08 · Play Store listing (draft)](docs/08-play-store-listing.md) | Listing text, Data safety answers, account deletion answers |
| [site/delete-account.html](site/delete-account.html) | Public page for deletion requests, to host with the privacy policy |

## Local development

Requirements: Flutter 3.50 (stable), Docker, and the [Supabase CLI](https://supabase.com/docs/guides/local-development).

```bash
supabase start          # local Postgres, Auth, Storage; applies supabase/migrations
supabase test db        # runs the pgTAP security tests
cd app && flutter run --dart-define-from-file=env/dev.json
```

Without Docker, the migrations and tests can also run on a plain PostgreSQL 16+ server that has the `postgis` and `pgtap` extensions:

```bash
PGHOST=... PGPORT=... PGUSER=postgres scripts/test-db-plain-postgres.sh
```

### First admin

After the first person signs in once, make them Admin from the Supabase SQL editor (full steps in [docs/05-sign-in-setup.md](docs/05-sign-in-setup.md)):

```sql
select core.bootstrap_admin('their-email@example.org');
```

This function cannot be called from the app. At their next sign-in the app asks them to set up an authenticator app, because Admin needs two-step verification.

## Security model in one paragraph

Base tables live in the `core` schema, which the API does not expose, and app users have no privileges on them. The app calls functions in `public` that check the caller's permissions (taken from their signed login token, never from a parameter) and write an audit entry. Row Level Security is enabled on every table as a second line of defence. See `docs/02-database-design.md` section 5.
