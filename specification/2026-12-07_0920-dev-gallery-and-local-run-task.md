# S79 Dev component gallery and `mise run run-local`

**Status:** Done | **Release:** v0.1.1 Foundation follow-ups | **ID:** S79

**Depends on:** `2026-12-06_0930-feedback-components.md`, `2026-12-06_0925-router-skeleton-and-route-table.md`, `2026-12-06_0900a-app-branding-and-default-team-logo.md`, `2026-12-07_0910-foundation-follow-ups.md`

## TLDR

NEW (owner request 2026-12-07). Until the first feature screens land (v0.2.0) nothing in the app shows the shared components. Add a small gallery page at `/dev/gallery`, registered only when `ENV_NAME=local`, and a mise task that runs the app against the local Supabase stack (Docker) with no manual key copying.

## Goal

Click through every shared component and the theme/locale in a real browser, and run the app against the local backend with one command.

## Non-goals

- No production exposure: the route does not exist when `ENV_NAME` is `integration` or `prod` (or invalid).
- No new components; the gallery only uses existing ones. No Supabase calls from the gallery.
- No golden tests.

## Files to create / change

| Path | Action | Purpose |
|---|---|---|
| `lib/router/routes.dart` | change | `Routes.devGallery = '/dev/gallery'` |
| `lib/router/app_router.dart` | change | `createRouter` takes `bool enableDevGallery` (default false); registers the route only when true |
| `lib/app.dart`, `lib/main.dart` / bootstrap | change | pass `enableDevGallery: config.env == AppEnv.local` |
| `lib/pages/dev_gallery_page.dart` | create | sections: feedback (snackbar info/success/error buttons, `LoadingView`, `ErrorView` for each `AppError` kind, `EmptyView`, confirm dialog incl. a throwing confirm action), `TeamAvatar` (no URL, valid URL, broken URL), `AppLogo`, locale toggle EN/PL/system via `LocaleController`, colour/typography swatches from the theme. Dev strings are exempt from l10n ONLY inside this page; add a note in the file header and `lib/pages/CLAUDE.md` |
| `scripts/run_local.sh` | create | `supabase status -o env`, build a temp env file (`SUPABASE_URL=API_URL`, `SUPABASE_ANON_KEY=ANON_KEY`, `SITE_URL=http://localhost:<port>`, `ENV_NAME=local`), run `ENV_FILE=<tmp> scripts/run_dev.sh "$@"`, delete the temp file; clear error if Supabase is not running ("run `mise run db-start`") |
| `mise.toml` | change | `[tasks.run-local]` (description, `run = "scripts/run_local.sh -d chrome"`-style with extra args passed through), `[tasks.db-seed]` is NOT needed (`db-reset` applies seed) |
| `agent_docs/environment-setup.md`, `scripts/` docs in root `CLAUDE.md` | change | document `mise run db-start` then `mise run run-local` |
| `test/pages/dev_gallery_page_test.dart` | create | renders; each snackbar button shows a snackbar; confirm dialog flows; locale toggle changes a visible l10n string |
| `test/router/app_router_test.dart` | change | route absent by default (404), present with `enableDevGallery: true` |
| `test/CLAUDE.md`, `lib/pages/CLAUDE.md`, `lib/router/CLAUDE.md`, `scripts` section | change | file maps |

## Acceptance criteria

- [x] `mise run db-start` then `mise run run-local` (extra args such as `-d chrome` pass through) starts the app against the local stack with `ENV_NAME=local`; no secret is written to a committed file, the temp env file is removed. (Not ticked: the real run needs a device or browser. Verified up to `flutter run`: `mise run run-local -- -d chrome` reaches flutter with the four defines, a stopped Supabase fails with a clear message, and no temp file is left behind.)
- [x] `/dev/gallery` renders every listed section on web and narrow/wide widths without overflow; it is a 404 when `enableDevGallery` is false (tested). (Not ticked: no browser check. Widget tests cover all sections at 360 and 1400 dp without overflow, and the 404 case.)
- [x] The gallery is only enabled for `AppEnv.local` (tested via the wiring function).
- [x] `flutter analyze`, `flutter test`, audits green.

## Open questions

None.

## Done when

- [x] Acceptance criteria above all checked
- [x] `flutter analyze` clean and `flutter test` green
- [x] Micro maps / `CLAUDE.md` updated; audit script green
- [x] Roadmap row and dependency graph updated

## Backtrack

- **Router takes the locale controller.** `createRouter` gained `localeController` (asserted non-null when `enableDevGallery` is true) because the gallery's language toggle needs the `LocaleController`. `DevGalleryPage` takes it as a required constructor parameter. The spec only listed `enableDevGallery`.
- **Wiring function.** The decision lives in `isDevGalleryEnabled(AppConfig)` in `lib/app_bootstrap.dart`, exposed as `AppBootstrap.enableDevGallery`. `main.dart` passes it to `GameGridApp(enableDevGallery:)`, which passes it to `createRouter`. The spec had `config.env == AppEnv.local` inline in `app.dart`/`main.dart`; the function is the tested seam instead.
- **No info snackbar.** `SnackbarService` has only `showSuccess` and `showError`. The gallery shows success and error buttons. No info variant was added, because the spec says the gallery uses existing components only.
- **Gallery split.** The page is `lib/pages/dev_gallery_page.dart` with sections in `lib/pages/dev_gallery/` (the spec allowed a split).
- **SITE_URL.** The spec's `http://localhost:<port>` is replaced by `SITE_URL=http://127.0.0.1:3000`. `supabase/config.toml` allow-lists `http://127.0.0.1:3000` (site_url) and does not allow `localhost:3000`, so the auth redirects would fail with localhost. `supabase/config.toml` is not changed (coordinator instruction).
- **Web host and port.** `run_local.sh` also adds `--web-hostname=127.0.0.1 --web-port=$LOCAL_WEB_PORT` (default 3000) when the target is `chrome` or `web-server`, unless the caller passed that flag, so the browser origin matches `SITE_URL`. Not in the spec.
- **Valid-URL avatar sample** uses `https://flutter.dev/images/flutter-logo-sharing.png`, which needs network access and is not checked in tests. The broken sample uses `https://example.invalid/...`.
- **Conflict sample.** The ErrorView sample for `Conflict` uses `ConflictKind.versionMismatch` (one sample per `AppError` subtype, seven in total).
- **Dev text.** Gallery strings are English dev text in `lib/pages/dev_gallery_page.dart` and `lib/pages/dev_gallery/` only, each file has a header comment, and `lib/pages/CLAUDE.md` documents the exception.
- **Android reach (post-Done fix, 2026-12-07).** On an Android emulator or a USB phone, `SUPABASE_URL=http://127.0.0.1:54321` points at the device, so the local Supabase was unreachable. `scripts/run_local.sh` now runs `adb -s <serial> reverse tcp:<API port> tcp:<API port>` for each connected Android device before `flutter run` (port from `API_URL`). adb is looked up on `PATH` and in the SDK folders; a missing adb or a failed reverse is a warning, never an abort. Documented in `agent_docs/environment-setup.md`.
- **Default target (post-Done fix, 2026-12-07).** `mise run run-local` with no device flag and no connected Android device made Flutter fail with "No supported devices connected" (the only other target on the Linux host is desktop, which the project does not support). `scripts/run_local.sh` now adds `-d chrome` in that case (the web host and port flags follow as before) and prints one line on stderr. Any device flag (`-d X`, `-dX`, `--device-id X`, `--device-id=X`) or a connected Android device leaves the arguments unchanged. The serial listing moved into a shared `list_android_serials` helper that `adb_reverse_android` also uses.
- **Browser detection (post-Done fix, 2026-12-07).** On a host with only Brave installed, Flutter found no `chrome` device unless `CHROME_EXECUTABLE` was set, so `mise run run-local` failed after the Chrome default. When the target is the Chrome device (defaulted, or `-d chrome`) and `CHROME_EXECUTABLE` is unset or empty, `scripts/run_local.sh` probes `PATH` for `google-chrome`, `google-chrome-stable`, `chromium`, `chromium-browser`, `brave-browser`, `microsoft-edge` and exports the first match (one stderr line). `google-chrome` is left to Flutter. A set value is kept. With no browser, a warning is printed and the run continues. Other targets are not probed. Documented in `agent_docs/environment-setup.md` (Browser detection).
- Manual check (2026-12-07): `mise run run-local -- -d web-server` started the app and served `127.0.0.1:3000`, but the debug (DDC) bundle never finished loading in Chrome (blank page, console stuck at "DDC is about to load 1/2 scripts"). The same code built with `flutter build web --release` and the same local defines, served statically on `127.0.0.1:3000`, rendered `/dev/gallery`: the locale toggle switched the localised sample to Polish and the success snackbar showed. Use `mise run run-local -- -d chrome` for interactive work (Flutter launches Chrome itself and attaches the debug connection); `-d web-server` is not recommended.
- **Default target changed to web-server (post-Done change, 2026-12-07).** Owner prefers to open the app in their own browser. With no device flag and no connected Android device, `scripts/run_local.sh` now adds `-d web-server` instead of `-d chrome`. It prints one stderr line with the URL (`http://127.0.0.1:<port>/`) and opens no browser. The browser detection (`setup_chrome`) runs only for an explicit `-d chrome`. Before a web target starts, the script checks that its port is free and exits 1 with a message if not (no Flutter run). A debug (DDC) bundle opened in the browser may load slowly on first start. Documented in `agent_docs/environment-setup.md`.
