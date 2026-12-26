# 02 · Database Design, ER Diagram and Business Rules

Status: **Draft for review** · Version 0.1 · 17 Dec 2026
Database: PostgreSQL 15+ (Supabase), with the `postgis`, `ltree`, `pg_trgm` and `citext` extensions.

This document covers the base specification and the additional requirements (address lifecycle, temporary/out-of-town addresses, life status, admin-only association status). No SQL has been written yet; this is the design to approve first.

---

## 1. Design principles

1. **Normalized.** No repeated location text, no "address1/address2/address3" columns, no `family_id` column on devotees.
2. **History is never overwritten.** Anything that changes over time (addresses, branch, category, family membership, relationships, life status, association status) is stored as rows with `valid_from` / `valid_to`. The "current" value is the row whose `valid_to IS NULL`.
3. **Soft delete only.** Devotee rows are never hard-deleted by normal operations. A controlled "erasure" procedure exists only for legal data-removal requests (see section 7).
4. **Sensitive data is split into separate tables**, because Postgres Row Level Security works on rows, not columns. Admin-only data (association status, categories, admin notes) lives in tables that regular devotees cannot select at all.
5. **Lookup values are data, not code.** Categories, seva types, relationship types, contact types and statuses that admins may extend are tables.
6. **Every table has** `id uuid`, `created_at`, `created_by`, `updated_at`, `updated_by`. Omitted from the tables below to keep them readable.
7. **All permissions are enforced in the database** (RLS policies + `SECURITY DEFINER` functions with explicit permission checks). The Flutter app is never trusted.

---

## 2. Entity Relationship Diagram

GitHub renders this diagram directly. It is split into four views so each one stays readable.

### 2.1 Organization and geography

```mermaid
erDiagram
    SANSTHAN ||--o{ BRANCH : has
    BRANCH ||--o{ BRANCH_COVERAGE : covers
    GEO_UNIT ||--o{ BRANCH_COVERAGE : "covered by"
    GEO_UNIT ||--o{ GEO_UNIT : "parent of"
    GEO_LEVEL ||--o{ GEO_UNIT : "level of"
    DEVOTEE ||--o{ DEVOTEE_BRANCH_ASSIGNMENT : "assigned to"
    BRANCH ||--o{ DEVOTEE_BRANCH_ASSIGNMENT : includes
    DEVOTEE ||--o{ DEVOTEE_ADDRESS : "lives at"
    GEO_UNIT ||--o{ DEVOTEE_ADDRESS : "located in"

    SANSTHAN { uuid id PK  text name }
    BRANCH { uuid id PK  uuid sansthan_id FK  text name  text code  bool is_active }
    GEO_LEVEL { smallint id PK  text code "country/state/district/city/area" }
    GEO_UNIT { uuid id PK  uuid parent_id FK  smallint level_id FK  text name  ltree path  geography centre }
    BRANCH_COVERAGE { uuid branch_id FK  uuid geo_unit_id FK  date valid_from  date valid_to }
    DEVOTEE_BRANCH_ASSIGNMENT { uuid devotee_id FK  uuid branch_id FK  date valid_from  date valid_to  text reason }
    DEVOTEE_ADDRESS { uuid id PK  uuid devotee_id FK  text address_type  uuid geo_unit_id FK  geography location  date valid_from  date valid_to }
```

### 2.2 Devotee core, contacts and lifecycle

```mermaid
erDiagram
    DEVOTEE ||--o{ DEVOTEE_CONTACT : has
    CONTACT_TYPE ||--o{ DEVOTEE_CONTACT : types
    DEVOTEE ||--o{ DEVOTEE_PHOTO : has
    DEVOTEE ||--o{ DEVOTEE_LANGUAGE : speaks
    LANGUAGE ||--o{ DEVOTEE_LANGUAGE : ""
    DEVOTEE ||--o{ DEVOTEE_VEHICLE : owns
    DEVOTEE ||--o{ DEVOTEE_LIFE_STATUS_HISTORY : "life status"
    DEVOTEE ||--|| DEVOTEE_ADMIN_PROFILE : "admin-only data"
    DEVOTEE ||--o{ DEVOTEE_ASSOCIATION_STATUS_HISTORY : "association status"
    DEVOTEE ||--o{ ADMIN_NOTE : "admin notes"
    DEVOTEE ||--o{ DEVOTEE_CATEGORY_ASSIGNMENT : categorised
    CATEGORY ||--o{ DEVOTEE_CATEGORY_ASSIGNMENT : ""
    DEVOTEE ||--o| APP_USER : "may log in as"

    DEVOTEE { uuid id PK  text devotee_code UK  text first_name  text surname  text gender  date date_of_birth  text life_status  text record_status }
    DEVOTEE_CONTACT { uuid id PK  uuid devotee_id FK  text number_e164  bool is_whatsapp  bool is_primary  text verification_status }
    DEVOTEE_PHOTO { uuid id PK  uuid devotee_id FK  text storage_path  text thumb_path  bool is_current }
    DEVOTEE_LIFE_STATUS_HISTORY { uuid id PK  uuid devotee_id FK  text status  date date_of_death  text death_location }
    DEVOTEE_ADMIN_PROFILE { uuid devotee_id PK  text association_status  uuid current_category_id }
    DEVOTEE_ASSOCIATION_STATUS_HISTORY { uuid id PK  uuid devotee_id FK  text previous_status  text new_status  text reason }
    ADMIN_NOTE { uuid id PK  uuid devotee_id FK  text note  text note_type }
    CATEGORY { uuid id PK  text name  int sort_order  bool is_active }
    DEVOTEE_CATEGORY_ASSIGNMENT { uuid devotee_id FK  uuid category_id FK  date valid_from  date valid_to }
    APP_USER { uuid id PK "= auth.users.id"  uuid devotee_id FK  bool is_active }
```

### 2.3 Family and relationships

```mermaid
erDiagram
    FAMILY ||--o{ FAMILY_MEMBERSHIP : has
    DEVOTEE ||--o{ FAMILY_MEMBERSHIP : "member of"
    DEVOTEE ||--o{ DEVOTEE_RELATIONSHIP : "from"
    DEVOTEE ||--o{ DEVOTEE_RELATIONSHIP : "to"
    RELATIONSHIP_TYPE ||--o{ DEVOTEE_RELATIONSHIP : types
    RELATIONSHIP_TYPE ||--o| RELATIONSHIP_TYPE : "inverse"

    FAMILY { uuid id PK  text family_name  uuid home_branch_id FK  uuid head_devotee_id FK }
    FAMILY_MEMBERSHIP { uuid family_id FK  uuid devotee_id FK  text membership_type "birth/marriage/adoption/other"  date valid_from  date valid_to  bool is_primary }
    DEVOTEE_RELATIONSHIP { uuid id PK  uuid from_devotee_id FK  uuid to_devotee_id FK  smallint relationship_type_id FK  date valid_from  date valid_to  text verification_status }
    RELATIONSHIP_TYPE { smallint id PK  text code  smallint inverse_male_id  smallint inverse_female_id }
```

### 2.4 Sants, seva, users, permissions, import and audit

```mermaid
erDiagram
    SANT ||--o{ DEVOTEE_SANT : ""
    DEVOTEE ||--o{ DEVOTEE_SANT : "associated with"
    SANT ||--o{ SANT_BRANCH : ""
    BRANCH ||--o{ SANT_BRANCH : ""
    SEVA_TYPE ||--o{ DEVOTEE_SEVA : ""
    DEVOTEE ||--o{ DEVOTEE_SEVA : "can do"
    APP_USER ||--o{ USER_ROLE : has
    ROLE ||--o{ USER_ROLE : ""
    ROLE ||--o{ ROLE_PERMISSION : grants
    PERMISSION ||--o{ ROLE_PERMISSION : ""
    APP_USER ||--o{ USER_GEO_SCOPE : "may access"
    GEO_UNIT ||--o{ USER_GEO_SCOPE : ""
    BRANCH ||--o{ USER_GEO_SCOPE : ""
    IMPORT_JOB ||--o{ IMPORT_ROW : contains
    APP_USER ||--o{ AUDIT_LOG : performs
    APP_USER ||--o{ CHANGE_REQUEST : submits

    SANT { uuid id PK  text name  text photo_path  bool is_active }
    SEVA_TYPE { uuid id PK  text name  bool is_active }
    ROLE { smallint id PK  text code "admin/restricted_admin/editor/devotee" }
    PERMISSION { text code PK "e.g. devotee.update, photo.view_female" }
    USER_GEO_SCOPE { uuid user_id FK  uuid geo_unit_id FK  uuid branch_id FK }
    IMPORT_JOB { uuid id PK  text file_path  text status  jsonb column_mapping  int total_rows }
    IMPORT_ROW { uuid id PK  uuid import_job_id FK  int row_number  jsonb raw  jsonb errors  text outcome }
    AUDIT_LOG { bigint id PK  uuid actor_id  text action  text table_name  uuid record_id  jsonb diff  timestamptz at }
    CHANGE_REQUEST { uuid id PK  uuid devotee_id FK  jsonb proposed_changes  text status }
```

---

## 3. Table definitions

Types: `uuid`, `text`, `date`, `timestamptz`, `geography(Point,4326)`, `ltree`. "Lookup" = admin-maintainable table. Enumerations that are fixed by business rules use Postgres enums or `CHECK` constraints; anything admins may extend uses a lookup table.

### 3.1 Organization and geography

**sansthan** — exactly one row for now. `name`, `settings jsonb`. Keeping the table makes multi-Sansthan support possible later without changing every foreign key.

**branch** — `sansthan_id`, `name`, `code` (unique), `address_id` (optional, the branch's own premises), `is_active`, `archived_at`.

**geo_level** (fixed lookup) — `country`, `state`, `district`, `city`, `area`. Stored as a table so that labels can be localized (Gujarati / English) and a level can be added later (e.g. "taluka").

**geo_unit** — one row per country, state, district, city and area.
| Column | Type | Notes |
|---|---|---|
| parent_id | uuid → geo_unit | NULL only for countries |
| level_id | smallint → geo_level | must be one level below the parent's level |
| name / name_gu | text | English and Gujarati names |
| path | ltree | materialized path, e.g. `in.gj.ahmedabad.ahmedabad_city.maninagar`; maintained by trigger |
| centre | geography(Point) | optional, for "zoom to city" |
| postal_codes | text[] | optional, helps address entry |
| is_active | bool | geo units are deactivated, never deleted |

Indexes: GiST on `path`, unique (`parent_id`, lower(`name`)).

**branch_coverage** — which geo units a branch serves. `branch_id`, `geo_unit_id`, `valid_from`, `valid_to`. A branch can cover several countries, states or cities. Coverage of a unit includes all its descendants (via `path`).

> **Architectural correction.** The requested hierarchy is *Sansthan → Branch → Country → State → … → Area*. Geography and branches are actually two independent trees: Ahmedabad exists whether or not a branch covers it, and one city can be split between two branches or move from one branch to another. Storing geography *under* a branch would duplicate "India / Gujarat / Ahmedabad" for every branch and break the moment coverage changes. This design keeps one geography tree and links branches to it through `branch_coverage`. Admins still filter *Branch → Country → State → …* exactly as requested.

**devotee_branch_assignment** — the branch a devotee belongs to, with history. `devotee_id`, `branch_id`, `valid_from`, `valid_to`, `reason`. Partial unique index: one open assignment per devotee.

### 3.2 Devotee

**devotee**
| Column | Type | Notes |
|---|---|---|
| devotee_code | text, unique | human-readable ID, e.g. `LB-000123`, from a sequence |
| first_name, middle_name, surname | text | plus `*_gu` columns for Gujarati script (see open questions) |
| father_name | text | free text; if the father is also a devotee, the link lives in `devotee_relationship` |
| gender | enum `male`, `female` | drives the photo restriction; see open questions |
| date_of_birth | date | nullable; `dob_is_approximate bool` for people who only know the year |
| education, occupation | text | or lookups later |
| blood_group | enum | `A+ … O-`, `unknown` |
| joined_sansthan_on | date | "years associated" is computed from this |
| joined_through_devotee_id | uuid → devotee | "person through whom they joined"; `joined_through_text` if not a devotee |
| near_area_geo_unit_id | uuid → geo_unit | "Near Area" (needs confirmation of meaning) |
| life_status | enum `alive`, `deceased` | default `alive`; current value, history in its own table |
| record_status | enum `pending`, `active`, `rejected`, `archived`, `merged` | registration and soft-delete state; **not** the same as association status |
| merged_into_id | uuid → devotee | set when a duplicate is merged |
| consent_version, consent_at | text, timestamptz | which consent text was accepted, and when |
| notes | text | general notes visible to anyone who can edit the record |

Age is **never stored**. It is computed in queries: `date_part('year', age(date_of_birth))`. Age groups for the dashboard are computed the same way.

**devotee_contact** — `devotee_id`, `contact_type_id` (lookup: mobile, landline, email…), `value_e164` (normalized phone number) or `value_text`, `is_whatsapp`, `is_primary`, `verification_status` (`unverified`, `verified`, `invalid`), `verified_at`. A partial unique index allows one primary mobile per devotee. Phone numbers are normalized to E.164 (`+919876543210`) so duplicate detection works.

**devotee_language** — `devotee_id`, `language_id` (lookup).

**devotee_vehicle** — `devotee_id`, `vehicle_type` (`car`, `bike`, `other`), `count`. Kept as a small table instead of three columns so new vehicle types do not need a migration.

**devotee_photo** — `devotee_id`, `storage_path`, `thumb_path`, `is_current`, `uploaded_by`. The photo's visibility is decided by the devotee's **current gender** at the time of the request, not by a copy stored on the photo row.

**devotee_sant** — many-to-many to `sant`, with `valid_from`, `valid_to`.

**devotee_seva** — many-to-many to `seva_type`, with `level` (optional: `can_help`, `experienced`) and `valid_from`, `valid_to`.

### 3.3 Addresses (additional requirement 1, 2 and 7)

**devotee_address** — one row per address per period. A devotee can have any number of rows.
| Column | Type | Notes |
|---|---|---|
| devotee_id | uuid | |
| address_type | enum `permanent`, `current_residential`, `temporary`, `business` | |
| house_ownership | enum `owned`, `rented`, `family_owned`, `other`, `unknown` | required for `permanent` and `current_residential`; NULL for business. `family_owned` and `unknown` are suggested additions (see questions) |
| geo_unit_id | uuid → geo_unit | the **lowest** known level (normally the area); country/state/district/city are derived from its path, never retyped |
| landmark | text | |
| full_address | text | house number, building, street |
| postal_code | text | |
| location | geography(Point) | latitude/longitude from the map picker; NULL until set |
| location_source | enum `map_pin`, `gps`, `geocoded`, `imported` | how the point was obtained |
| verification_status | enum `unverified`, `verified`, `needs_correction` | plus `verified_by`, `verified_at` |
| valid_from, valid_to | date | `valid_to IS NULL` = current |
| change_reason | text | e.g. "moved for job", "marriage" |
| stay_reason | enum `employment`, `education`, `business`, `marriage`, `medical`, `other` | used when the devotee is living away from home |
| employment_location | text | optional |
| expected_return_date, actual_return_date | date | used for temporary/out-of-town stays |

Rules enforced in the database:
- At most **one current** `permanent` and one current `current_residential` row per devotee (partial unique indexes). Several current `business` and `temporary` rows are allowed.
- Changing an address **closes** the old row (`valid_to = change date`) and inserts a new one in one transaction (`fn_change_address`). Rows are never updated in place except to correct a typing mistake, which is audited.
- Coordinates are readable only through the permission checks in section 5.

Indexes: GiST on `location`; btree on (`devotee_id`, `address_type`) where current; btree on `geo_unit_id`.

> **How "living away from home" works.** For the Ahmedabad → Mumbai example:
> - `permanent` = Ahmedabad family home (unchanged).
> - `current_residential` = Mumbai, `house_ownership = rented`, `stay_reason = employment`, `employment_location = "Andheri"`, `expected_return_date = …`.
> - `temporary` rows are for an *additional* place used part-time (e.g. a weekday hostel while the family flat is the current residence).
>
> "Outside home city" is then computed: the city of the current residential address differs from the city of the permanent address. "Outside assigned branch's area" = the current residential address is not inside any geo unit covered by the devotee's current branch. Neither is stored as a flag, so they can never go stale.
>
> I recommend this over making "temporary" a duplicate of "current residential", which would force admins to type Mumbai twice. This needs your confirmation (open question Q4).

### 3.4 Life status (additional requirement 3)

`devotee.life_status` holds the current value. **devotee_life_status_history** keeps every change: `devotee_id`, `status`, `date_of_death`, `death_location`, `notes`, `changed_by`, `changed_at`. A deceased devotee can be restored to alive (data-entry mistake) only by an Admin, and that change is also recorded. (Built in M7 with its own permission, `devotee.life_status.restore`, held only by Admin.)

When a devotee is marked deceased, `fn_mark_deceased` in one transaction:
1. Writes the history row and sets `devotee.life_status = 'deceased'`.
2. If an `app_user` exists for the devotee: sets `app_user.is_active = false`, bans the auth user through the Supabase Admin API (from an Edge Function) and revokes refresh tokens. The devotee record, photos, addresses and relationships stay untouched.
3. Closes nothing else. Family memberships, relationships, branch and address history remain as they were.
4. Writes an audit entry.

### 3.5 Admin-only association status (additional requirement 4)

**devotee_admin_profile** — one row per devotee, **never selectable by the devotee role**:
`association_status` enum (`active`, `inactive`, `temporarily_away`, `under_review`), `association_status_since`, `current_category_id`.

**devotee_association_status_history** — `devotee_id`, `previous_status`, `new_status`, `reason` (required), `changed_by`, `changed_at`, `admin_notes`.

**admin_note** — `devotee_id`, `note_type` (`general`, `status`, `family`, `verification`), `note`, `visibility` (`admin_only`, `admin_and_editor`).

Rules:
- Changed only through `fn_set_association_status(devotee_id, new_status, reason, notes)`, which checks the `devotee.association_status.update` permission. Editors get that permission only if an Admin grants it.
- No scheduled job or trigger ever changes this status automatically (not for missing logins, not for living away).
- New devotees default to `under_review` until approved, then `active` (needs confirmation, Q7).

### 3.6 Categories

**category** (lookup: Good, Better, Best, Fresher; admins can add more, reorder, deactivate).
**devotee_category_assignment** — `devotee_id`, `category_id`, `valid_from`, `valid_to`, `assigned_by`, `reason`. `devotee_admin_profile.current_category_id` is kept in sync by trigger for fast filtering. Categories are admin-only data, so they also sit outside the devotee-readable `devotee` table.

### 3.7 Family

**family** — a household/family group: `family_name` (e.g. "Patel family, Maninagar"), `home_branch_id`, `head_devotee_id` (optional), `notes`. This is what "Total Families" counts.

**family_membership** — `family_id`, `devotee_id`, `membership_type` (`birth`, `marriage`, `adoption`, `other`), `is_primary` (the family the devotee is counted under today), `valid_from`, `valid_to`, `reason`. A devotee can belong to several families over time and even at once.

**relationship_type** (lookup) — `code` (father, mother, husband, wife, son, daughter, brother, sister, grandfather, grandmother, plus admin-added types), `label_en`, `label_gu`, `inverse_male_id`, `inverse_female_id`. Example: the inverse of *father* is *son* or *daughter* depending on the other person's gender.

**devotee_relationship** — directed edge: `from_devotee_id` is the `relationship_type` *of* `to_devotee_id` ("A is father of B"). `valid_from`, `valid_to`, `verification_status` (`claimed`, `verified`, `rejected`), `source` (`admin`, `self_registration`, `import`).
- `fn_add_relationship` inserts the edge **and** its inverse in one transaction, choosing the inverse type from the other person's gender, so the graph is always consistent.
- Edges are ended (`valid_to`) for divorce or data correction, never deleted.
- A check prevents self-relationships and duplicate open edges.
- Grandparents can be stored directly or derived from two parent edges; derivation is done in a recursive query for the family screen, so only direct relationships need to be entered.

**Marriage and migration (daughter Ahmedabad → London).** `fn_record_marriage(bride, groom, marriage_date, new_family?)` in one transaction:
1. Adds husband/wife edges with `valid_from = marriage_date`.
2. Keeps her `birth` membership in Family A (Ahmedabad) open but sets `is_primary = false`; she remains her parents' daughter forever because those edges are untouched.
3. Adds a `marriage` membership in the husband's family (Family B, London branch) with `is_primary = true`.
4. If her residence changes: closes her current residential address and opens the London one (`change_reason = 'marriage'`).
5. If her branch changes: closes the Ahmedabad branch assignment and opens the London one.
6. Writes one audit entry that references all of the above.

The family screen then shows both families: "Daughter of … (Patel family, Ahmedabad)" and "Wife of … (Shah family, London)", with her previous and current addresses and branches.

(Built in M9. `family` has a readable `family_code` (FAM-00001) and an optional Gujarati name. `relationship_type` has `from_gender`, a `kind` (parent, child, spouse, sibling, grandparent, grandchild and others) and `is_system`; the 16 built-in types keep their codes and reverses, and only their names can change. Admin and Restricted Admin can add types (relationship_type.manage, as seeded). A relationship is ended with `end_kind` (`ended`, or `mistake` for a wrong entry) and a reason; its reverse ends with it, and nothing is deleted. Grandparents, grandchildren, uncles, aunts, in-laws and siblings through a shared parent are worked out on reading, not stored. A member is shown from one person's view ("Father", "Grandfather through Ramesh"). Family members outside the user's areas are shown with name, relationship, life status and branch only. `devotee_record_marriage` adds husband and wife links, can add the moving spouse to the other's family or a new family as the main family while the birth family stays as history, and can move their branch; a branch move never dates before the current branch began. The home address change is offered straight after, prefilled with the reason Marriage. Recording a marriage needs both spouses in the user's areas.)

(Changed after M16, at Vivek's request: the app no longer makes, names or shows families. Devotees are linked straight to their father, mother, brothers, sisters and other relatives, and the profile shows those links and the ones worked out from them. `devotee_create_with_relatives(p, p_relatives, p_link_together)` saves a devotee, their new relatives and the links in one transaction, for the add form. It needs devotee.create and family.manage; new relatives go into the devotee's branch. When asked, relatives are also linked to each other where the entered relations say how (father and mother, parents and siblings, spouse and children), never against what is already recorded. `devotee_record_marriage` is called with family mode `none`. The `family` and `family_membership` tables, their functions and any rows in them are kept but the app does not use them.)

### 3.8 Sant and seva

**sant** — `name`, `name_gu`, `title`, `photo_path`, `is_active`, `notes`.
**sant_branch** — many-to-many with `valid_from`, `valid_to`.
**seva_type** (lookup, admin-extendable; seeded with the nine examples in the spec).

(Built in M8. `sant` keeps `photo_id`; the photo and its thumbnail sit in the private `sant-photos` bucket, readable by active staff with devotee.read or sant.manage. Sant photos are not under the female-photo rule, a working assumption for Q12. `devotee_seva` also has an optional `level`, `can_help` or `experienced`, and every link keeps `end_reason`; links are ended, never deleted.)

### 3.9 Users, roles and permissions

**app_user** — `id` = `auth.users.id`, `devotee_id` (nullable; staff users may not be devotees), `display_name`, `is_active`, `last_login_at`.
**role** — `admin`, `restricted_admin`, `editor`, `devotee` (seeded; admins can create custom roles later).
**permission** — fine-grained codes, e.g. `devotee.read`, `devotee.create`, `devotee.update`, `devotee.archive`, `photo.view_male`, `photo.view_female`, `map.view`, `location.view_coordinates`, `family.manage`, `import.run`, `category.manage`, `devotee.association_status.update`, `admin_note.read`, `user.manage`, `audit.read`, `settings.manage`.
**role_permission**, **user_role** — standard many-to-many.
**user_geo_scope** — `user_id`, `geo_unit_id` and/or `branch_id`. An editor may have several. NULL scope for Admin means "everything".

### 3.10 Registration and change requests

**change_request** — used by self-registration and by devotees editing their own data: `devotee_id`, `submitted_by`, `request_type` (`registration`, `profile_update`, `family_link`), `proposed_changes jsonb`, `status` (`pending`, `approved`, `rejected`, `needs_correction`), `reviewer_id`, `review_note`, `reviewed_at`. Approved changes are applied by `fn_apply_change_request`, so devotees never write directly to protected tables.

*As built in M11 (`core.change_request`):* columns are `request_type`, `user_id`, `devotee_id`, `geo_unit_id` and `branch_id` (registrations only), `proposed jsonb`, `status` (adds `withdrawn`), `review_note`, `reviewed_by`, `reviewed_at`, `result`, `submitted_at`. A registration has no `devotee_id` until it is approved; one open registration per user and one open profile change per devotee. Approval runs inside `registration_review` and `change_request_review`, which reuse the M4, M5 and M9 functions, so the normal checks and history apply. `app_user` gains `consent_version` and `consented_at`.

### 3.11 Bulk import

**import_job** — `file_path` (private bucket), `file_type` (`csv`, `xlsx`), `status` (`uploaded`, `mapping`, `validating`, `ready`, `importing`, `done`, `failed`, `cancelled`), `column_mapping jsonb`, counts (`total`, `valid`, `invalid`, `duplicate`, `imported`), `started_by`, timestamps.
**import_row** — `import_job_id`, `row_number`, `raw jsonb`, `normalized jsonb`, `errors jsonb`, `duplicate_of_devotee_id`, `outcome` (`pending`, `imported`, `skipped`, `failed`, `duplicate`), `devotee_id` (after import).

(Built in M14. `import_job` statuses are `mapping`, `validating`, `ready`, `importing`, `done`, `failed`, `cancelled`; counts are worked out from the rows, not stored, and it also keeps the file's headings and a default branch. `import_row` is keyed by (`import_job_id`, `row_number`) and has `state` (`staged`, `valid`, `invalid`, `duplicate`, `imported`, `skipped`, `failed`), a separate `decision` (`skip` or `import`) for duplicates, `errors` and `warnings` as text arrays, `dup_devotee_ids` and `dup_row` for duplicates in the database and earlier in the file, and `failure` for a row that failed while saving. A new table **import_template** keeps saved column mappings by name. Duplicates also match names that sound alike, through the `fuzzystrmatch` extension. The original files live in the private `imports` bucket, each user in a folder of their own.)

### 3.12 Audit

**audit_log** — append-only, `bigint` identity key: `actor_id`, `action` (`login`, `logout`, `create`, `update`, `archive`, `approve`, `reject`, `relationship_change`, `branch_change`, `address_change`, `photo_change`, `status_change`, `import`, …), `table_name`, `record_id`, `devotee_id`, `diff jsonb` (old/new values of changed columns only), `ip` (if available), `at`.
Written by generic triggers on all business tables plus explicit calls from functions. No role can update or delete audit rows; only `audit.read` can select them. Passwords, tokens and OTPs are never logged (auth is handled by Supabase Auth and never passes through these tables).

(Built in M15. `action` is `insert`, `update` or `delete` for trigger rows, plus named actions such as `login`, `setting_changed`, `consent_published` and the import steps; `diff` is `{"new": …}` for an insert, `{"old": …}` for a delete and `{column: {"old", "new"}}` for an update. The app reads the log only through `audit_list` (ADM-09, `audit.read`) and `devotee_history` (DEV-12, new permission `devotee.history.read`, Admin and Restricted Admin), which hide entries the reader may not see (by kind of record, area and photo gender) and take out storage paths, and map positions without `location.view_coordinates`. Two new configuration tables, read and changed only through functions: **app_setting** (`key` in `registration_open`, `map_start`; `value jsonb`) and **consent_text** (`version`, `body_en`, `body_gu`, `published_at`, `published_by`), whose rows can never be changed or deleted; the newest is the one in force, and `registration_submit` refuses an older version or a registration while it is closed.)

---

## 4. Business rules (consolidated)

**Devotee and registration**
- BR-1 Every devotee has a unique `devotee_code` generated by the database.
- BR-2 Age and years associated are always computed, never typed.
- BR-3 Self-registered devotees start as `record_status = pending` and cannot see anyone else's data until approved. *(As built in M11: the registration stays a request and no devotee record exists until approval, which gives the same result and keeps pending people out of every list.)*
- BR-4 Approval requires: branch assigned, at least one geo unit (current residential), duplicate check completed.
- BR-5 Duplicates are merged, not deleted: the duplicate becomes `merged`, its history and relationships move to the surviving record, and `merged_into_id` points to it.
- BR-6 Deletion in the app means **archive** (`record_status = archived`). Hard deletion only happens through the erasure procedure (BR-40).

**Addresses**
- BR-10 An address change closes the old row and opens a new one; history is never overwritten.
- BR-11 One current permanent and one current residential address per devotee.
- BR-12 House ownership is required for permanent and current residential addresses.
- BR-13 Country/state/district/city come from the selected geo unit, so they can never contradict each other.
- BR-14 "Outside home city" and "outside branch area" are computed, never stored.
- BR-15 Living away never changes association status automatically.

**Life status**
- BR-20 New devotees are `alive`.
- BR-21 Only users with `devotee.life_status.update` (Admin by default) can mark a devotee deceased; date of death is required (approximate allowed).
- BR-22 Marking deceased deactivates any login but deletes nothing.
- BR-23 Deceased devotees are excluded from active lists, maps and statistics by default and shown only when the "Deceased" filter is chosen. Profiles show a clear deceased badge.
- BR-24 Relationships of deceased devotees remain visible to users allowed to see that family.

**Association status**
- BR-30 Only users with `devotee.association_status.update` can change it; a reason is required.
- BR-31 Devotees can never read their own association status, category or admin notes.
- BR-32 Every change is written to history with previous status, new status, reason, user and time.

**Family**
- BR-35 Relationships are stored as two directed edges created together.
- BR-36 Marriage adds new edges and memberships; it never removes birth-family edges.
- BR-37 A devotee user can see a family member only if the relationship is `verified` and the member's visibility rules allow it (Q10). *As built*: `my_family_tree` follows verified relationships up to four steps and returns name, gender, age, branch, life status and the names of missing details, never the details themselves.

**Privacy and security**
- BR-40 Erasure procedure: an Admin with `devotee.erase` can permanently remove a devotee's personal data on a legal request; the audit log keeps only a tombstone (record id, date, who approved). *As built (M16)*: any signed-in user can ask for deletion (`core.deletion_request`, one open request per user, withdrawable). An Admin with `devotee.erase` decides it as **erase**, **sign-in only** (the record is kept, a reason is required) or **reject** (a reason is required); nobody decides their own request. An Admin can also erase from a devotee's profile, with a reason, for a request that came by email or post. Erasing keeps the devotee row with its id, code, gender and life status, sets the name to "Erased Devotee", `record_status = erased` and `erased_at`, deletes contacts, addresses, photos, languages, vehicles, branch, life and association history, admin notes, categories, Sant and seva links and change requests, clears the raw spreadsheet row, and removes the sign-in. **Family relationships and memberships are kept** (BR-45); an erased person no longer appears in any list, search, map, family view or history. Activity-log entries about the person and their sign-in are blanked (only the action, record, time and who did it stay) and one tombstone entry is added; the log otherwise stays append-only, and only an erase may blank an entry. The server function then deletes the photo files and the Supabase sign-in account; if that step fails the request shows Finish removal until it succeeds.
- BR-41 Female devotees' photos are never returned to users without `photo.view_female`, by any query, URL or storage request.
- BR-42 Residential coordinates are returned only to users with `location.view_coordinates` and within their geographic scope. *As built (M12)*: the map functions `map_points` and `map_card` also need `map.view`, so the map needs both permissions.

(Built in M13. `devotee_find` and `dashboard_stats` now share `core.search_matching`, which turns a filter set into the matching devotees, so the list and the dashboard always count the same people. Two filters were added for both: `ownership` (home ownership of the current home) and `outside_home_city` (BR-14, worked out from the cities of the current and permanent addresses, never stored). Association totals count living devotees only; the deceased card counts the deceased among all matches. Parts the user may not see come back empty: association totals without `devotee.association_status.read`, the category chart without `category.read`, pending registrations without `registration.review`. The map's `map_points` accepts the two new filters but does not apply them.)
- BR-43 Editors can read and write only devotees inside their geographic scope: the devotee's current home (residential) address or current temporary address lies inside one of the editor's places, or the devotee's current branch is one of the editor's branches (Q8, answered 17 Dec 2026).

---

## 5. How permissions are enforced in the database

1. **Helper functions** (`SECURITY DEFINER`, `STABLE`, cached per statement):
   - `auth_has_permission(code text) → bool`
   - `auth_geo_scope() → ltree[]` (paths the user may access; empty array for "all" is handled by an `is_global_scope()` flag)
   - `auth_can_access_devotee(devotee_id) → bool` = global scope **or** the devotee's scoping address lies under one of the user's paths **or** the devotee is the user themself **or** a verified family member (devotee role, limited columns).
2. **RLS on every table.** Example for `devotee_address` SELECT: `auth_can_access_devotee(devotee_id)`. Coordinates are additionally protected because the base table is not granted to the `authenticated` role at all; clients read addresses through the view `v_devotee_address`, which returns `location` only when `auth_has_permission('location.view_coordinates')`.
3. **Writes go through functions** (`fn_change_address`, `fn_mark_deceased`, `fn_set_association_status`, `fn_record_marriage`, `fn_apply_change_request`, `fn_import_commit_batch`…). Each checks permissions and scope itself, then writes and audits. Direct INSERT/UPDATE on sensitive tables is not granted to client roles.
4. **Storage policies** on the `devotee-photos` bucket (see the planning report, section 9).
5. **Tests**: every policy gets SQL tests (pgTAP) that log in as each role and try to read and write what they should not.

---

## 6. Index and performance notes

- `pg_trgm` GIN indexes on `first_name`, `surname`, `father_name` (and Gujarati columns) for fuzzy search and duplicate detection.
- btree on `devotee_contact.value_e164`, `devotee.devotee_code`.
- GiST on `geo_unit.path` and `devotee_address.location`.
- Partial indexes `WHERE valid_to IS NULL` on all history tables, since nearly every query asks for the current row.
- A view `v_devotee_current` joins each devotee to its current branch, current residential address, primary contact, life status and (for permitted roles) association status and category. Lists, search and the map read from it with keyset pagination.
- Dashboard counts run as `SECURITY INVOKER` SQL functions over `v_devotee_current`, so RLS automatically limits them to the caller's scope. At tens of thousands of rows these are milliseconds with the indexes above; materialized summaries can be added later if needed.

(Built in M10. Search runs through one function, `devotee_find(filters, after, limit)`, instead of a view. It works out the caller's areas once, then builds a single query from fixed parameters, so it stays fast and never pastes user text into SQL. Free text matches the name search text (every word must appear), a phone number by its digits, an exact email, a family name or code (with family.read), and a close spelling of a single word through `pg_trgm`. Filters combine with AND, and the values inside one filter with OR: branches, a place with the address types to look at (current home and temporary by default), gender, age range, blood group, life status (deceased hidden unless asked for), archived (devotee.archive), association status (devotee.association_status.read), category (category.read), Sant, seva, language, family (family.read) and living away. Pages use a keyset on surname, first name and id, with the total sent on the first page only. New indexes: a name key btree, date of birth, a trigram index on contact values, lower family code and language. `saved_filter` keeps each user's own named filter sets (up to 50, names unique per user); filters are checked against the known keys before saving. With 50,000 seeded devotees across 20 branches, every test search took under 75 ms against the 500 ms target; `scripts/perf-search.sh` repeats the check.)
