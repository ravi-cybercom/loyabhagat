# Loya Bhagat website

A records website that needs no server and no database: it runs in the browser
and keeps every record as a JSON file in this repository's `data/` folder.

- **Hosted on GitHub Pages** by `.github/workflows/pages.yml`, at
  `https://ravi-cybercom.github.io/loyabhagat/`. The Pages site holds only the
  website's code, never the records.
- **Records stay private.** On opening, the site asks for a GitHub token and
  reads `data/` from the private repository with it. Anyone without access to
  the repository sees only the sign-in page.
- **Every save is a commit** to `data/` on `main`, made in the name of the
  person who saved, so the repository history is the activity log (the
  website's History page lists it).

## Pages

Dashboard (counts and charts, each opening the devotees behind it), Devotees
(search by name, code, phone, family or place, filters, CSV download, add and
edit, archive, photo, relatives), Families, Branches, Sants, Map
(OpenStreetMap) and History.

## Set up once

1. Merge to `main`.
2. In the repository, open **Settings › Pages** and set **Source** to
   **GitHub Actions**. A private repository needs a GitHub Pro, Team or
   Enterprise plan for Pages. Without one, open `web/index.html` from a
   download of the repository instead: it works the same from your computer.
3. Run the **Website (GitHub Pages)** workflow once from the Actions tab, or
   push any change under `web/`.
4. Each person who should see the records needs access to the repository
   (Settings › Collaborators) and their own fine-grained token: Repository
   access *Only select repositories* › `loyabhagat`, Permissions › Contents
   *Read-only* to view or *Read and write* to edit.

## Data files

| File | Contents |
|---|---|
| `data/settings.json` | Sansthan name, categories, seva types, languages, relationship types |
| `data/branches.json` | Branches |
| `data/sants.json` | Sants and their branches |
| `data/devotees.json` | Devotees with contacts, addresses (with history), seva, Sants and notes |
| `data/families.json` | Families and their members |
| `data/relationships.json` | Links between devotees, stored both ways ("A is father of B", "B is son of A") |
| `data/photos/` | Devotee photos, one JPEG per devotee |

The files can also be edited directly on GitHub; the website shows the change
on its next load. The sample records shipped in `data/` are fictional.

## Limits to know

- Everyone with access to the repository can see every record. The Flutter
  app's role rules (such as female photos shown only to the Restricted Admin)
  do not apply here.
- A save is refused if someone else saved the same file a moment earlier; the
  site says so and asks for a reload, so no change is lost silently.
- Suited to a few thousand devotees. GitHub reads files up to 100 MB.
- Saves to `data/` skip the app CI (`ci.yml` ignores `data/**`).

## Try it locally

Open `web/index.html` in a browser, or serve the folder
(`python3 -m http.server -d web`), and sign in with a token.
