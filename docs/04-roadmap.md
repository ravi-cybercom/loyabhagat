# 04 · Development Roadmap

Status: **Draft for review** · Version 0.1 · 17 Dec 2026

Development starts only after this plan is approved. One module at a time; each module ends with its tests passing and a short demo before the next begins. Previously finished modules must keep passing their tests.

## Module order and dependencies

```mermaid
flowchart TD
    M0[M0 Project setup] --> M1[M1 Database foundation and security core]
    M1 --> M2[M2 Auth, users, roles, scopes]
    M2 --> M3[M3 Geography and branches]
    M3 --> M4[M4 Devotee core and contacts]
    M4 --> M5[M5 Addresses and map picker]
    M4 --> M6[M6 Photos and restricted access]
    M4 --> M7[M7 Lifecycle: life status and association status]
    M4 --> M8[M8 Lookups: categories, Sant, seva]
    M5 --> M9[M9 Family and marriage]
    M4 --> M10[M10 Search and filters]
    M9 --> M11[M11 Registration and change requests]
    M10 --> M12[M12 Map module]
    M5 --> M12
    M10 --> M13[M13 Dashboard]
    M7 --> M13
    M4 --> M14[M14 Bulk import]
    M13 --> M15[M15 Audit viewer, hardening, release]
    M12 --> M15
    M11 --> M15
    M14 --> M15
    M15 --> M16[M16 Account deletion for Google Play]
```

## Modules

### M0 · Project setup
- **Scope**: repository structure, Flutter app shell (theme, router, localization scaffolding, Riverpod), Supabase projects (dev free, prod later), Supabase CLI and migrations folder, CI (format, analyze, tests, SQL tests), environment configuration without secrets in git.
- **Dependencies**: none. **Database**: none. **Screens**: AUTH-01 placeholder.
- **Acceptance**: CI green on an empty app; `supabase db reset` works locally; no keys committed.
- **Status**: done 17 Dec 2026.

### M1 · Database foundation and security core
- **Scope**: extensions; schemas `core`, `public`, `audit`; audit triggers; permission helper functions; base RLS pattern; pgTAP test harness.
- **Database**: sansthan, role, permission, role_permission, app_user, user_role, user_permission (per-user extra permissions), audit_log. `user_geo_scope` moves to M3, where geography and branches exist.
- **Status**: done 17 Dec 2026 (34 pgTAP tests).
- **Tests**: helper functions return correct results per role; audit rows written and not editable.
- **Acceptance**: a test user of each role exists; RLS denies by default.

### M2 · Authentication, users, roles, scopes
- **Scope**: sign-in method(s) from Q2, MFA for admins, user management, permission loading in the app, account disable.
- **Screens**: AUTH-02..06, ADM-07, ADM-08. **APIs**: invite/disable user (Edge Function), get_my_permissions.
- **Permissions**: user.manage. **Tests**: role switching, disabled user blocked, menus by permission.
- **Acceptance**: Admin can invite an Editor with two geographic scopes; Editor sees only allowed menus.
- **Status**: done 17 Dec 2026. Sign-in by Google or a 6-digit email code (Q2 answered); authenticator-app second step required for Admin and Restricted Admin and enforced in the database; users screen (add, roles, extra permissions, turn off, reset second step); roles screen (create, edit permissions); `admin-users` Edge Function. Geographic scopes move to M3 with the geography tables. 60 pgTAP tests, 5 function tests, 45 app tests. Setup steps: [05 · Sign-in setup](05-sign-in-setup.md).

### M3 · Geography and branches
- **Scope**: geography tree with ltree paths, seed data, branch CRUD, branch coverage with history.
- **Database**: geo_level, geo_unit, branch, branch_coverage, user_geo_scope. **Screens**: ADM-01, ADM-02. **APIs**: geo search/picker, coverage.
- **Tests**: path maintenance on rename/move; coverage includes descendants; no hard deletes.
- **Acceptance**: India states/districts seeded; Admin creates a branch covering two cities.
- **Status**: done 17 Dec 2026. One geography tree (country, state or union territory, district, city or village, area; levels can be skipped for places abroad), with paths that stay correct on rename and move; places are turned off, never deleted. Seeded: India, its 28 states and 8 union territories, and Gujarat's 34 districts, with Gujarati names to review. Branches with coverage history (ending coverage keeps the row). Staff areas: a user is limited to places and/or branches; Admin and Restricted Admin see every area; everyone else sees no area until given one. Screens: Places (ADM-02), Branches (ADM-01), Areas on a user's page, a place search used by all three. 107 pgTAP tests, 57 app tests. Which address decides an editor's area (Q8) was answered on 17 Dec 2026: the home address or a temporary address.

### M4 · Devotee core and contacts
- **Scope**: devotee record, contacts (E.164), languages, vehicles, branch assignment with history, archive, devotee code.
- **Database**: devotee, devotee_contact, contact_type, language, devotee_language, devotee_vehicle, devotee_branch_assignment, v_devotee_current.
- **Screens**: DEV-01 (basic), DEV-03, DEV-04 (without photo/addresses steps), DEV-06, DEV-07, DEV-14.
- **Permissions**: devotee.read/create/update/archive with geographic scope.
- **Tests**: Editor cannot read/write out-of-scope devotees via API; age computed; one primary mobile.
- **Acceptance**: create, edit, archive devotee; branch change keeps history.
- **Status**: done 17 Dec 2026. Devotee records with a code (LB-000001), names in English and Gujarati, father's name, date of birth (can be marked approximate), blood group, education, occupation, joining date and who they joined through; phone numbers stored in E.164 (Indian numbers without +91 are understood); one main mobile; WhatsApp flag; languages; vehicles; branch with history (a change needs a reason and closes the old row); archive and restore with a reason (needs devotee.archive). Database functions replace the planned v_devotee_current view, so every read checks permission and area. Until addresses exist, an editor's devotees are those in branches inside the editor's areas; M5 adds the home or temporary address rule (Q8). Screens: Devotees list with search and paging, profile, add and edit, change branch, archive. Erasing a devotee's personal data (BR-40) waits until addresses (M5) and photos (M6) exist. 152 pgTAP tests, 73 app tests.

### M5 · Addresses and map location picker *(additional requirements 1, 2, 7)*
- **Scope**: devotee_address with types, ownership, validity, living-away details; change-address function; map picker with MapLibre + OpenFreeMap; GPS; optional reverse-geocoding proxy; computed "outside home city" and "outside branch area".
- **Database**: devotee_address, v_devotee_address (coordinate masking), fn_change_address.
- **Screens**: ADDR-01..04, profile Addresses tab. **APIs**: change_address, verify_address, reverse_geocode (Edge Function, cached, 1 req/s).
- **Permissions**: location.view_coordinates, scope. An editor sees and edits a devotee whose current home address or current temporary address is inside the editor's areas, or whose branch is (Q8, answered 17 Dec 2026): replace `core.devotee_in_scope()`.
- **Tests**: history preserved on change; one current permanent/residential; editor reaches a devotee through a temporary address in their area and loses access when it ends; coordinates hidden without permission; Ahmedabad→Mumbai scenario computes "outside home city".
- **Acceptance**: admin pins an address on the map, changes it, and sees both in history.
- **Status**: done 17 Dec 2026. Four address types (current home, permanent or native, temporary, business), house ownership, PIN code, landmark, map point with its source (map pin or GPS), verification, and living-away details (reason, where they work or study, expected return). A move closes the old address with a reason and date and opens a new one; a correction fixes a typing mistake in place and resets verification; temporary and business addresses can be ended (the return date is recorded). Only one current home and one current permanent address. Database functions replace the planned v_devotee_address view and fn_change_address; latitude and longitude are returned only to users with location.view_coordinates, so an editor can place a pin but never reads one back, and a correction sends the point only when the pin was moved. `core.devotee_in_scope()` now also lets an editor reach a devotee through a current home or temporary address in their areas (Q8); a permanent address alone does not. "Outside home city" compares the home address with the permanent one at city level (district if there is no city); "outside branch area" checks the home address against the branch's coverage. Map picker: MapLibre with OpenFreeMap tiles, no key, attribution shown; "Use my location" asks for the phone's location only when tapped; the map opens near the address's place (geo_centre). Assumption for Q4 (still open): living-away details sit on the current home address, and the temporary type is for an extra place lived in part of the time. Deferred: reverse geocoding (turning a pin into a written address). OpenStreetMap's free Nominatim service needs a contact address and allows one request a second; that choice is the owner's. 194 pgTAP tests, 89 app tests.

### M6 · Photos and Restricted Admin enforcement
- **Scope**: capture/crop/compress, thumbnails, private bucket, storage policies, masked photo paths, signed URLs.
- **Screens**: DEV-05, photo areas across the app. **APIs**: upload, get_photo_url.
- **Tests**: Restricted Admin cannot select path, sign URL, download or list female photos (male works); gender change flips access.
- **Acceptance**: all four bypass tests pass in CI.
- **Status**: done 17 Dec 2026. Private bucket `devotee-photos` (JPEG only, 2 MB a file). The app takes or picks a photo, crops it square and compresses it on the phone (1024 px photo, 256 px thumbnail), uploads both files, then registers them; a new photo replaces the old one on the profile and the old one stays as history, and removing a photo needs a reason and keeps the row and files. Storage has a read policy and an upload policy only, so clients can never overwrite or delete a photo file. A photo is readable only if it is registered and the user may see photos of the devotee's current gender within their area; a devotee sees their own. The Restricted Admin gets no path, cannot download, sign or list a female devotee's photo, and cannot upload or remove one; correcting a gender changes access at once. The app downloads photo files instead of passing signed links around, so no link can be copied to someone else. Photos show on the profile and as list thumbnails. Family members' photos wait for Q11 (M11); erasing files for BR-40 comes with the erasure work. 235 pgTAP tests, 100 app tests.

### M7 · Lifecycle: life status and association status *(additional requirements 3, 4)*
- **Scope**: mark deceased (with account deactivation), restore by Admin, association status with history, admin notes, default exclusion of deceased.
- **Database**: devotee_life_status_history, devotee_admin_profile, devotee_association_status_history, admin_note; fn_mark_deceased, fn_set_association_status.
- **Screens**: DEV-09, DEV-10, DEV-11, profile Admin tab, deceased badge everywhere.
- **Permissions**: devotee.life_status.update, devotee.association_status.update, admin_note.read/write.
- **Tests**: devotee role cannot read admin profile/notes even for self; deceased user cannot sign in; nothing deleted; no automatic status changes.
- **Acceptance**: mark a devotee with a login as deceased: login blocked, profile and family intact.
- **Status**: done 17 Dec 2026. Marking a devotee deceased needs a date of death (can be marked approximate, cannot be in the future or before birth), with place and notes; it writes a history row, switches off any login linked to the devotee in the database and blocks it in Supabase Auth through the admin-users Edge Function, and changes nothing else (addresses, photos, branch and family stay as they were). A login linked to a deceased devotee cannot be turned back on. Putting a devotee back to alive needs a reason and the new permission devotee.life_status.restore, which only Admin holds; the login stays off until an admin turns it on. Deceased devotees are left out of the list unless the Deceased filter is on, and carry a badge on the list, the profile and the devotee picker. Association status (active, inactive, temporarily away, under review) changes only through one function, needs a reason and keeps previous status, new status, reason, admin notes, user and time; nothing changes it automatically, marking deceased included. Admin notes (general, status, family, verification) are shared with editors or kept to admins; removing one needs a reason and keeps it in the records. Nobody sees the association status or admin notes on their own record, whatever their role (BR-31), and nobody marks themselves deceased or changes their own status. Every new devotee starts as active, or under review while waiting for approval: this is the working assumption for Q7, still to be confirmed. Screens: Life status and Admin sections on the profile, mark deceased with a confirmation (DEV-09), change association status (DEV-10), add and remove admin notes (DEV-11). 301 pgTAP tests, 111 app tests.

### M8 · Lookups: categories, Sant, seva
- **Scope**: category CRUD + assignment history; Sant module with branches and photo; seva types; devotee-Sant and devotee-seva links.
- **Screens**: ADM-03..05, DEV-08, profile Sant & Seva tab.
- **Tests**: devotee cannot see categories; history kept.
- **Acceptance**: filter-ready data for Sant, seva, category.
- **Status**: done 17 Dec 2026. Categories (seeded Good, Better, Best, Fresher, in English and Gujarati) can be added, renamed, reordered and switched off by Admin and Restricted Admin; a switched-off category stays on the devotees who have it. Giving, changing or taking off a devotee's category needs a reason; the old row is closed, never changed or deleted, and `devotee_admin_profile.current_category_id` is kept in step for filtering. Categories are admin data: devotees never see them, nobody sees their own (BR-31), and counts per category go only to users with every area. Sants have a title, names, notes, a photo (private `sant-photos` bucket) and branches, each branch link keeping its dates; switching a Sant off keeps every link. Seva types are seeded with the nine examples from the spec and can be added or switched off. Editors add and end a devotee's Sants and seva in their own areas, with an optional seva level (can help, experienced); ending needs a reason and keeps the link as history. Open: Q17 (Sant fields, and whether Sants sign in) and Q18 (seva as skills or as service history); the build keeps dates and an optional level so either answer fits. Screens: Categories, Sadhus and Sants, Sant details, Seva types (menu), and Category and Sants and seva sections on the profile. 388 pgTAP tests, 122 app tests.

### M9 · Family and marriage
- **Scope**: families, memberships, relationship types, automatic inverse edges, derived relationships, marriage flow, family details screen.
- **Database**: family, family_membership, relationship_type, devotee_relationship; fn_add_relationship, fn_end_relationship, fn_record_marriage.
- **Screens**: FAM-01..06, ADM-06.
- **Tests**: inverse edges correct by gender; marriage keeps birth family; Ahmedabad→London scenario end to end; no deletes.
- **Acceptance**: Patel family of six created; daughter's marriage shows both families and both addresses.
- **Status**: done 17 Dec 2026. Families with a readable code, a head, a home branch and members, each membership keeping its type, dates and reason; a devotee can have one main family and keep past ones. Relationships are entered once and their reverse is added from the other person's gender; ending one (or marking it a mistake) needs a reason and keeps it as history. Grandparents, in-laws, uncles and aunts are worked out on reading. The family page shows each member from one person's view, with current and previous addresses; members outside the user's areas show name, relationship and branch only. Recording a marriage adds husband and wife, can move one spouse into the other's family or a new one (the birth family stays as history) and change their branch, then offers to update the home address. Relationship types can be added by Admin and Restricted Admin. Assumptions: a marriage across areas needs Admin or Restricted Admin; a devotee's own family view comes with M11. Screens: Families, Family page, Record a marriage, family part of the profile, Relationship types (menu). 496 pgTAP tests, 142 app tests.

### M10 · Search and filters
- **Scope**: search RPC with trigram matching, combined filters, keyset pagination, saved filters.
- **Screens**: DEV-01 (full), DEV-02.
- **Tests**: results respect scope; performance with 50,000 seeded devotees (target under 500 ms per page).
- **Acceptance**: search by phone, name, family, city returns correct paged results.
- **Status**: done 17 Dec 2026. The Devotees tab searches by name, code, phone, email or family through `devotee_find`, with close-spelling matches for a single word. The filter screen combines life status, archive, gender, age, blood group, branches, a place with the addresses to look at, living away, languages, Sants and seva, plus category and association status for those allowed to see them. Active filters show as chips that can be removed one by one, results load 50 at a time by keyset, and each user can save, apply and delete named searches. Every result respects the user's areas. With 50,000 seeded devotees the slowest test search took 72 ms (target 500 ms). Screens: Devotees (full) and Filters. 580 pgTAP tests, 156 app tests.

### M11 · Self-registration and change requests
- **Scope**: registration form, pending state, duplicate suggestions, approve/reject/correct, family link requests, devotee change requests, devotee self view and family view.
- **Screens**: REG-01..06, FAM-07, devotee Home/My Family.
- **Tests**: pending user sees nothing else; family access only after verification; changes only through approval.
- **Acceptance**: register → approve → linked to family → sees permitted family members.
- **Status**: done 18 Dec 2026. Someone who signs in with no access sees a registration form (name, gender, mobile, area, house ownership, optional branch and a note about family already registered) and must agree to the consent text. The registration stays a request until it is approved, so a pending applicant has no devotee record, appears in no list and sees nothing else (BR-3). Reviewers see possible duplicates in their areas by mobile, close name or date of birth, plus a count of strong matches outside their areas, and must confirm they checked before approving. Approving either links the sign-in to an existing record (one sign-in per record) or creates the record with its home address, and can add one relative; reviewers can also ask for a correction or reject with a message, and applicants can correct, withdraw or register again. A devotee's Home shows their own record and requests; changes to their details or home address and family link requests go to an office reviewer and are applied only on approval, keeping address history. My Family shows only checked relationships. Working assumptions, to confirm: Q10, a devotee sees each checked relative's name, relationship, gender, age, life status and branch, with no phone, address or photo; Q11, no family photos for devotees yet; Q22, editors review only when given the registration or change request review permission. Screens: Registration, registration status on Home, devotee Home, Ask for a change, My Family, Registrations and Change requests (menu). 662 pgTAP tests, 183 app tests.

### M12 · Map module *(additional requirement 6)*
- **Scope**: bbox map RPC, clustering, marker styles per address type, filters (address type, life status, association status, branch, geography, category, Sant, seva, name), summary card, navigation intent, attribution.
- **Screens**: MAP-01..03.
- **Tests**: no coordinates outside scope; deceased hidden by default; 5,000 markers render smoothly on a mid-range phone.
- **Acceptance**: filter to "Temporarily Away in Mumbai" shows the right markers.
- **Status**: done 18 Dec 2026. The Map tab shows current home and temporary addresses by default, one colour per address type, on MapLibre with OpenFreeMap tiles and the map credits on screen. The app asks only for the area on screen; up to 3,000 pins come one by one and close pins are grouped on the phone, and when an area holds more the database sends counted groups and the app asks the user to zoom in. Filters are the devotee search filters plus which address types to draw; on the map the address type and place filters apply to the pin itself, so "Temporarily away in Mumbai" shows the temporary addresses in Mumbai (tested). Deceased and archived devotees are hidden unless chosen. Tapping a pin opens a summary card: name, code, age, photo when permitted (never a female photo for the Restricted Admin), mobile and WhatsApp, the address with why and until when for a temporary stay, branch, category and association status only for those allowed, Navigate (opens the phone's own map app through a `geo:` link, or openstreetmap.org) and Open the record. Decision: the map needs both `map.view` and `location.view_coordinates`, because every pin is a coordinate (BR-42); Editors get them per user. Editors see only pins in their areas. Speed with 50,000 devotees: slowest map request 360 ms. Not yet tested on a real phone: drawing thousands of pins on a mid-range device, which needs a device build. 699 pgTAP tests, 202 app tests.

### M13 · Dashboard *(additional requirement 5)*
- **Scope**: statistics RPC respecting scope, including active, inactive, temporarily away, deceased, rented, owned, outside home city; charts; drill-down to lists.
- **Screens**: DASH-01..03.
- **Tests**: counts equal list counts for the same filters; Editor sees only own scope; deceased excluded from active totals.
- **Acceptance**: numbers verified against seeded data.
- **Status**: done 18 Dec 2026. Staff with `dashboard.view` see the dashboard on the Home tab: total, male, female, families, branches, cities, countries, deceased and pending registrations; active, inactive, temporarily away and under review (living devotees only, for those who may see association status); owned, rented, outside home city and with a temporary address. Charts: gender, age groups, branch, city of the current home (top 20), category (for those who may see categories), seva, Sant and devotees added per month over the last 12 months. The filters are the devotee list's filters plus two new ones, home ownership and outside home city, which the list now has too. Tapping a number or a bar opens the devotee list with the same filters narrowed to it, and a chart opens full screen with all its bars (DASH-03). Decision: the list and the dashboard share one matching function in the database, so the same filters always give the same count (tested over 13 filter sets). The map ignores the two new filters and hides them in its filter screen. Speed with 50,000 devotees: slowest dashboard request 728 ms, list searches still under 500 ms. 745 pgTAP tests, 218 app tests.

### M14 · Bulk import
- **Scope**: file upload, streaming parse in isolate, mapping templates, staging, validation, duplicate detection, preview, batch commit, summary, failed-row download.
- **Screens**: IMP-01..06.
- **Tests**: 20,000-row file imports without running out of memory; invalid rows reported, never dropped; duplicates detected within file and against database.
- **Acceptance**: sample spreadsheet from Q20 imports with a correct summary.
- **Status**: done 18 Dec 2026. Staff with `import.run` (and `devotee.create`) find Import from a spreadsheet in the Menu. They choose a CSV or Excel (.xlsx) file of up to 50,000 rows; the phone reads it in the background (dates in Excel cells come out as dates, long phone numbers stay whole) and keeps the original in a private storage folder of their own. The app guesses which column holds which field from the headings, in English or Gujarati, and a mapping can be saved and reused. First name, surname, gender and branch are needed; a default branch can stand in for a missing branch column. Rows go to the database 1,000 at a time and every row is checked there: names, gender, dates, blood group, phones, email, branch (by code or name, inside the importer's areas) and the home and native places, matched by name from country down to area. Every problem in a row is listed, not only the first. Possible duplicates are found within the file and against every devotee: same mobile, same name and date of birth, or same surname, father and gender with a first name that is close or sounds alike ("Bhaveshbhai" and "Bhavesh", "Mira" and "Meera"). The preview shows rows ready, rows with problems and possible duplicates; each duplicate is skipped unless the importer chooses to add it as a new record, and an existing record outside their areas shows no details. Saving runs 200 rows at a time, each row on its own, so one bad row fails alone and the rest are saved; addresses are saved without map points; every new record's history says which file and row it came from. The summary counts added, with problems, skipped and failed, and offers a CSV of every row not saved, with the original columns and the reason. Rows with problems are never saved and never dropped. An import picks up where it stopped if the app closes, and can be cancelled before saving. Decision: merging a row into an existing record is left for later, because the app has no merge tool yet (BR-5); a duplicate is either skipped or added as new. Speed with 50,000 devotees already in the database and a 20,000-row file: slowest check call 851 ms, slowest save call 758 ms, the whole file about 66 seconds. Not yet done: the sample spreadsheet from Q20 has not been provided, so the columns follow the plan. 814 pgTAP tests, 240 app tests.

### M15 · Audit viewer, hardening and release
- **Scope**: activity log screen, per-devotee history, security review, performance pass, backup/restore drill, Play Store release build, deployment documentation.
- **Screens**: ADM-09, DEV-12, ADM-10.
- **Acceptance**: restore tested from backup; release build signed; runbook written.
- **Status**: done 18 Dec 2026. **Activity log (ADM-09)**, for `audit.read` (Admin), in the Menu: newest first, 50 at a time with Show older, filtered by person, action, kind of record, record id and dates; tapping an entry shows every field with its old and new value, and offers "Show only this person's activity" and Open devotee. **History (DEV-12)** opens from a devotee's profile for the new permission `devotee.history.read` (Admin and Restricted Admin; Editors per user): every change to the record and the rows that belong to it, including family links on either side. Both use the same rules in the database: an entry is shown only if the reader may see that kind of record (admin notes, association status, categories, family links, requests, users and roles each need their own permission), the devotee is in their areas, and, for a photo, the reader may see photos of that gender, so the Restricted Admin never sees a female photo's entry; storage paths are always taken out, and map positions are taken out without `location.view_coordinates`. **App settings (ADM-10)**, for `settings.manage`: registration on or off (the database refuses a registration while it is off), where the map opens (the Map tab now starts there), and consent texts in English and Gujarati, published as numbered versions that can never be edited or deleted; the registration form shows the text in force and the database refuses a registration that agreed to an older version. **Security review**: a new test, `016_security_review`, checks the whole database on every push: Row Level Security on every table, no direct table grants to app roles, no views, every definer function pins `search_path`, signed-out users can call nothing, every function app users can call is a checked definer function, all storage buckets private, and every data table has the change-log trigger (with a short list of configuration tables left out on purpose). **Speed**: with 50,000 devotees and 1.35 million log rows, the slowest log or history request took 41 ms (`scripts/perf-audit.sh`). **Backup and restore drill**: `scripts/backup-restore-drill.sh` backs up a seeded database with `pg_dump`, restores it into an empty one and checks every table's rows by count and checksum, security settings, triggers and the app's functions: 46 tables and 700,498 rows identical, PASS. **Release**: the release build reads the upload key from `android/key.properties` or environment variables, never from git, and refuses to build for the Play Store without one; CI now builds a release APK signed with a throwaway key and checks the signature. **Runbook**: [06 · Deployment runbook](06-deployment-runbook.md) (production project, release steps, backups, restore, rollback, release checks). Not yet done, and the sansthan's to do: the production Supabase project on Pro, the Play developer account and listing, the real upload key, and a restore from a real production backup before go-live. 874 pgTAP tests, 260 app tests.

### M16 · Account deletion for Google Play
- **Scope**: Google Play's account deletion requirement: a request inside the app, a public web page, and the Admin erase step (DEV-14, BR-40).
- **Screens**: SET-02 (Delete my account), ADM-11 (Deletion requests), DEV-14 (erase from the profile).
- **Acceptance**: a user can ask for and withdraw deletion; an Admin can erase, remove only the sign-in, or reject; erasing removes personal data, photo files and the sign-in while family relationships stay.
- **Status**: done 18 Dec 2026. Every signed-in user finds **Delete my account** in the Menu, with an optional reason, a confirmation, and Withdraw while it waits. Admins with `devotee.erase` find **Deletion requests** in the Menu, with a count, Waiting and Decided lists, and three decisions: Erase (type ERASE to confirm), Sign-in only (keeps the record, reason needed) and Reject (reason needed); their own request shows no buttons. **Erase personal details** in a devotee's profile menu covers requests that come by email or post, with the reference as the reason. What is erased and what stays is in BR-40 (02 · Database design); family relationships stay. The `admin-users` server function deletes the photo files and the sign-in account after the database step, and the Decided list offers Finish removal if that part failed. The public page is `site/delete-account.html`, to be filled in and hosted with the privacy policy. 937 pgTAP tests, 272 app tests.

## Phase 6 · Test plan (across modules)

Functional tests per module, plus dedicated suites for: role-based access, geographic restrictions, family relationships, marriage/migration, restricted photo access, import and duplicate detection, map filtering, performance with seeded data, and database security (pgTAP, run in CI on every change).

## Phase 7 · Deployment checklist

Steps in [06 · Deployment runbook](06-deployment-runbook.md). Production Supabase project (Pro, Mumbai region if approved), migrations applied by CI, environment variables per environment, Edge Function secrets, storage buckets and policies, MFA enforced for admins, backups verified, Android release signing, Play Store listing and data-safety form, deployment and rollback documentation.
