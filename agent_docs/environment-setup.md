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

`scripts/run_dev.sh` reads `.env` and passes all four defines (see `.env.example`; it fails on `TODO`). Its `ENV_FILE` variable selects another env file.

### Local backend: `mise run db-start`, then `mise run run-local`

`scripts/run_local.sh` (task `run-local`) reads `supabase status -o env` and writes a temp env file (`mktemp`, `chmod 600`, removed on exit) with `SUPABASE_URL`, `SUPABASE_ANON_KEY`, `SITE_URL=http://127.0.0.1:3000` and `ENV_NAME=local`, then runs `run_dev.sh` with it. No key is typed or committed. It fails with a clear message when Supabase is not running. Extra arguments go to `flutter run`, for example `mise run run-local -- -d chrome`; on web targets it adds `--web-hostname=127.0.0.1 --web-port=3000` (port overridable with `LOCAL_WEB_PORT`) so the origin matches `SITE_URL` and the origin allow-listed in `supabase/config.toml`. `/dev/gallery` (component gallery) exists only in this environment (S79).

The CI build workflows pass `SUPABASE_*` from secrets and `SITE_URL` / `ENV_NAME` from repository variables (see `agent_docs/ci-cd.md`).

## Launcher icons and favicon

Regenerate the app icons, favicon and PWA icons from `assets/images/volleyref_logo.png` with `dart run flutter_launcher_icons` (config in `pubspec.yaml`, S77). Commit the generated files; do not edit them by hand.
