# 03 · Screen Inventory, Navigation and User Flows

Status: **Draft for review** · Version 0.1 · 17 Dec 2026

## 1. Navigation

Bottom navigation, shown according to permissions:

| Tab | Admin / Restricted Admin | Editor | Devotee |
|---|---|---|---|
| 1. Home | Dashboard | Dashboard (own scope) | My profile summary, pending requests |
| 2. Devotees | All devotees | Devotees in scope | — (hidden) |
| 3. My family | (removed: relatives are on each profile) | (removed) | My family |
| 4. Family tree | Any devotee's family | Devotees in scope | Own family |
| 5. Map | Map | Map (if granted) | — (hidden) |
| 6. Menu | Admin menu | Limited menu | Settings, help, logout |

Devotees therefore see four tabs: Home, My Family, Family tree, Menu.

## 2. Screen inventory

ID prefixes: AUTH, DASH, DEV, ADDR, FAM, MAP, REG, IMP, ADM, SET. "New" marks screens added by the additional requirements.

### Authentication and onboarding
| ID | Screen | Roles | Notes |
|---|---|---|---|
| AUTH-01 | Splash / session check | All | |
| AUTH-02 | Sign in | All | Method depends on Q2 |
| AUTH-03 | OTP / verification | All | |
| AUTH-04 | MFA setup and challenge | Admin, Restricted Admin | TOTP |
| AUTH-05 | Consent | Devotee (first login), Admin entering on someone's behalf | Records consent version |
| AUTH-06 | Account disabled | All | Shown for deactivated or deceased accounts' logins |

### Dashboard
| ID | Screen | Roles | Notes |
|---|---|---|---|
| DASH-01 | Dashboard | Admin, RA, Editor | Stat cards: total, male, female, branches, cities, countries, pending registrations; **new**: active, inactive, temporarily away, deceased, rented, owned, outside home city |
| DASH-02 | Dashboard filters sheet | Admin, RA, Editor | Branch, geography levels, gender, category, Sant, seva, age group, life status, association status, house ownership, address type |
| DASH-03 | Report detail | Admin, RA, Editor | One chart full screen with its numbers; tap a bar to open the filtered devotee list |

Charts kept to: gender, age groups, branch-wise, city-wise, category, seva, Sant association, registration trend.

### Devotees
| ID | Screen | Roles | Notes |
|---|---|---|---|
| DEV-01 | Devotee list + search | Admin, RA, Editor | Paged; search by name, surname, father's name, mobile, WhatsApp, ID, family, branch, city, area; deceased hidden by default |
| DEV-02 | Advanced filters | Admin, RA, Editor | Combinable filters, saved filter sets |
| DEV-03 | Devotee profile | Admin, RA, Editor; Devotee (self, limited) | Tabs: Overview, Contacts, Addresses, Family, Sant & Seva, Admin (permitted roles only), History. Clear **Deceased** badge |
| DEV-04 | Add / edit devotee (stepper) | Admin, RA, Editor | Steps: Personal → Contacts → Addresses → Organization (branch, category, Sant, seva, joined date, joined through) → Photo → Review. Draft saved per step. *As built*: one page; with family.manage, a new devotee's father, mother, brothers, sisters and other relatives can be entered on it (new people or existing devotees) and are linked to them |
| DEV-05 | Photo capture / crop | Admin, RA, Editor, Devotee (self) | Compression and thumbnail on device |
| DEV-06 | Contacts editor | Admin, RA, Editor | Multiple numbers, WhatsApp flag, primary, verification |
| DEV-07 | Branch change | Admin, RA, Editor (in scope) | Closes old assignment, reason required |
| DEV-08 | Category change | Admin, RA | History kept |
| DEV-09 **New** | Mark as deceased | Admin, RA (configurable) | Date of death (approximate allowed), location, notes; confirmation dialog explains login deactivation |
| DEV-10 **New** | Association status change | Users with permission | Previous → new status, reason required, admin notes |
| DEV-11 **New** | Admin notes | Users with permission | Add/view notes, visibility |
| DEV-12 | Change history | Admin, RA | Timeline from audit log for this devotee |
| DEV-13 | Merge duplicates | Admin, RA | Side-by-side compare, choose surviving values |
| DEV-14 | Archive / erase | Admin (erase), Admin+RA (archive) | Strong confirmation. *Built M16*: Erase personal details in the profile's menu; needs a reason and the typed word ERASE |

### Addresses (new module)
| ID | Screen | Roles | Notes |
|---|---|---|---|
| ADDR-01 **New** | Address list (per devotee) | Profile viewers with access | Current addresses on top by type; "Show history" reveals ended ones with dates and reasons |
| ADDR-02 **New** | Add / change address | Admin, RA, Editor | Type, house ownership (Owned/Rented…), geo unit picker (country→…→area), landmark, full address, PIN, "living away" section (reason, employment location, expected/actual return) for current residential, change reason |
| ADDR-03 **New** | Map location picker | Admin, RA, Editor | Map centres on selected area; drag pin or use GPS; optional address suggestion; saves coordinates |
| ADDR-04 **New** | Address verification | Admin, RA, Editor | Mark verified / needs correction |

### Relatives

Named families were removed from the app: FAM-01 to FAM-03 no longer exist, and FAM-05 changes no family.

| ID | Screen | Roles | Notes |
|---|---|---|---|
| FAM-01 | Family list + search | Removed | |
| FAM-02 | Family details | Removed | Relatives show on the devotee's profile |
| FAM-03 | Create / edit family | Removed | |
| FAM-04 | Add relationship | Admin, RA, Editor | Pick devotee, relationship type; inverse created automatically |
| FAM-05 | Record marriage | Admin, RA, Editor | Guided flow: spouse, date, optional address and branch change |
| FAM-06 | Relationship history | Admin, RA | Ended relationships and memberships |
| FAM-07 | Family link request | Devotee | "This person is my father" → pending verification |
| FAM-08 | Family tree | Admin, RA, Editor; Devotee (own family) | Everyone connected to the chosen devotee, drawn by generation, with each person's relation, what is missing from their record and empty places for a missing father or mother. Staff open, edit or add people from it. A devotee's own tree reaches four steps and shows no phone, address or birth date |

### Map
| ID | Screen | Roles | Notes |
|---|---|---|---|
| MAP-01 | Devotee map | Admin, RA, Editor (if granted) | Clustered markers, distinct styles per address type |
| MAP-02 | Map filters | Same | Address type, life status, association status, branch, geography, category, Sant, seva, name search |
| MAP-03 | Marker summary card | Same | Name, photo (if permitted), contacts (if permitted), address, branch, category; Navigate button |

### Registration and approvals
| ID | Screen | Roles | Notes |
|---|---|---|---|
| REG-01 | Self-registration form | Public (signed in, not approved) | Basic personal and contact data, current address (area level), consent |
| REG-02 | Registration status | Applicant | Pending / needs correction / rejected with reason |
| REG-03 | Pending registrations list | Admin, RA, Editor (if permitted) | |
| REG-04 | Review registration | Same | Duplicate suggestions, assign branch and geography, link to family, approve / reject / request correction |
| REG-05 | My change requests | Devotee | Submit and track profile changes |
| REG-06 | Change request review | Admin, RA, Editor | Shows old vs new values |

### Bulk import
| ID | Screen | Roles | Notes |
|---|---|---|---|
| IMP-01 | Import history | Admin, RA | Past jobs with summaries |
| IMP-02 | Choose file | Admin, RA | CSV / XLSX |
| IMP-03 | Column mapping | Admin, RA | Saved templates |
| IMP-04 | Validation progress | Admin, RA | Resumable |
| IMP-05 | Preview and resolve | Admin, RA | Valid / invalid / duplicate tabs; resolve duplicates |
| IMP-06 | Import summary | Admin, RA | Counts and "Download failed rows" |

### Administration (Menu)
| ID | Screen | Roles | Notes |
|---|---|---|---|
| ADM-01 | Branches + coverage | Admin, RA | Coverage picker on the geography tree |
| ADM-02 | Geography manager | Admin, RA | Tree view, add/rename/deactivate/merge units |
| ADM-03 | Sadhu / Sant list and form | Admin, RA | Photo, branches |
| ADM-04 | Seva types | Admin, RA | |
| ADM-05 | Categories | Admin, RA | Add, reorder, deactivate |
| ADM-06 | Relationship types | Admin | |
| ADM-07 | Users | Admin | Invite, roles, geographic scopes, disable |
| ADM-08 | Roles and permissions | Admin | Permission matrix editor |
| ADM-09 | Activity log | Admin | Filters by user, action, record, date |
| ADM-10 | App settings | Admin | Consent text versions, defaults |
| ADM-11 | Deletion requests | Admin | *Built M16*: Waiting and Decided lists; Erase, Sign-in only, Reject; Finish removal when cleanup is left |

### Settings (all roles)
| ID | Screen | Notes |
|---|---|---|
| SET-01 | Settings | Language (English / Gujarati), theme |
| SET-02 | Privacy | View consent, request correction or deletion. *Built M16*: Delete my account in the Menu, for every signed-in user, with withdraw |
| SET-03 | About / help | Map attribution and licences |

**Total: about 65 screens**, many of which are small forms or sheets.

## 3. Key user flows

1. **Admin adds a devotee**: DEV-04 stepper → ADDR-02/03 for each address → DEV-05 photo → review → saved as active, audit logged.
2. **Self-registration**: AUTH-02/03 → AUTH-05 consent → REG-01 → REG-02 (pending) → admin REG-04 (duplicate check, branch, family link) → approved → devotee sees Home and My Family.
3. **Devotee moves house**: DEV-03 Addresses tab → "Change current address" (ADDR-02) → old address closed with end date and reason, new one opened → map pin (ADDR-03).
4. **Devotee goes to Mumbai for work**: change current residential address to Mumbai, fill "living away" (reason employment, expected return) → permanent Ahmedabad stays → dashboard counts them as "outside home city"; association status unchanged unless an admin changes it.
5. **Marriage and migration**: FAM-05 record marriage → spouse edges, new family membership, birth family kept → optional address change to London and branch change.
6. **Devotee passes away**: DEV-09 → life status deceased, history row, login deactivated → profile shows badge → excluded from active lists and stats → family screens still show them with the badge.
7. **Association status review**: DEV-10 → Under Review / Inactive / Temporarily Away with reason → history row → devotee never sees it.
8. **Bulk import**: IMP-02 → IMP-03 → IMP-04 → IMP-05 → IMP-06 → download failed rows, fix, re-import.

## 4. Design system

Set 18 Dec 2026, following the design guide Vivek shared (charles-skills, design). The code is `app/lib/app/theme.dart` and `app/lib/shared/register_number.dart`.

- **Direction:** every screen reads like a page of the sansthan's register: names first, the register number beside them, and saffron only where something needs the sevak's hand. Character: steady, warm, exact.
- **Signature:** the register number tag (`RegisterNumber`, `RegisterLine`), a small outlined label with the LB- code in tabular figures, used in lists, the profile header and the deletion queue.
- **Moment:** the dashboard opens on one large total of devotees with a thin male and female split bar under it.
- **Font:** Mukta Vaani (Ek Type, SIL Open Font License, bundled in `app/assets/fonts/` and listed on the licences page). One family for English and Gujarati, with tabular figures for every count, code and phone number.
- **Type:** five sizes only: 12, 14, 16, 20 and 28, set by role in the text theme. Section headings are 16 medium in the text colour, not the accent.
- **Colour:** one warm neutral ramp (page, card, raised, text, secondary text, muted, two hairlines) and one saffron accent, in light and dark. Text meets 4.5:1 contrast on its surface. Map pin colours share one lightness so no address type looks more important.
- **Shape:** radius 8 for tags, 12 for controls, 18 for cards, 24 for dialogs and sheets. Cards have no shadow, only a hairline.
- **Touch:** buttons and rows are at least 48 high; inputs are 16px text.
- **Shared parts:** `app/lib/shared/ui.dart` holds what every screen is built from. Records and settings are `SectionCard`s of rows; forms use `PickerField` and `DateField` beside the text fields, with `FormActionBar` keeping the main button and any error in reach at the bottom; statuses are `StatusPill`s; people have a `PersonAvatar`; empty lists use `EmptyState`.
- **Unsaved work:** a form with changes asks before it is left, by back or by another tab (`UnsavedGuard`).
- **Large text:** at 1.2 times and above, side-by-side facts and buttons stack. `polish_test.dart` checks nine screens at 320 px wide, in Gujarati, at twice the text size.
- **States:** a loading spinner appears only after 300 ms, so quick loads don't flicker.
- **Lists of facts:** joined with commas, not middle dots.

Not yet checked on a real phone. Wireframe ideas from the plan (DASH-01, DEV-01, DEV-03 and others) are covered by the built screens.
