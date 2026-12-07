# S01 App shell, theme and responsive layout scaffold

**Status:** Done | **Release:** v0.1.0 Foundation | **ID:** S01

**Depends on:** none

## TLDR

Replace the placeholder theme in `GameGridApp` with a real light/dark `ThemeData` built from design tokens and add a responsive page scaffold (`AppScaffold`) every later screen uses. No data, no routes beyond the existing `/`.

## Goal

Give all later screens one consistent chrome: max content width on web, 16 dp gutters on phones, app bar slot, and a token file for colours, spacing and radii. Scaffold baseline already in the repo: `lib/main.dart`, `lib/app.dart` (`GameGridApp`), `lib/services/app_config.dart`, `lib/pages/home_page.dart`, `lib/l10n/app_{en,pl}.arb`, `l10n.yaml`, `test/app_smoke_test.dart`.

## Non-goals

- No navigation entries, no user menu (S17), no localisation of new strings beyond what the shell needs (S02 owns the l10n set-up).
- No final brand design; tokens are placeholders the owner can restyle later in one file.

## Legacy behaviour reference

See [`docs/legacy/behaviour-inventory.md`](../docs/legacy/behaviour-inventory.md) (search the ids below).

- Cross-cutting UI behaviour (section 3), dark mode note: old app had dark classes but no toggle.

## Files to create / change

| Path | Action | Purpose |
|---|---|---|
| `lib/design/tokens.dart` | create | `AppColors`, `AppSpacing`, `AppRadius` constants (seed colour, semantic status colours planned/started/finished) |
| `lib/design/app_theme.dart` | create | `AppTheme.light()` / `AppTheme.dark()` using `ColorScheme.fromSeed`, Material 3 |
| `lib/components/app_scaffold.dart` | create | `AppScaffold({title, actions, body, floatingActionButton})` with `ConstrainedBox(maxWidth: 1100)` centred on wide screens, `SafeArea`, 16 dp horizontal padding |
| `lib/components/breakpoints.dart` | create | `isWide(BuildContext)` (>= 840 dp) helper |
| `lib/app.dart` | change | use `AppTheme`, `themeMode: ThemeMode.system` |
| `lib/pages/home_page.dart` | change | render inside `AppScaffold` |

## Service API

None in this spec.

## Controller API

None in this spec.

## l10n keys

None new (reuse existing keys; no hardcoded strings).

## Design notes

Keep tokens in plain Dart constants; do not add a theming package. Dark mode is a free side-effect of `ThemeMode.system`; a manual toggle stays in the Backlog.

## Acceptance criteria

- [x] `AppTheme.light()` and `.dark()` exist and are used by `GameGridApp` (`themeMode: system`).
- [x] `AppScaffold` limits content width to 1100 dp and keeps a 16 dp gutter below 600 dp.
- [x] Status colours for PLANNED / STARTED / FINISHED defined once in `AppColors` (used by S19/S22).
- [x] No literal colour or spacing numbers outside `lib/design/` in files created by this spec.

## Tests to write

- `test/components/app_scaffold_test.dart`: widget test: narrow (360 dp) and wide (1400 dp) surfaces; asserts content width <= 1100 and gutter
- `test/design/app_theme_test.dart`: light and dark themes build without error and differ in brightness

## Open questions

None.

## Done when

- [x] Acceptance criteria above all checked
- [x] `flutter analyze` clean and `flutter test` green
- [x] New strings present in both ARB files, `flutter gen-l10n` run, no hardcoded user-facing strings
- [x] Relevant micro maps (`lib/**/AGENTS.md`) and `CLAUDE.md` updated if files/ownership changed
- [x] Roadmap row status updated in `specification/roadmap.md`
- [ ] One PR for this spec only

## Backtrack

Deviations from this spec made during implementation (date 2026-12-07):

- Gutter is a fixed 16 dp at every width; the spec only defines it below 600 dp, so wider screens rely on the 1100 dp max content width.
- Added `lib/design/CLAUDE.md` (micro map for the new folder) and a `design/` entry in the root `CLAUDE.md`; not in the file table.
