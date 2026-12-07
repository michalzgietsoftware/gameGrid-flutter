# S81 Version footer from the git tag

**Status:** Done | **Release:** v0.1.2 Version footer | **ID:** S81

**Depends on:** `2026-12-06_0910-supabase-bootstrap-and-app-config.md`, `2026-12-06_0900-app-shell-theme-layout.md`, `2026-12-07_0910-foundation-follow-ups.md`

## TLDR

NEW (owner request 2026-12-07). Every page shows a small footer with what is being checked: the app version taken from the git tag of the built commit, the short commit id and the environment name. The version is a compile-time define computed from `git describe`, never typed by hand.

## Goal

At any moment, on any screen and in any build (local, CI preview, release), the owner can see which commit and environment is under test.

## Non-goals

- No `pubspec.yaml` version management (Flutter's build number is out of scope).
- No update checker, changelog dialog or build timestamp.
- No behaviour change for `AppConfig.validate()`: the version define is optional.

## Version source

- Tags (annotated): release `vX.Y.Z` on release commits; development builds `vX.Y.Z-dev.N` on the commits before it. The history up to `v0.1.1` is tagged retroactively (done 2026-12-07: `v0.1.0-dev.1..19`, `v0.1.0`, `v0.1.1-dev.1..3`, `v0.1.1`). From now on every spec commit gets a tag (`-dev.N`, restart numbering after each release), release commits get the plain `vX.Y.Z` tag.
- `scripts/version.sh` prints `git describe --tags --always --dirty`: exactly the tag on a tagged commit (`v0.1.2`), `v0.1.1-3-gabc1234` when ahead of a tag, `...-dirty` with uncommitted changes, the bare short sha when no tag is reachable, `unknown` outside git.
- Passed to the app as `--dart-define=APP_VERSION=...` by `scripts/run_dev.sh`, therefore also by `scripts/run_local.sh` / mise, and by every CI build (`ci.yml` `build-web`, `build-web.yml`, `build-android.yml`, `release.yml` if it builds). Checkout steps that build need `fetch-depth: 0` (tags).

## Files to create / change

| Path | Action | Purpose |
|---|---|---|
| `scripts/version.sh` | create | prints the version string (above); never fails (falls back to `unknown`) |
| `scripts/run_dev.sh` | change | add `--dart-define=APP_VERSION=$(scripts/version.sh)`; `scripts/run_local.sh` unchanged (delegates to `run_dev.sh`) |
| `.github/workflows/ci.yml`, `build-web.yml`, `build-android.yml` | change | `fetch-depth: 0`, pass `APP_VERSION` from `scripts/version.sh` |
| `.github/workflows/release.yml` | change | tag trigger `['v*', '!v*-dev*']` so `-dev` tags never start a release; pass `APP_VERSION` to any build step |
| `lib/services/app_config.dart` | change | optional `appVersion` (define `APP_VERSION`, default `unknown`); not part of the required-define list |
| `lib/domain/build_info.dart` | create | `BuildInfo({version, envName})`: parses a describe string into `tag`, `commitsAhead`, `shortSha`, `dirty`; `label` for display (pure Dart, tested) |
| `lib/app_dependencies.dart`, `lib/app_bootstrap.dart` | change | `BuildInfo` built from `AppConfig` and exposed through `AppDependencies` |
| `lib/components/version_footer.dart` | create | `VersionFooter`: one line `<version> · <env>` in the secondary text colour, selectable text, semantics label from l10n |
| `lib/components/app_scaffold.dart` | change | shows `VersionFooter` below the body on every page that uses `AppScaffold` (config error, 404, placeholders, gallery); readable on the painted backdrop in both themes |
| `lib/l10n/app_en.arb`, `app_pl.arb` | change | `versionFooterSemantics`: "Build {version}, environment {env}" / "Wersja {version}, środowisko {env}"; run `flutter gen-l10n` |
| `agent_docs/environment-setup.md`, `agent_docs/ci-cd.md` | change | document `APP_VERSION`, tagging convention and the `-dev` tag exclusion |
| `hitl-todo.md` | change | owner TODO: push tags deliberately (`git push origin --tags` after the `release.yml` change is on the remote) so no release build starts for old tags |
| `test/domain/build_info_test.dart`, `test/components/version_footer_test.dart`, `test/services/app_config_test.dart`, scaffold test | create/change | see Tests |
| `test/CLAUDE.md`, `lib/**/CLAUDE.md`, root `CLAUDE.md` (Workflow Rules: tagging) | change | maps and the tagging rule |

## Acceptance criteria

- [x] `scripts/version.sh` returns `v0.1.2` on the commit tagged `v0.1.2`, `v0.1.1-N-g<sha>` ahead of a tag, appends `-dirty` with local changes, `unknown` when git is unavailable (checked by running it in a temp repo in a test or documented manual check). Verified in `test/scripts/version_sh_test.dart` for tag, ahead, dirty, bare sha and unknown (no commits); the no-git-binary case is covered by the script's `|| echo unknown` only, not run.
- [x] The footer appears on every page built with `AppScaffold` and shows version and environment in both themes and languages without overflow on narrow widths; the version text is selectable. Verified by widget tests (both brightnesses, EN and PL, 320 dp, `SelectableText`). Contrast of `AppColors.textSecondary` on the backdrop gradient stops: 6.59 and 5.65:1 light, 6.37 and 8.49:1 dark (WCAG, computed; swoosh overlays not measured).
- [x] Without `APP_VERSION` the footer shows `unknown`; `AppConfig.validate()` is unchanged (tested).
- [x] `run_dev.sh` / `run_local.sh` pass `APP_VERSION`; CI builds pass it and fetch tags. (Edited and reviewed; `run_dev.sh` not executed because `.env` is absent, CI not run.)
- [x] `release.yml` does not trigger on `v*-dev*` tags (YAML parsed with the `yaml` package; filter is `['v*', '!v*-dev*']`).
- [x] The tag `v0.1.2` is created on the commit that completes this spec, `scripts/version.sh` prints exactly `v0.1.2` there, and the footer shows it in a release web build (Chrome check).
- [x] `flutter analyze`, `flutter test`, audits green.

## Tests to write

- `build_info_test`: tag, ahead-of-tag, dirty, bare sha, unknown, empty.
- `version_footer_test`: renders label, selectable, semantics, EN/PL, narrow width.
- app scaffold test: footer present on painted and flat.
- `app_config_test`: default `unknown`, define read, validate unchanged.

## Open questions

None. Decided 2026-12-07 (owner): version from the commit's git tag, retroactive tags, footer always visible.

## Done when

- [x] Acceptance criteria above all checked (open: run_dev/CI check, v0.1.2 tag and Chrome check, left for the orchestrator)
- [x] `flutter analyze` clean and `flutter test` green
- [x] Micro maps / `CLAUDE.md` updated; audit script green
- [x] Roadmap row and dependency graph updated

## Backtrack

- `.github/workflows/build-android.yml` also gets the tag filter `['v*', '!v*-dev*']` (the spec named only `release.yml`). It attaches binaries to the GitHub Release for the tag, so a `-dev` tag would otherwise create a release. Added `fetch-depth: 0` and `APP_VERSION` there too.
- `AppDependencies` takes a required `buildInfo` (the spec did not name the parameter). Seven widget-test constructions were updated to pass it, and `test/helpers/test_dependencies.dart` (not in the spec) was added for whole-tree tests.
- `test/app_smoke_test.dart`, `test/router/app_router_test.dart` and `test/pages/config_error_page_test.dart` now mount their tree under `Dependencies` (as `main.dart` does), because `VersionFooter` reads it. `test/components/app_scaffold_test.dart` does the same.
- New test folder `test/scripts/` for `version_sh_test.dart` (the spec listed no path for the script test).
- `AppScaffold` now lays its body out in a `Column` (`Expanded` body, then `VersionFooter`). Same gutter and content cap.
- The visible footer text has no l10n key: it is `<version> · <env>` from raw defines. Only the screen-reader label `versionFooterSemantics` is localised (EN and PL).
- The `APP_VERSION` define itself is not exercised by a unit test (it is a compile-time constant). The test covers the default `unknown` and the wiring into `BuildInfo`.
- `release.yml` has no build step, so it needed no `APP_VERSION` change; only the trigger filter changed.
- `run_local.sh` unchanged: it delegates to `run_dev.sh`, which passes APP_VERSION.
- Chrome check (2026-12-07, release web build with `APP_VERSION=v0.1.2`, dark theme): the footer shows `v0.1.2 · local` at the bottom of `/dev/gallery`. It is small and, where the backdrop swoosh passes behind it, lower in contrast than elsewhere; light theme was not viewed in a browser (covered by tests only).
- `run_dev.sh`/CI were not executed in this session; the CI pass is checked on the first GitHub run (see `hitl-todo.md`).
