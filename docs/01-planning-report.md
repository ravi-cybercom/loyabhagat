# 01 · Project Planning Report
## Swaminarayan Sampraday Devotee Management System

Status: **Draft for review. No application code will be written until this is approved.**
Version 0.1 · 17 Dec 2026
Covers: the base specification (sections 1–23) and the additional requirements (address lifecycle, temporary/out-of-town addresses, deceased devotees, admin-only association status, dashboard and map extensions, normalized database).

Companion documents:
- [02 · Database design, ER diagram, business rules](02-database-design.md)
- [03 · Screen inventory and navigation](03-screen-inventory.md)
- [04 · Development roadmap](04-roadmap.md)

---

## 1. Understanding of the application

A private, Android-first community records system for **one Sansthan with unlimited branches**. It is closer to a small CRM plus a genealogy register than to a contact list:

- **People** (devotees) are the centre. Each has personal data, several contacts, several addresses over time, a branch over time, categories, sevas, associated Sants and a photo.
- **Families** are a graph of verified relationships between people, plus family groups (households). People move between families through marriage without losing their origin.
- **Geography** is a shared tree (country → state → district → city → area). Branches cover parts of it. Editors are limited to parts of it.
- **Lifecycle**: people register, get approved, move house, go away for work, come back, become inactive, pass away. Every one of these is history to keep, not a value to overwrite.
- **Access** is the hardest part: four roles, geographic scope, record-level family access, a gender-based photo restriction, admin-only fields and no exposure of home coordinates. All of it must hold even if someone bypasses the app and calls the API directly.
- **Volume**: thousands of devotees now, tens of thousands later, a few dozen admin/editor users, possibly thousands of devotee logins.

The most valuable outcome is **trustworthy data**: no duplicates, no lost history, no leaks.

---

## 2. Recommended technology stack

| Layer | Recommendation | Why |
|---|---|---|
| App | **Flutter 3 (stable) + Dart**, Material 3, Android first | As requested. One codebase can later add iOS. |
| State management | **Riverpod** (`flutter_riverpod`) | Compile-safe dependency injection and async state (loading/error/data) in one package; easy to test without widgets; scales from simple screens to the filter-heavy dashboard and map. Bloc would work too but needs more boilerplate per screen; Provider/GetX are weaker for testing and async. |
| Navigation | `go_router` | Declarative routes, deep links, and permission-based redirects in one place. |
| Backend | **Supabase** (PostgreSQL + Auth + Storage + Edge Functions + RLS) | Recommended. See evaluation below. |
| Database extensions | PostGIS, ltree, pg_trgm, citext | Map queries, geographic scope checks, fuzzy name search/duplicate detection. All available on Supabase. |
| Maps | **MapLibre** (`maplibre_gl` Flutter plugin) + **OpenFreeMap** vector tiles (OpenStreetMap data) | Free, no API key, no billing account. See section 11. |
| Images | Client-side compression (`flutter_image_compress`) producing a full photo and a thumbnail | Keeps storage and bandwidth inside free/low tiers without relying on paid image transformation. |
| Import | `file_picker` + `csv` + an XLSX reader, parsed in a background isolate, sent in batches to a staging table | Section 10. |
| Testing | `flutter_test`, `mocktail`, integration tests; **pgTAP** for database/RLS tests; Supabase CLI for local database and migrations | Security rules must be tested in SQL, not only in the app. |

Dependency policy: every package must be maintained, widely used and justified in the roadmap. No code generation framework is required on day one (Riverpod works without it).

### 2.1 Backend evaluation

Figures read from the official pricing/documentation pages on 17 Dec 2026. Prices are in US dollars and change; re-check before signing up.

| | Supabase Free | Supabase Pro | Aiven Free PostgreSQL | Aiven Developer |
|---|---|---|---|---|
| Price | $0 | from $25/month | $0 | from $5/month |
| Database size | 500 MB | 8 GB included, then $0.125/GB | 1 GB disk | up to 8 GB |
| File storage | 1 GB | 100 GB | none (database only) | none |
| Bandwidth (egress) | 5 GB | 250 GB, then $0.09/GB | not stated | not stated |
| Auth | Included (50,000 monthly active users) | 100,000 MAU | **None** | None |
| Backups | **Not included** | Daily, kept 7 days | Included | Daily |
| Inactivity | **Paused after 1 week inactive** | Never paused | May be powered off when idle | — |
| Other | Shared CPU, 500 MB RAM, 2 free projects | Micro compute included | 1 CPU, 1 GB RAM, 20 connections | 1 CPU |

**Conclusion**
- **Supabase is the right choice.** It provides everything this project needs in one place: Postgres with RLS (the security model depends on it), authentication, private file storage with policies (needed for the photo restriction), Edge Functions (import processing, user administration) and an auto-generated API that a future web portal can reuse.
- **Aiven** is only a database. We would still need to build and host an API server, authentication and file storage, which costs more in time and money than Supabase Pro.
- **Supabase Free is fine for development, but not for production**: it has no backups and pauses after a week without activity. For real devotee data, plan on **Supabase Pro (about $25/month)** from go-live. Losing family records because there was no backup is the single biggest avoidable risk in this project.
- **Migration path / lock-in**: everything important is plain PostgreSQL (tables, functions, RLS policies, migrations in git). The data can be moved to any Postgres host with `pg_dump`. Supabase Auth and Storage are the only Supabase-specific parts, and both have open-source self-hosted versions.

Sources: [Supabase pricing](https://supabase.com/pricing), [Aiven free PostgreSQL](https://aiven.io/docs/products/postgresql/concepts/pg-free-tier), [Aiven developer tier](https://aiven.io/blog/new-developer-tier-for-aiven-for-postgres).

---

## 3. System architecture

```mermaid
flowchart LR
    subgraph Android["Flutter Android app"]
        UI[Presentation: screens, widgets]
        ST[State: Riverpod providers / controllers]
        DOM[Domain: entities, use cases, validation]
        DATA[Data: repositories]
        SB[Supabase client]
        UI --> ST --> DOM --> DATA --> SB
    end
    subgraph Supabase
        AUTH[Auth]
        API[PostgREST API + RPC]
        DB[(PostgreSQL + RLS + PostGIS)]
        STO[Storage: private buckets + policies]
        EF[Edge Functions]
        API --> DB
        EF --> DB
        STO --> DB
    end
    TILES[OpenFreeMap vector tiles]
    NOM[Nominatim reverse geocoding, rate-limited, via Edge Function]
    NAV[External navigation app]
    SB --> AUTH
    SB --> API
    SB --> STO
    SB --> EF
    UI -. map tiles .-> TILES
    EF -. occasional lookup .-> NOM
    UI -. open location .-> NAV
```

Principles:
- **The database is the backend.** Business rules, validation and authorization live in Postgres functions and RLS, so the future web admin portal calls the same functions and gets the same rules. Edge Functions are used only for things Postgres cannot do well: calling the Supabase Admin API (ban/disable users), heavy import processing, and proxying reverse geocoding with caching and rate limits.
- **The app never holds secrets** beyond the public Supabase URL and anon key (which are safe by design because RLS protects data). The service-role key exists only inside Edge Functions.
- **Environments**: `dev` (Supabase Free, local Supabase CLI) and `prod` (Supabase Pro). Configuration via `--dart-define-from-file`, never committed.

### 3.1 Flutter architecture

Feature-first folders with the same four layers inside each feature:

```
lib/
  app/               app shell, router, theme, localization, DI
  core/              errors, result type, formatters, permission service, widgets
  features/
    auth/            presentation / application / domain / data
    devotees/
    addresses/
    families/
    geography/
    branches/
    sants/
    seva/
    categories/
    map/
    dashboard/
    import/
    registration/
    admin_users/
    audit/
```

- **Presentation**: screens and widgets only. No Supabase calls.
- **Application**: Riverpod notifiers / controllers holding screen state, calling use cases.
- **Domain**: plain Dart entities, value objects (phone number, devotee code), validation rules shared by forms and import.
- **Data**: repositories that call Supabase (tables, views, RPC functions, storage) and map JSON to entities.
- **Authorization in the app** is only for UX (hiding menus and buttons). A `PermissionService` loads the user's permission codes after login. The backend enforces the same rules independently.

### 3.2 Backend architecture

- **Schema `public`**: views and RPC functions exposed to the app.
- **Schema `core`** (not exposed): base tables. Clients cannot query them directly; they go through views (which apply column masking) and functions (which apply permission checks).
- **Schema `audit`**: append-only log.
- **Migrations**: Supabase CLI, numbered SQL files in git, applied to dev then prod by CI. Every migration is backwards compatible where practical (add columns/tables first, remove later).
- **API surface** (examples): `rpc/search_devotees`, `rpc/get_devotee_profile`, `rpc/change_address`, `rpc/mark_deceased`, `rpc/set_association_status`, `rpc/record_marriage`, `rpc/add_relationship`, `rpc/map_points(bbox, filters)`, `rpc/dashboard_stats(filters)`, `rpc/import_*`, `rpc/review_registration`.

---

## 4. Database design with table relationships

The full design is in [02-database-design.md](02-database-design.md). Summary of entities:

| Area | Tables |
|---|---|
| Organization | sansthan, branch, branch_coverage |
| Geography | geo_level, geo_unit (tree with ltree path) |
| Devotee core | devotee, devotee_contact, contact_type, devotee_language, language, devotee_vehicle, devotee_photo |
| Addresses | devotee_address (permanent / current residential / temporary / business, with validity periods, ownership, coordinates) |
| Assignments over time | devotee_branch_assignment, devotee_category_assignment, devotee_sant, devotee_seva |
| Lifecycle | devotee_life_status_history, devotee_admin_profile, devotee_association_status_history, admin_note |
| Family | family, family_membership, relationship_type, devotee_relationship |
| Sant / seva | sant, sant_branch, seva_type, category |
| Access | app_user, role, permission, role_permission, user_role, user_geo_scope |
| Workflow | change_request, import_job, import_row |
| Audit | audit_log |

## 5. Entity Relationship Diagram

See section 2 of [02-database-design.md](02-database-design.md) (four Mermaid diagrams that GitHub renders).

---

## 6. Geographical hierarchy

- One **geography tree**: Country → State → District → City → Area, stored in `geo_unit` with a parent link and an `ltree` path (e.g. `in.gj.ahmedabad.ahmedabad_city.maninagar`). New levels can be added later.
- **Branches cover geography** through `branch_coverage` (any level, many units, with dates). This replaces "Branch → Country → …" as a storage structure, for the reasons explained in the database document (one city can belong to two branches, coverage changes, and geography must not be duplicated per branch). Filters still read Branch → Country → State → District → City → Area.
- **Devotees** point to geography only through their addresses (the lowest geo unit), and to a branch through `devotee_branch_assignment`. Both keep history.
- **Scope checks** are a single indexed comparison: `address_path <@ ANY(user_paths)` ("is this address inside one of my assigned areas?").
- **Master data management**: Admins maintain the tree from an admin screen. To start, I suggest seeding India's states and districts and only the cities/areas actually used, then letting admins add areas as devotees are entered. An "add area" shortcut in the address form avoids blocking data entry.

## 7. Family relationship architecture

- Every person is an individual devotee record.
- **Relationships** are directed edges (`A is father of B`) with a configurable `relationship_type`; the inverse edge is created automatically using the other person's gender. Edges have validity dates and a verification status, and are ended rather than deleted.
- **Family groups** (`family` + `family_membership`) represent households such as "Patel family, Maninagar". A person can be a birth member of one family and a marriage member of another. `is_primary` decides which family they are counted under today. This is what "Total Families" counts.
- **Marriage and migration** is one transaction (`fn_record_marriage`) that adds spouse edges, adds the new family membership, keeps the birth family, and optionally changes address and branch. Nothing historical is removed. Details in the database document, section 3.7.
- **Family details screen**: members with their relationship to the selected person (direct edges plus derived ones such as grandparents through a recursive query), current and previous addresses, current branch, and a "Family history" tab listing ended memberships and relationships.
- **Family tree visualization** (future) can be built on the same edges without schema changes.

## 8. Role-based permission architecture

Permissions, not role names, are checked everywhere. Roles are bundles of permissions; geographic scope is a separate dimension.

| Capability | Admin | Restricted Admin | Editor | Devotee (user) |
|---|---|---|---|---|
| View devotees | All | All | Own scope only | Self + verified family (limited fields) |
| Create devotees | ✓ | ✓ | ✓ in scope | Self-registration only |
| Edit devotees | ✓ | ✓ | ✓ in scope, permitted fields | Via change request |
| Archive devotees | ✓ | ✓ | ✗ (configurable) | ✗ |
| Erase personal data (legal request) | ✓ | ✗ | ✗ | Can request |
| View male photos | ✓ | ✓ | ✓ in scope | Self + family (Q11) |
| View female photos | ✓ | **✗ enforced in DB and storage** | ✓ in scope | Self + family (Q11) |
| View map / coordinates | ✓ | ✓ | ✓ in scope if granted | ✗ |
| Mark deceased | ✓ | ✓ | ✗ (configurable) | ✗ |
| Change association status | ✓ | ✓ | Only if granted | ✗ (cannot even see it) |
| Read admin notes | ✓ | ✓ | Only if granted | ✗ |
| Manage categories | ✓ | ✓ | ✗ | ✗ (cannot see) |
| Manage family relationships | ✓ | ✓ | ✓ in scope | Request only |
| Branches, geography, Sants, seva lists | ✓ | ✓ | ✗ | ✗ |
| Bulk import | ✓ | ✓ | ✗ (configurable) | ✗ |
| Approve registrations | ✓ | ✓ | ✓ in scope (configurable) | ✗ |
| Dashboard | All data | All data | Own scope | ✗ |
| Manage users, roles, permissions | ✓ | ✗ | ✗ | ✗ |
| Activity logs | ✓ | ✗ | ✗ | ✗ |
| App settings | ✓ | ✗ | ✗ | ✗ |

"Configurable" means the permission exists and an Admin can grant it per role or per user. Editors can hold several geographic scopes. All rows above are enforced by RLS/functions; changing API parameters cannot widen access because the database derives the user from the signed JWT, never from a parameter.

## 9. Restricted Admin photograph security

Goal: a Restricted Admin must not be able to obtain a female devotee's photo by any route: profile, family screen, search, map card, a copied URL, or a direct API/storage call.

1. **Private bucket** `devotee-photos`; nothing is public. Object paths are `{devotee_id}/{photo_id}.jpg` and `{devotee_id}/{photo_id}_thumb.jpg`.
2. **Storage RLS policy** on `storage.objects` for SELECT in that bucket: allowed only if `auth_can_view_photo(devotee_id_from_path)` returns true. That function checks: the user can access the devotee (scope/family) **and** (`devotee.gender = 'male'` and `photo.view_male`) or (`devotee.gender = 'female'` and `photo.view_female`). Because the check reads the devotee's *current* gender at request time, correcting a wrong gender immediately changes access.
3. **Signed URLs**: Supabase only creates a signed URL for a user who passes the SELECT policy, so a Restricted Admin cannot create one for a female photo. To also stop URLs leaking between users, the app never stores or shares signed URLs; they are short-lived (e.g. 60 seconds) and created per viewer.
4. **Query layer**: the `photo_path` column is not in any base table the client can read. Views/RPCs return `photo_path = NULL` when `auth_can_view_photo` is false, so lists, family screens and map cards simply show a neutral avatar. The app has no way to know the path.
5. **Thumbnails** follow the same path and policy.
6. **Tests** (pgTAP and integration): as Restricted Admin, try to (a) select the path, (b) create a signed URL, (c) download the object directly, (d) list the bucket folder, for both genders. Only male must succeed.
7. **Edge cases to decide** (Q12): photos of minors; Sant photos (separate bucket, normal access); a devotee whose gender is not set (treated as restricted until set).

## 10. Bulk import architecture

Phones are poor at holding a 20,000-row spreadsheet in memory, and a single Edge Function call has time and memory limits. The design uses a **staging table and small batches**:

1. **Select** a CSV/XLSX file on the device. The original file is uploaded to a private `imports` bucket for traceability.
2. **Parse** in a background isolate, streaming rows (CSV line by line; XLSX sheet by sheet). Show the first rows and the column headers.
3. **Map columns** to fields. Mappings can be saved as templates for files that come in the same format every time.
4. **Stage**: rows are sent in batches of ~500 to `rpc/import_stage_batch`, which writes `import_row` records with the raw and normalized values. Progress bar; the job can be resumed if the app is closed.
5. **Validate** on the server (`rpc/import_validate`): required fields, date formats, phone normalization to E.164, geo unit matching (exact or fuzzy, with a "create missing area" option for admins), branch matching, and **duplicate detection** against existing devotees and within the file (same normalized mobile; or same surname + first name + DOB; or high trigram similarity on full name + father's name). Each row gets an outcome and an error list.
6. **Preview** counts and a filterable table: valid, invalid, possible duplicate. For duplicates the admin chooses skip, import as new, or merge into existing.
7. **Commit** in batches (`rpc/import_commit_batch`), each in its own transaction, writing devotees, contacts, addresses and branch assignments, and audit entries tagged with the import job.
8. **Summary**: total, imported, failed, duplicate, missing required fields, validation errors. **Download failed rows** as CSV with an `error` column, ready to fix and re-import. Nothing is silently dropped.

Future-ready: the field catalogue already includes `photo_reference` and `latitude/longitude`; they are hidden in the first version and can be switched on without changing the pipeline.

## 11. Map integration architecture

### 11.1 Options evaluated

Figures read from official pages on 17 Dec 2026.

| Option | Cost | Needs card / billing | Limits and restrictions |
|---|---|---|---|
| **Google Maps SDK for Android** | The mobile map itself is listed with an **unlimited free cap**. Other APIs have 10,000 free calls/month each, then per 1,000: Dynamic Maps $7, Geocoding $5, Places Autocomplete $2.83, Routes $5 | **Yes**, a billing account is required for production | Address search and geocoding cost money past the free cap; key must be restricted; terms forbid caching Google data in our database long-term |
| **OpenStreetMap's own tile server** (tile.openstreetmap.org) | Free | No | Heavy use can be blocked without notice; **no SLA**; offline/bulk download forbidden; must send a proper User-Agent; attribution required. Not suitable as the main source for an app. |
| **OpenFreeMap** (OSM data, vector tiles) | **Free**, no API key, no registration, no limit on map views, commercial use allowed | **No** | **No SLA**; offline downloads capped (3,000 tiles / 50 MB per download); attribution required. Fully open source (MIT) and can be self-hosted if needed. |
| **Nominatim** (OSM geocoding) | Free | No | Max **1 request per second** for the whole app; **autocomplete is forbidden**; bulk geocoding discouraged; results must be cached; attribution required. |

Note on the brief: Google's Android map display is not actually billed today, but it still requires a billing account (a card on file), and address search/geocoding are billed beyond the free caps. The open-source route avoids both, so I agree with switching.

Sources: [Google Maps Platform pricing](https://developers.google.com/maps/billing/pricing), [Maps SDK for Android billing](https://developers.google.com/maps/documentation/android-sdk/usage-and-billing), [OpenFreeMap](https://openfreemap.org), [OSM tile usage policy](https://operations.osmfoundation.org/policies/tiles/), [Nominatim usage policy](https://operations.osmfoundation.org/policies/nominatim/), [maplibre_gl on pub.dev](https://pub.dev/packages/maplibre_gl).

### 11.2 Recommendation

- **Renderer**: `maplibre_gl` (MapLibre, BSD licence, maintained by the MapLibre organization). It renders vector tiles on the GPU and has **built-in clustering** for GeoJSON sources, which handles thousands of markers smoothly. Alternative: `flutter_map` with `flutter_map_marker_cluster` (pure Dart, easier custom markers, but raster tiles and Dart-side clustering are slower with many points). I recommend MapLibre; flutter_map is the fallback if MapLibre's Flutter plugin causes problems.
- **Tiles**: OpenFreeMap's hosted style. Fallback plan if it becomes unreliable: self-host a PMTiles extract of India (or the regions we need) in Supabase Storage or another cheap object store; the app only needs a different style URL.
- **Satellite view**: Esri World Imagery when the app is built with `ESRI_API_KEY`, with place names from OpenFreeMap on top. The key is from a free ArcGIS Location Platform account: 2 million tiles a month, no card, and the service pauses at the limit instead of charging. Keys last at most a year (see the deployment runbook). Without a key the app uses EOxCloudless (Sentinel-2 photos, by EOX): no account and no billing; the licence (CC BY-NC-SA 4.0) allows non-commercial use with credit, so it must be replaced if the app ever becomes commercial. One pixel is about 10 metres: good for villages, roads and fields, not for single houses, so the location picker does not offer it. With the Esri photos the picker offers it too.
- **Location picking (no geocoding needed)**: the admin opens the map, searches by choosing the geo unit (e.g. city/area from our own geography table, which moves the map to that area), then drags a pin to the house, or taps "use my current location" (GPS) when standing at the address. This is accurate and costs nothing.
- **Reverse geocoding (optional helper)**: after a pin is placed, an Edge Function may call Nominatim once to suggest a postal code/road name, with caching and a global 1-request-per-second limit, and with the required attribution. It is a convenience only; the form never depends on it. No autocomplete, no bulk geocoding (imports leave coordinates empty, as the spec allows).
- **Navigation**: "Navigate" opens the coordinates in whatever map app the phone has (Google Maps, OsmAnd, etc.) through an Android intent / `geo:` link. This uses no paid API. This replaces the "Google Maps Location" field: we store coordinates and generate the link.
- **Multiple addresses per devotee**: each address type gets its own marker style (Permanent / Current / Temporary / Business). Filters: address type, life status, association status, branch, geography, category, Sant, seva, name.
- **Performance**: the app requests `rpc/map_points(bbox, zoom, filters)`; the server returns only points inside the visible area and inside the user's scope, as GeoJSON with minimal fields (id, type, marker kind). At low zoom the server can return pre-clustered counts per geo unit to keep payloads small. Tapping a marker loads the summary card via `rpc/get_devotee_card(id)`, which applies photo and contact permissions.
- **Privacy**: coordinates are returned only to users with `location.view_coordinates` and only within scope; deceased and archived devotees are excluded unless filtered for. Nothing is publicly reachable.
- **Attribution**: "© OpenStreetMap contributors, OpenMapTiles, OpenFreeMap" stays visible on the map, as the licences require.

## 12. Application screen inventory

See [03-screen-inventory.md](03-screen-inventory.md).

## 13. Development roadmap

See [04-roadmap.md](04-roadmap.md).

## 14. Security considerations

- **Authentication**: Supabase Auth. Recommended sign-in methods and their cost are an open question (Q2): phone OTP is the most natural for devotees but needs a paid SMS provider; Google sign-in and email OTP are free (email needs our own SMTP provider in production because Supabase's built-in sender is only for testing).
- **Admin accounts**: created by Admins only, with mandatory multi-factor authentication (TOTP) for Admin and Restricted Admin.
- **Authorization**: RLS on every table, writes via permission-checking functions, no direct table grants for sensitive data, JWT-derived identity only.
- **Column-level protection**: admin-only data in separate tables; coordinates and photo paths masked in views.
- **Storage**: private buckets only, short-lived signed URLs, policy-based access.
- **Transport**: HTTPS only (Supabase default). No secrets in the APK; service-role key only in Edge Functions; keys rotated if leaked.
- **Input validation**: shared Dart validators for UX, plus `CHECK` constraints and function-level validation as the real gate.
- **Audit**: append-only log for all sensitive actions, including views of female photos and coordinates if you want access auditing (Q13).
- **Backups**: Supabase Pro daily backups (7 days) plus a weekly encrypted `pg_dump` and storage export to a separate location we control. Restore tested before go-live.
- **Device**: no offline copy of the devotee database on phones in version 1 (a lost phone should not leak thousands of records). Cached images cleared on logout. Screenshot blocking (`FLAG_SECURE`) on profile and family screens is optional (Q14).
- **Consent and privacy law**: India's Digital Personal Data Protection Act 2023 applies to this data. The design includes recorded consent (version and time) for personal data, photos, family links and precise location; purpose limitation; correction and erasure procedures; and special care for children's data (parental consent). Please have the consent text reviewed by someone qualified in Indian data protection law before launch.
- **Sensitive labels**: categories (Good/Better/Best/Fresher) and association status describe people; they are admin-only, never shown to devotees, and every change is logged.

## 15. Estimated infrastructure costs and free-tier limitations

| Item | Development | Production (recommended) |
|---|---|---|
| Supabase | Free ($0): fine for building and testing; pauses after 1 week idle, no backups | **Pro from $25/month**: 8 GB DB, 100 GB storage, 250 GB egress, daily backups |
| Maps (OpenFreeMap + MapLibre) | $0 | $0 (optional self-hosted tiles later: a few dollars/month for storage and bandwidth) |
| Reverse geocoding (Nominatim) | $0 | $0 within its usage policy |
| Navigation (external app) | $0 | $0 |
| Email for sign-in/notifications | $0 (Supabase test sender) | A transactional email provider; many have free tiers sufficient for a few hundred emails a day |
| SMS OTP (only if phone login is chosen) | — | Paid per message by the SMS provider; depends on volume |
| Google Play developer account | One-time registration fee | — |
| Off-site backup copy | $0 | Typically under $1/month for a few GB |

**Capacity check against Supabase Pro**: 50,000 devotees × ~5 KB of row data, history and indexes ≈ 250–500 MB. Photos at ~150 KB (full) + ~20 KB (thumbnail) ≈ 8.5 GB for 50,000 people. Both fit comfortably in Pro's included 8 GB database and 100 GB storage. On the Free tier, photos alone would exceed 1 GB after about 6,000 devotees.

## 16. Technical risks and recommendations

| # | Risk | Impact | Recommendation |
|---|---|---|---|
| R1 | Running production on Supabase Free (no backups, pausing) | Data loss, outages | Use Pro from go-live; weekly off-site backup |
| R2 | RLS mistakes leak data across scopes or expose female photos | Severe privacy breach | Permission helper functions in one place; pgTAP tests per role; security review before each release |
| R3 | Duplicates from self-registration and imports | Wrong counts, broken families | Normalized phones, trigram matching, pending approval, merge tool |
| R4 | Heavy data entry on a phone (long forms, imports, map pinning) | Slow adoption, errors | Stepper forms with drafts; import on a tablet; plan the web admin portal as the next phase after Android |
| R5 | OpenFreeMap has no SLA | Map unavailable | Configurable style URL; self-hosted PMTiles fallback |
| R6 | Nominatim policy violations (rate, autocomplete) | App blocked | Server-side proxy, cache, 1 req/s limit, no autocomplete |
| R7 | Gender-based photo rule depends on correct gender data | Photo shown wrongly | Gender required at registration; unknown gender treated as restricted |
| R8 | Ambiguous family access for devotees | Over-sharing inside families (e.g. separated spouses) | Verified relationships only; per-member visibility settings (Q10) |
| R9 | Scope creep (events, donations, attendance) | Delays | Keep to roadmap; architecture leaves room without building them |
| R10 | Gujarati names and search | Hard to find people | Store Gujarati and English names; search both (Q5) |
| R11 | Legal (DPDP Act) obligations | Penalties, loss of trust | Consent flows, erasure procedure, minimal data, legal review |
| R12 | Geography master data quality | Filters and scopes wrong | Seed official states/districts; admin tool to merge duplicate areas |

Critical points where I recommend a different approach than the brief:
1. **Geography is not stored under branches** (section 6). Same filters, but no duplication and coverage can change.
2. **"Delete devotee" becomes archive**, with a separate controlled erasure for legal requests. The brief asks for both delete rights and never losing history; this resolves the conflict.
3. **"Google Maps Location" field is replaced** by coordinates plus a generated navigation link.
4. **Temporary/out-of-town is modelled as details on the current residential address**, with a separate `temporary` type only for additional part-time places (Q4).
5. **Plan a web admin portal soon after the Android release.** The backend is built for it from day one; bulk import, geography maintenance and reviewing hundreds of registrations are much faster on a large screen.
6. **No offline database on devices in version 1**, for privacy.

## 17. Missing requirements and questions requiring clarification

**Must answer before database work starts**
- **Q1 Scale**: roughly how many devotees at launch, and how many admin/editor users? Will devotees self-register from day one, or is the first release admin-only?
- **Q2 Sign-in method** for devotees: phone OTP (needs a paid SMS provider), Google sign-in (free), email OTP (free with an email provider), or a mix? **Answered 17 Dec 2026: Google and email code.**
- **Q3 Devotee ID format**: any existing numbering to keep (e.g. from current registers)? Should branch code be part of it?
- **Q4 Temporary/out-of-town**: OK to store "living away" details (reason, employment location, expected return) on the current residential address, and use the separate Temporary type only for additional part-time places?
- **Q5 Languages and names**: should names be stored in both Gujarati and English script? Should the app UI be bilingual from version 1?
- **Q6 House ownership**: are Owned and Rented enough, or add "Family-owned (parents/relatives)" and "Unknown"?
- **Q7 Association status for new devotees**: start as Under Review until approved, then Active?
- **Q8 Editor scope** *(answered 17 Dec 2026: an editor can see and edit a devotee whose home address or temporary address is inside their area; until addresses exist in M5, the devotee's branch decides)*: which address decides whether a devotee is inside an editor's area: current residential (my suggestion), permanent, or branch assignment? What happens when a devotee moves out of the editor's area: does the editor lose access immediately?
- **Q9 Restricted Admin and other sensitive data**: is the restriction only about female photographs, or also female devotees' contact numbers/addresses?

**Needed before the relevant module**
- **Q10 Family visibility for devotees**: which relationships give a devotee access (household only, parents/children/spouse, siblings)? Which fields can they see (photo, phone, address)? Can an adult hide their data from family members?
- **Q11 Photos for devotees**: can a devotee see photos of their family members, including female members?
- **Q12 Minors**: are children registered as devotees? If so, parental consent, who can log in for them, and photo rules for children.
- **Q13 Access logging**: should the audit log also record *views* of sensitive data (photos, coordinates, profiles), not only changes?
- **Q14 Screenshots**: block screenshots on profile and family screens?
- **Q15 Categories**: does each devotee have exactly one category at a time, or can they have several?
- **Q16 "Near Area"**: what does this field mean: the closest temple/branch area, or a nearby locality for the address?
- **Q17 Sadhu/Sant data**: what fields are needed (title, ashram, mobile)? Do Sants also log in?
- **Q18 Seva**: is seva just "capabilities" (what they can do), or also history of seva actually done (future module)?
- **Q19 Gender values**: only Male/Female, or should other values be supported? This affects the photo rule.
- **Q20 Existing data**: are there current registers or spreadsheets to import? A sample (with fake data) would let me design the import mapping precisely.
- **Q21 Data residency**: should the Supabase project be hosted in the Mumbai region? (Recommended for speed and for keeping Indian devotees' data in India.)
- **Q22 Approval workflow**: can Editors approve registrations in their area, or only Admins?
- **Q23 Deceased devotees and family view**: should family members (devotee role) see that a relative is deceased, and the date?

---

**Next step**: please review, answer the questions above (even partially), and approve or request changes. After approval I'll start with Module 0 (project setup) and Module 1 (database foundation) from the roadmap, one module at a time.
