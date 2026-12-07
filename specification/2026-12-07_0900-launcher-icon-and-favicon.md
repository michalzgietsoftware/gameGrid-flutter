# S77 Launcher icon and web favicon from the VolleyRef logo

**Status:** Done | **Release:** v0.1.1 Foundation follow-ups | **ID:** S77

**Depends on:** `2026-12-06_0900a-app-branding-and-default-team-logo.md`

## TLDR

NEW. The owner decided (2026-12-07) that the VolleyRef logo is also the app's launcher icon (Android, iOS) and web favicon / PWA icons. Today these are the Flutter scaffold defaults. Generate them from `assets/images/volleyref_logo.png` with `flutter_launcher_icons` and commit the generated files.

## Goal

Installed app and browser tab show the brand mark, not the Flutter logo.

## Non-goals

- No new artwork. The source is the 192x192 logo; a higher-resolution original (1024x1024) is an owner TODO in `hitl-todo.md`, regenerate when it exists.
- No adaptive-icon foreground/background artwork on Android beyond the legacy icon set.
- No change to the in-app `AppLogo` / `TeamAvatar` components.

## Files to create / change

| Path | Action | Purpose |
|---|---|---|
| `pubspec.yaml` | change | `dev_dependencies: flutter_launcher_icons` (pinned to a current release) and a `flutter_launcher_icons:` block: `image_path: assets/images/volleyref_logo.png`, android, ios (`remove_alpha_ios: true`), web (generated icons + favicon, `background_color` / `theme_color` matching `AppColors`) |
| `android/app/src/main/res/mipmap-*/ic_launcher.png` | regenerate | launcher icon |
| `ios/Runner/Assets.xcassets/AppIcon.appiconset/*` | regenerate | launcher icon (no alpha channel) |
| `web/favicon.png`, `web/icons/*` | regenerate | favicon and PWA icons (incl. maskable) |
| `web/manifest.json` | change only if the generator leaves `background_color`/`theme_color` at the scaffold values | match the brand colours |
| `agent_docs/environment-setup.md` or `agent_docs/architecture.md` | change | one short "regenerate icons" command: `dart run flutter_launcher_icons` |
| `test/branding/launcher_icons_test.dart` | create | generated files exist with expected dimensions |
| `hitl-todo.md` | change | replace the "decide icon" item with "supply a 1024x1024 logo and rerun the generator" |

## Acceptance criteria

- [x] `dart run flutter_launcher_icons` runs clean and its output is committed; nothing else is hand-edited in generated files.
- [x] `web/favicon.png` is no longer the scaffold file; `web/icons/Icon-192.png` and `Icon-512.png` are 192x192 / 512x512 and differ from the scaffold; maskable icons exist.
- [x] iOS `Icon-App-1024x1024@1x.png` has no alpha channel.
- [x] `flutter build web --release` (with the four defines) still succeeds; `flutter analyze` and `flutter test` green.
- [x] A test asserts the PNG dimensions of the web icons and the iOS marketing icon (read the IHDR bytes; no image package needed).

## Open questions

None. Decided 2026-12-07 (owner): the logo becomes launcher icon and favicon.

## Done when

- [x] Acceptance criteria above all checked
- [x] `flutter analyze` clean and `flutter test` green
- [x] Micro maps / `CLAUDE.md` (`test/CLAUDE.md` for the new test folder) updated
- [x] Roadmap row and dependency graph updated

## Backtrack

- Output committed on `dev` together with this spec. `flutter_launcher_icons` 0.14.4 added as `dev_dependencies` (`flutter pub add --dev`). `pubspec.lock` gained only transitive additions (archive, checked_yaml, cli_util, image, posix, yaml and similar); no existing version changed.
- `pubspec.yaml`: the `flutter_launcher_icons:` block sets `image_path`, `android: true`, `ios: true`, `remove_alpha_ios: true`, and `web` with `generate`, `image_path` (same logo), `background_color` and `theme_color` `#3949AB`. The web `image_path` is an addition to the spec's list. Colour: `tokens.dart` has no brand background colour, so `AppColors.seed` (`#3949AB`) is used. The old scaffold value `#0175C2` is gone from the manifest.
- `ios/Runner.xcodeproj/project.pbxproj`: the generator changed `ASSETCATALOG_COMPILER_GENERATE_SWIFT_ASSET_SYMBOL_EXTENSIONS` from `YES` to `AppIcon` in the build configurations. This is a generator side effect, not part of the spec. It was reverted with `git checkout`, and the file is not part of this change.
- iOS `AppIcon.appiconset/Contents.json` was rewritten by the generator as minified JSON. It now also lists iPad entries and new 50x50, 57x57 and 72x72 files (`Icon-App-50x50@1x/@2x`, `57x57@1x/@2x`, `72x72@1x/@2x`, untracked). This is generator output, kept as the spec asks for regeneration.
- `web/manifest.json`: `background_color` and `theme_color` changed by the generator from `#0175C2` to `#3949AB` (the spec's "change only if the scaffold values remain" case did not apply; the generator changed them). The file lost its trailing newline. `name`, `short_name` and `description` ("A new Flutter project.") are still scaffold text and are outside S77; `web/index.html` was not changed.
- Android: only the five `mipmap-*/ic_launcher.png` files were regenerated. No adaptive icon, as the spec's non-goals say.
- The test asserts the IHDR colour type (no alpha) in addition to the dimensions the spec asks for.
- The doc line is in `agent_docs/environment-setup.md` (allowed by the spec's file table).
- Verification: `dart run flutter_launcher_icons` exit 0. `identify`: iOS 1024 is `srgb` (no alpha), web icons are `srgba` (fine for web). IHDR: 192/512 and maskable 192/512 match, iOS 1024 is colour type 2 (RGB). `dart format .` (1 file reformatted), `flutter analyze` no issues, `flutter test` all passed, `flutter build web --release` with four defines built, `audit_claude_md.sh` 19 docs 0 stale 0 missing, `loc_check.sh` passed. `check_specs.sh` fails only on S79 (`2026-12-07_0920-dev-gallery-and-local-run-task.md`, not registered by this task); S77 and S78 pass.
