# Environment setup (build-time config)

The app reads four `--dart-define` values in `lib/services/app_config.dart`. Only these reach the app; tokens and keystore values never do.

| Define | Meaning |
|---|---|
| `SUPABASE_URL` | Project URL (local: `http://127.0.0.1:54321` after `supabase start`) |
| `SUPABASE_ANON_KEY` | Anon / publishable key (public by design; never the service-role key) |
| `SITE_URL` | Public site URL. The single source for auth redirect values (`emailRedirectTo`, `redirectTo`) |
| `ENV_NAME` | `local`, `integration` or `prod` |

## Run with a define file

1. Copy the template: `cp config/env.example.json config/env.local.json`
2. Replace the `TODO` values (local: copy the publishable key from `supabase start`).
3. Run:

```bash
flutter run --dart-define-from-file=config/env.local.json
```

`config/env.*.json` is git-ignored; only `config/env.example.json` is committed.

## What happens when a value is wrong

`AppConfig.validate()` returns the names of the missing or invalid defines (empty `TODO` values, a URL without `http(s)`, an unknown `ENV_NAME`). When the list is not empty, `main.dart` skips `Supabase.initialize` and the app shows `ConfigErrorPage` with those names instead of crashing.

## Scripts

`scripts/run_dev.sh` reads `.env` and passes all four defines (see `.env.example`; it fails on `TODO`). The CI build workflows pass `SUPABASE_*` from secrets and `SITE_URL` / `ENV_NAME` from repository variables (see `agent_docs/ci-cd.md`).

## Launcher icons and favicon

Regenerate the app icons, favicon and PWA icons from `assets/images/volleyref_logo.png` with `dart run flutter_launcher_icons` (config in `pubspec.yaml`, S77). Commit the generated files; do not edit them by hand.
