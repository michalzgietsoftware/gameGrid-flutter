# Environment setup (build-time config)

The app reads four required `--dart-define` values and one optional value in `lib/services/app_config.dart`. Only these reach the app; tokens and keystore values never do.

| Define | Meaning |
|---|---|
| `SUPABASE_URL` | Project URL (local: `http://127.0.0.1:54321` after `supabase start`) |
| `SUPABASE_ANON_KEY` | Anon / publishable key (public by design; never the service-role key) |
| `SITE_URL` | Public site URL. The single source for auth redirect values (`emailRedirectTo`, `redirectTo`) |
| `ENV_NAME` | `local`, `integration` or `prod`. `integration` is the test environment (branch `test`, its own site and database, decision 0021; the value turns on the feature flags like `prod`). `local` is the local stack, `prod` the production site (decision 0016) |
| `APP_VERSION` | Optional (not validated). The output of `scripts/version.sh` (`git describe --tags --always --dirty`); shown in the footer of every page (S81). Absent: `unknown` |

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

`scripts/run_dev.sh` reads `.env` and passes the four defines plus `APP_VERSION=$(scripts/version.sh)` (see `.env.example`; it fails on `TODO`). `.env` holds only these local, non-secret values; server-side secrets (Supabase CLI token, database password, Netlify, Android signing) exist only in GitHub Secrets. Its `ENV_FILE` variable selects another env file.

### App version (`APP_VERSION`, S81)

`scripts/version.sh` prints `git describe --tags --always --dirty`. Tags: annotated `vX.Y.Z-dev.N` on spec commits, `vX.Y.Z` on the release commit (root `CLAUDE.md`, Workflow Rules). Examples: `v0.1.2` exactly on the tag, `v0.1.1-3-gabc1234` three commits ahead, `...-dirty` with local changes, a bare sha when no tag is reachable, `unknown` without git. Never type the version by hand. The footer (`lib/components/version_footer.dart`) shows `<version> · <env>`. Without the tags (a shallow clone) `git describe` falls back to a bare sha, so CI checkouts that build use `fetch-depth: 0`.

### Local backend: `mise run db-start`, then `mise run run-local`

`scripts/run_local.sh` (task `run-local`) reads `supabase status -o env` and writes a temp env file (`mktemp`, `chmod 600`, removed on exit) with `SUPABASE_URL`, `SUPABASE_ANON_KEY`, `SITE_URL=http://127.0.0.1:3000` and `ENV_NAME=local`, then runs `run_dev.sh` with it. No key is typed or committed. It fails with a clear message when Supabase is not running. Extra arguments go to `flutter run`, for example `mise run run-local -- -d chrome`. With no device flag and no connected Android device (adb missing, failing or no `device` state), the default target is `-d web-server` (no Linux desktop target: the project does not support it). Flutter serves the web app and the script prints one line on stderr with the URL, `http://127.0.0.1:3000/` (port from `LOCAL_WEB_PORT`, or `--web-port` after `--`). **No browser is opened:** open that URL in your own browser. A debug build may load slowly on the first start, so give it a moment before you judge a blank page. To have Flutter launch a browser itself and attach the debug connection, pass `-d chrome` explicitly (`mise run run-local -- -d chrome`). On web targets the script adds `--web-hostname=127.0.0.1 --web-port=3000` (port overridable with `LOCAL_WEB_PORT`) so the origin matches `SITE_URL` and the origin allow-listed in `supabase/config.toml`. Before a web target starts, it checks that the port is free (`ss -ltn`, or a bash `/dev/tcp` probe when `ss` is unavailable). If the port is in use, it prints the port and exits 1 without starting Flutter; choose another one with `LOCAL_WEB_PORT=3001 mise run run-local`. Note that `SITE_URL` follows `LOCAL_WEB_PORT`, but `supabase/config.toml` allow-lists only `http://127.0.0.1:3000` for auth redirects, so sign-in needs port 3000. `/dev/gallery` (component gallery) exists only in this environment (S79).

**Browser detection.** Only for an explicit `-d chrome` (the `web-server` default never probes for a browser), an unset `CHROME_EXECUTABLE` is filled in by `run_local.sh`. It probes `PATH` in this order: `google-chrome`, `google-chrome-stable`, `chromium`, `chromium-browser`, `brave-browser`, `microsoft-edge`. Google Chrome is left to Flutter, which finds it alone. Any other match is exported as `CHROME_EXECUTABLE` and reported on one stderr line. A `CHROME_EXECUTABLE` already set (non-empty) is kept unchanged, and so is any value in `.env` (mise loads it). With no browser found, the script prints a warning and continues, and Flutter reports the missing device.

The CI build workflows pass `SUPABASE_*` from secrets and `SITE_URL` / `ENV_NAME` from repository variables (see `agent_docs/ci-cd.md`).

### Demo data for UI review (S82, DEV ONLY)

`mise run db-demo` runs `scripts/demo_data.sh`, which applies `supabase/demo_data.sql` inside the local DB container (`docker exec -i supabase_db_gamegrid psql ... ON_ERROR_STOP=1`; the container name comes from `project_id` in `supabase/config.toml`). It needs the local stack up (`mise run db-start`) and fails with a clear message when Docker, the supabase CLI or the stack is missing. `mise run db-reset-demo` runs `supabase db reset` first, then the same script. The SQL is idempotent (demo leagues are deleted by fixed id, then re-inserted) and ends with a verification block that rolls back the whole run if the lifecycle triggers give another status.

Local test accounts (password `devpassword123` for all, local only; the test project uses the `TEST_DEMO_PASSWORD` secret via `test-demo-data.yml`, S135; never production): `demo-owner@example.com` (12 leagues in every status, long names, public leagues, two archived leagues that the app must not list), `demo-empty@example.com` (no leagues, empty state) and `dev-owner@example.com` (the three seed leagues). The script prints them and never prints keys or tokens.

Caveat: public demo leagues break the pgTAP row counts. Run `mise run db-reset` before `mise run db-test` (a `db-reset-demo` or `db-demo` run leaves the demo rows in place). The file is not in `config.toml [db.seed]`, so `db reset` never loads it on its own.

### Android emulator / phone (`adb reverse`)

`SUPABASE_URL` is `http://127.0.0.1:54321`, which inside an Android emulator or on a phone points at the device, not at the host. `run_local.sh` fixes this itself: for every device that `adb devices` lists as `device` it runs `adb -s <serial> reverse tcp:<API port> tcp:<API port>` (port taken from `API_URL`, default 54321). Needs: Android platform-tools (`adb` on `PATH`, or under `$ANDROID_HOME`, `$ANDROID_SDK_ROOT` or `$HOME/Android/Sdk`), a USB-debugging phone or a running emulator, and the local stack running. The reverse lasts until the device or the adb server restarts; run `mise run run-local` again to re-create it. Without adb, a `-d` naming an emulator or android device prints a warning; a failed `adb reverse` is a warning too and never stops the run. Manual fallback: `adb reverse tcp:54321 tcp:54321`.

## Launcher icons and favicon

Regenerate the app icons, favicon and PWA icons from `assets/images/volleyref_logo.png` with `dart run flutter_launcher_icons` (config in `pubspec.yaml`, S77). Commit the generated files; do not edit them by hand.
