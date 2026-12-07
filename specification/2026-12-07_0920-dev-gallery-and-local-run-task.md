# S79 Dev component gallery and `mise run run-local`

**Status:** Approved | **Release:** v0.1.1 Foundation follow-ups | **ID:** S79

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

- [ ] `mise run db-start` then `mise run run-local` (extra args such as `-d chrome` pass through) starts the app against the local stack with `ENV_NAME=local`; no secret is written to a committed file, the temp env file is removed.
- [ ] `/dev/gallery` renders every listed section on web and narrow/wide widths without overflow; it is a 404 when `enableDevGallery` is false (tested).
- [ ] The gallery is only enabled for `AppEnv.local` (tested via the wiring function).
- [ ] `flutter analyze`, `flutter test`, audits green.

## Open questions

None.

## Done when

- [ ] Acceptance criteria above all checked
- [ ] `flutter analyze` clean and `flutter test` green
- [ ] Micro maps / `CLAUDE.md` updated; audit script green
- [ ] Roadmap row and dependency graph updated

## Backtrack

(none yet)
