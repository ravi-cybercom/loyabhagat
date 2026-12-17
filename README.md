# Loya Bhagat · Devotee Management System

Devotee management app for the Swaminarayan Sampraday: devotees, families, branches, geography, Sants, seva, map and dashboards. Flutter (Android first) with a Supabase (PostgreSQL) backend and free OpenStreetMap-based maps.

**Current stage: architecture and planning, awaiting review. No application code yet.**

## Planning documents

| Document | Contents |
|---|---|
| [01 · Planning report](docs/01-planning-report.md) | Understanding, stack, architecture, permissions, photo security, import, maps, security, costs, risks, open questions |
| [02 · Database design](docs/02-database-design.md) | ER diagrams, table definitions, business rules, how permissions are enforced |
| [03 · Screen inventory](docs/03-screen-inventory.md) | Navigation, all screens by role, key user flows |
| [04 · Roadmap](docs/04-roadmap.md) | Modules in build order with scope, dependencies, tests and acceptance criteria |

## Review checklist

- [ ] Technology stack (Supabase, Flutter + Riverpod, MapLibre + OpenFreeMap)
- [ ] Geography as a separate tree with branch coverage
- [ ] Address model, including "living away" on the current residential address
- [ ] Life status and admin-only association status design
- [ ] Permission matrix and Restricted Admin photo enforcement
- [ ] Screen inventory
- [ ] Roadmap order
- [ ] Answers to the open questions in the planning report, section 17
