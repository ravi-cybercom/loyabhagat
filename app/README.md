# Loya Bhagat · Flutter app

Android-first Flutter app. Architecture: `docs/01-planning-report.md` section 3.1.

```
lib/
  app/        app shell, router, theme, navigation (permission-filtered)
  core/       config, auth/permissions, shared code
  features/   one folder per module (presentation / application / domain / data)
  l10n/       English and Gujarati strings (ARB); generated code is not committed
```

## Run

1. Start the local backend from the repository root: `supabase start`.
2. Copy `env/dev.example.json` to `env/dev.json` and paste the publishable key that `supabase start` prints. `10.0.2.2` is how the Android emulator reaches your computer.
3. `flutter run --dart-define-from-file=env/dev.json`

To use the hosted Supabase project instead of a local one, copy `env/prod.example.json` to `env/prod.json` (it already holds the hosted URL and publishable key, which are public) and run `flutter run --dart-define-from-file=env/prod.json`. The hosted database gets its tables from the **Deploy Supabase** GitHub workflow (see `docs/06-deployment-runbook.md`).

Android builds need JDK 21 (the MapLibre map plugin compiles with it); Android Studio's bundled JDK is fine. The map uses OpenFreeMap's free tiles with no key; another style can be set with `--dart-define=MAP_STYLE_URL=...`.

To try the website on your computer: `flutter run -d chrome --web-port 8080 --dart-define-from-file=env/prod.json`. `scripts/build-web.sh` makes the build that GitHub Pages publishes ([docs/09-website.md](../docs/09-website.md)).

Without a config file the app opens a "not configured" screen instead of crashing.

Only public values go in `env/*.json` (Supabase URL and publishable key). Never put a service-role key or other secret in the app.

## Checks

```
dart format --output=none --set-exit-if-changed lib test
flutter analyze
flutter test
```
