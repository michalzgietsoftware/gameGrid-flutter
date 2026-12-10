# S80 Adopt the referee app design (palette, backdrop, component format)

**Status:** Done | **Release:** v0.1.1 Foundation follow-ups | **ID:** S80

**Depends on:** `2026-12-06_0900-app-shell-theme-layout.md`, `2026-12-06_0930-feedback-components.md`, `2026-12-07_0920-dev-gallery-and-local-run-task.md`

## TLDR

NEW (owner request 2026-12-07): GameGrid and the referee app must look like twins. The referee app's v0.6.0 "UI polishing" already defines the look: cool-grey / deep-navy palette, a painted page backdrop (gradient + tilted panel + swooshes), one component format (cards, buttons, chips, dialogs, sheets, list tiles, inputs, navigation bar) set at theme level, bundled Roboto. Port the PALETTE, THEME DEFAULTS and BACKDROP into `lib/design/` (our `App*` naming, no dependency on the referee code). Replace the placeholder seed-based theme.

**Source of truth (read-only):** referee app git worktree `~/.herdr/worktrees/refereeApp/v0.6.0`, branch `v0.6.0`, **committed state at `c88b4dfc`** (phase 1a `f976f235`, phase 1b `c88b4dfc`). Use `git -C <worktree> show c88b4dfc:<path>`; ignore uncommitted changes in that worktree (work in progress). Files: `lib/design/tokens/ref_palette.dart`, `ref_colors.dart`, `ref_color_math.dart`, `ref_component_tokens.dart`, `ref_spacing.dart` (radii and touch targets only), `lib/design/theme/ref_theme_data.dart`, `ref_theme_components.dart`, `ref_component_colors.dart`, `lib/design/components/ref_backdrop.dart`, `ref_backdrop_painter.dart`, `lib/design/utils/app_fonts.dart` (Roboto only), `assets/fonts/Roboto-*.ttf`.

## Goal

Same colours, same page background, same component look in light and dark, owned by GameGrid's own tokens so the two apps can evolve independently.

## Non-goals

- No referee-specific parts: court palette, score displays, match timer, statistics colours, `RefTypography` scoreboard styles, RobotoMono.
- No layout/breakpoint changes (S01/S06 stay), no new screens, no logic changes.
- No runtime dependency on, or copy-sync with, the referee repo; the port is a one-time copy with provenance noted in file headers.

## Files to create / change

| Path | Action | Purpose |
|---|---|---|
| `lib/design/palette.dart` | create | `AppPaletteLight` / `AppPaletteDark`: the only place for hex values (background, surface, surfaceVariant, border, borderStrong, divider, text*, accentPrimary, accentFill, state*, backdrop*, nav*). Values copied from `ref_palette.dart` at `c88b4dfc`, minus referee-only entries (`endingFill`) |
| `lib/design/tokens.dart` | change | keep `AppSpacing`, `AppRadius`, `AppLayout`; replace placeholder `AppColors` by semantic accessors (context-aware, like `RefColors`) built on the palette; keep status colours `planned/started/finished` and `success/onSuccess`, re-checked against the new surfaces; add component tokens (card padding, control radius/min height, chip, list tile, dialog/sheet radius, backdrop opacities) from `ref_component_tokens.dart`. Split into several files if > ~400 LOC (`lib/design/component_tokens.dart`) |
| `lib/design/app_theme.dart` | change | build light/dark `ThemeData` as in `ref_theme_data.dart` (explicit `ColorScheme`, scaffold colour, text theme) |
| `lib/design/theme_components.dart` | create | component themes from `ref_theme_components.dart` (card, elevated/outlined/text button, chip, dialog, bottom sheet, list tile, input, snackbar, navigation bar/rail, app bar) |
| `lib/design/backdrop.dart`, `lib/design/backdrop_painter.dart` | create | `AppBackdrop({child, flat})` and its painter, ported from the referee files (same tree shape in flat and painted mode) |
| `lib/components/app_scaffold.dart` | change | wraps the body in `AppBackdrop` (painted by default, `flat` option); scaffold background transparent when painted |
| `pubspec.yaml`, `assets/fonts/Roboto-*.ttf` | change/create | bundled Roboto (Thin 100, Light 300, Regular 400, Medium 500, Bold 700 as the referee app registers them; add only weights the theme uses); licence note (Apache 2.0) in `assets/fonts/README.md` |
| `lib/components/*` | change as needed | replace hardcoded `Theme`/colour reads that no longer match (for example success snackbar colours via the new tokens); no new components |
| `lib/pages/dev_gallery/theme_section.dart` | change | swatches and typography show the new palette, backdrop flat/painted toggle |
| `pubspec.yaml` (`flutter_launcher_icons.web`), `web/manifest.json`, `web/index.html` | change | `theme_color`/`background_color` from the new palette (`accentFill`, light `background`); rerun `dart run flutter_launcher_icons` only if icons change |
| `lib/design/CLAUDE.md`, `lib/components/CLAUDE.md`, `agent_docs/` (design note) | change | file maps and a short "design system" section with the provenance (referee `v0.6.0` `c88b4dfc`) |
| `test/design/*` | create/change | see Tests |

## l10n keys

None.

## Acceptance criteria

- [x] Palette hex values equal the referee app's at `c88b4dfc` for every shared token (a test lists them, so a later intentional change is explicit).
- [x] Light and dark `ThemeData` set the same scaffold, card, button, chip, dialog, sheet, list tile, input and navigation defaults as the referee app (spot-checked by tests on the built `ThemeData`).
- [x] Pages built with `AppScaffold` show the painted backdrop in both themes; `flat: true` shows the plain page colour; toggling `flat` does not remount the body (test with a stateful child).
- [x] Text/background contrast: primary and secondary text on background and surface >= 4.5:1, control borders >= 3:1, white on `accentFill` and on `success` >= 4.5:1, in both themes (test computes ratios; no value is silently lowered).
- [x] Status colours (`planned/started/finished`) remain distinguishable and keep >= 3:1 against surface in both themes (adjust the hex and record it in Backtrack if not).
- [x] No hex literals outside `lib/design/palette.dart` (grep test or audit), no `ColorScheme.fromSeed` left.
- [x] Roboto is bundled; no network font loading; `flutter build web --release` succeeds and the dev gallery renders the new look (checked in Chrome: light and dark). Caveat: the orchestrator checked dark in Chrome (painted and flat toggle); light mode could not be toggled in the browser and is covered by tests only (see Backtrack 13).
- [x] `flutter analyze`, `flutter test`, audits green; no file > ~400 LOC.

## Tests to write

- `test/design/palette_test.dart`: shared token values vs a literal table; contrast ratios.
- `test/design/app_theme_test.dart`: built themes (colour scheme, component themes) for both brightnesses.
- `test/design/backdrop_test.dart`: painted vs flat, no remount.
- Existing widget tests keep passing; update expectations that referenced the old seed colours.

## Open questions

- The referee `v0.6.0` branch is work in progress (phase 1b committed, later phases uncommitted). This spec pins `c88b4dfc`. If the referee app changes the palette later, re-sync is a new spec. Owner TODO added to `hitl-todo.md`.
- Owner confirms "twins" means palette, backdrop and component format (assumed), not the referee navigation structure.

## Done when

- [x] Acceptance criteria above all checked
- [x] `flutter analyze` clean and `flutter test` green
- [x] Micro maps / `CLAUDE.md` updated; audit script green
- [x] Roadmap row and dependency graph updated

## Backtrack

Slice A (palette, theme, fonts, tests) as built:

1. **`started` hex changed** from `#FB8C00` to `#B85C00`. `#FB8C00` gave 2.4:1 on white, below the 3:1 rule. The new value gives 4.6:1 on white and 3.7:1 on the dark surface. `planned` (`#1E88E5`) and `finished` (`#43A047`) already met 3:1 in both themes and are unchanged.
2. **Status and fixed colours are not per-theme.** `planned/started/finished`, `success`, white and black live in `AppPaletteFixed` (a third class in `palette.dart`) because existing callers use them without a BuildContext. The spec named only `AppPaletteLight/Dark`.
3. **`accentSecondary` added to the palettes.** The referee defines it inline in `RefColors` (grey `#757575` light, `#BDBDBD` dark). It is needed for `ColorScheme.secondary`.
4. **Not ported:** `endingFill`, `RefColors` glass, shadow, overlay, court and team-colour helpers, `ref_color_math.dart` (no team colours yet), `RefTypography`/RobotoMono, `BottomNavigationBarThemeData` (the app uses the Material 3 NavigationBar only), `dynamicInputSelection`, `printThemeColors`.
5. **Fonts.** Bundled Light, Regular, Medium and Bold, as step 4 of the slice lists. Thin is not bundled. The theme itself uses only w300, w400 and w500. Licence and provenance are in `assets/fonts/README.md`; the referee `LICENSE.txt` was not copied because it also covers RobotoMono.
6. **Text colours.** The referee leaves `bodySmall`, `labelMedium` and `labelSmall` at the base colour. They use the secondary text colour here.
7. **Extra files.** `lib/design/typography.dart` (Roboto text theme) and `lib/design/component_tokens.dart` (split from `tokens.dart` to stay under the LOC limit). `AppRadius` gained `xl` (24) and `full`. `AppSpacing` and `AppLayout` are unchanged.
8. **`AppColors` shape.** Context-aware accessors for every shared token. Static constants `planned`, `started`, `finished`, `success`, `onSuccess` and `textOnFill` (white) remain, so existing callers compile unchanged. `AppColors.seed` is removed.
9. **Contrast test scope.** `textTertiary` is also checked at 4.5:1 on background and surface, and accent text on surface at 4.5:1. Both are stricter than the spec's list.
10. **Callers.** No caller needed a change in slice A: `snackbar_service.dart`, `theme_section.dart` and the tests still compile against the kept names. `theme_section.dart` and the dev gallery swatches are slice B.
11. **Not verified in slice A.** `AppScaffold` backdrop, `AppBackdrop`, the `flat` toggle, the web manifest and theme colours, `flutter build web`, and the Chrome check of the gallery in light and dark. These are slice B.
12. **`.gitignore`.** `android/.kotlin/` added.

Slice B (backdrop, AppScaffold, gallery, web theme colours, tests) as built:

1. **`AppBackdrop` and painter names.** Files as specified (`backdrop.dart`, `backdrop_painter.dart`); the painter class is `AppBackdropPainter`. Colours come from the existing `AppColors` backdrop accessors and opacities from `AppComponentTokens`, so the new files add no hex literals.
2. **`AppScaffold` gained `flat` (default false).** The scaffold background is transparent when painted and the theme page colour when flat. The body is wrapped in `AppBackdrop` inside the existing `SafeArea`/`Center`/gutter tree; the API and responsive behaviour are unchanged.
3. **`ConfigErrorPage` needed no change.** It already renders through `AppScaffold`, so it gets the backdrop. It is shown from the `MaterialApp` builder, where the app theme is already applied. There is no other `Scaffold` outside `AppScaffold`.
4. **`DevGalleryPage` is now a `StatefulWidget`.** It owns the gallery-local `ValueNotifier<bool>` for the Flat/Painted toggle and disposes it. `ThemeSection` takes that notifier as a required `backdropFlat` parameter and renders the toggle. The spec named no state holder.
5. **Gallery swatches.** The swatch list shows the `AppColors` palette (background, surfaces, borders, text, accents, nav, state, backdrop gradient, status and success). Labels pick black or white from `AppPaletteFixed` by fill brightness. The old scheme-only swatches are gone; `primary` is still used for the spacing samples.
6. **Launcher icons not regenerated.** `flutter_launcher_icons` 0.14.4 writes only the web `background_color` and `theme_color` into `manifest.json`; the PNG icons do not depend on them. The manifest was edited by hand to the same values, so `dart run flutter_launcher_icons` was not run and `ios/Runner.xcodeproj/project.pbxproj` is untouched.
7. **`web/index.html` had no `theme-color` meta.** Added `<meta name="theme-color" content="#0B5FC9">` (`accentFill`) after the description meta.
8. **Gallery test viewport.** The palette swatches add height, so the gallery tests use an 800 x 4200 dp viewport instead of 800 x 3000 (the confirm buttons sat below the fold).
9. **Backdrop tests match by type.** Material's own ink effects also paint with `CustomPaint` and `ColoredBox`, so the tests find the backdrop painter by `AppBackdropPainter` type and the flat layer by its palette colour.
10. **Chrome check.** `flutter build web --release` was run and succeeded. The orchestrator checked the gallery in Chrome: dark (painted and flat toggle) OK. Light could not be toggled in the browser, so light is covered by the tests only.

Verifier fixes (after slice B review):

11. **Dark `onPrimary` is white.** `AppComponentColors` gained `onPrimary` (white in both themes, as the referee app sets it) and `AppTheme` passes it to the `ColorScheme`. The app theme test asserts it for both brightnesses.
12. **Finished status on the backdrop.** `finished` (`#43A047`) is 2.87:1 on the light page background and 3.30:1 on the light surface. The 3:1 rule holds on surface only. Re-check if status chips are ever drawn directly on the backdrop.
13. **Light mode in Chrome.** Not toggled in the browser; the light look is covered by `test/design/app_theme_test.dart`, `palette_test.dart` and `backdrop_test.dart` only.
