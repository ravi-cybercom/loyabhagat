# 09 · Website

The website is the same app as on the phone, built for browsers. It has the
same screens, uses the same Supabase records, sign-in, two-step verification
and roles, and a change made in one shows in the other. On a phone browser it
looks like the app. From a window width of 960 it has its own layout: a side
menu that folds, a bar on top with search (Ctrl+K), the theme and the account,
charts on the home page, devotees as a table, and records and forms in columns.
The pieces for this are in `app/lib/shared/layout.dart`; a new screen gets them
by using `PageScaffold`.

The sun or moon button on top switches between the light and the dark theme;
the account menu also has "Auto", which follows the device. In the phone layout
the choice is under Menu. It is kept on that device only.

Its address on GitHub Pages is `https://ravi-cybercom.github.io/loyabhagat/`.

## Turning it on

1. **GitHub Pages:** repository Settings → Pages → Source: **GitHub Actions**.
   GitHub offers Pages for a private repository only on a paid plan (Pro or
   higher); on the free plan the repository has to be public.
2. **Sign-in address:** Supabase → Authentication → URL Configuration →
   Redirect URLs: add `https://ravi-cybercom.github.io/loyabhagat/`. Without
   it, "Forgot password?" links do not come back to the website.
3. **Server function and tables:** run **Actions → Deploy Supabase**. The
   server function must be the version that answers browsers
   (`admin-users/cors.ts`); with an older one, adding or switching off users,
   marking a devotee deceased and erasing fail on the website.
4. **Publish:** run **Actions → Website (GitHub Pages)**. Later changes to
   `app/` on `main` are published by themselves.

## Who can see what

Anyone with the address can open the sign-in page. Records are not part of the
site: the database gives them only to a signed-in user, limited to that user's
role and areas, exactly as for the phone app. The publishable key in the site
is meant to be public. Search engines are asked not to list the site.

A session stays signed in on that browser until you sign out from the account
menu at the top right (Menu on a phone), so do that on a shared computer.

## Differences from the phone

| On the website | Why |
|---|---|
| The "Forgot password?" link must be opened in the same browser that asked for it | It is tied to that browser for safety |
| First-time two-step setup shows a QR code | The authenticator app is on the phone, not the computer |
| "Navigate" on the map opens openstreetmap.org | Browsers cannot open the phone's map app |
| "Take photo" may open a file chooser on a computer | It depends on the browser |
| The browser's Back button leaves a form without asking about unsaved changes | Use the form's own back arrow to be asked |

## Building it yourself

`scripts/build-web.sh` writes the site to `app/build/web`. It also copies in
the map library, in the version the map plugin asks for, so the page runs no
code from other servers. Map pictures still come from OpenFreeMap and EOX.

Do not build the site with `ESRI_API_KEY` (the sharper satellite photos of the
phone app, docs/06): anyone could read the key from the site. The site uses
the photos that need no key. For sharp photos here, make a second key that
Esri accepts only from the site's address.
