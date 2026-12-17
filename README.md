# Loya Bhagat · Devotee Management System

Devotee management app for the Swaminarayan Sampraday: devotees, families, branches, geography, Sants, seva, map and dashboards. Flutter (Android first) with a Supabase (PostgreSQL) backend and free OpenStreetMap-based maps.

**Current stage:** plan approved 17 Dec 2026. Built so far: M0 (project setup) and M1 (database foundation: roles, permissions, audit log, security tests). Next: M2 (sign-in and user management). Open questions are in the planning report, section 17.

## Repository layout

| Path | Contents |
|---|---|
| `docs/` | Approved planning documents (see below) |
| `app/` | Flutter Android app ([app/README.md](app/README.md)) |
| `supabase/migrations/` | Database migrations, applied in filename order |
| `supabase/tests/database/` | pgTAP tests for tables, permissions and security rules |
| `scripts/` | Developer scripts |
| `.github/workflows/ci.yml` | CI: app format/analyze/test/build, database tests, secret check |

## Planning documents

| Document | Contents |
|---|---|
| [01 · Planning report](docs/01-planning-report.md) | Understanding, stack, architecture, permissions, photo security, import, maps, security, costs, risks, open questions |
| [02 · Database design](docs/02-database-design.md) | ER diagrams, table definitions, business rules, how permissions are enforced |
| [03 · Screen inventory](docs/03-screen-inventory.md) | Navigation, all screens by role, key user flows |
| [04 · Roadmap](docs/04-roadmap.md) | Modules in build order with scope, dependencies, tests and acceptance criteria |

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

After the first person signs up (M2), make them Admin once from the Supabase SQL editor:

```sql
select core.bootstrap_admin('their-email@example.org');
```

This function cannot be called from the app.

## Security model in one paragraph

Base tables live in the `core` schema, which the API does not expose, and app users have no privileges on them. The app calls functions in `public` that check the caller's permissions (taken from their signed login token, never from a parameter) and write an audit entry. Row Level Security is enabled on every table as a second line of defence. See `docs/02-database-design.md` section 5.
