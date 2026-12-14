# S121 Rename the product to SMYLE-volley (user-visible)

**Status:** Draft | **Release:** v0.7.2 UI polish | **ID:** S121

**Depends on:** `2026-12-10_0900-brand-name-and-top-bar-without-section.md`, `2026-12-10_0905-policy-pages-app-look.md`, `2026-12-10_0915-qr-download-and-print.md`

## TLDR

GAMEGRID is a registered trademark in the United States, so the product name changes from `GameGrid-volley` to `SMYLE-volley` ("Start Managing Your League Easily"), as a temporary name (decision 0018). Only what users see changes. Package names, application ids, the deep link scheme and the Supabase project id stay. Owner request 2026-12-14.

## Goal

No user-visible text, file name or link preview says GameGrid.

## Non-goals

- No rename of the Dart package `game_grid`, the class `GameGridApp`, the Android `applicationId` and namespace, the iOS bundle id, the deep link scheme `io.gamegrid.app`, the Supabase `project_id`, container names, the repository, the domain or example hosts such as `gamegrid.example` in tests.
- No change of documentation, specs, `docs/` and `agent_docs/` text (new text says SMYLE-volley; the old text is renamed later).
- No change of the legal text of the policy pages beyond the brand name in the header (decision 0017); the owner reviews the pages.
- No new logo.

## Behaviour

- `GameGrid-volley` becomes `SMYLE-volley` and a standalone `GameGrid` in user-visible text becomes `SMYLE`, in: `appTitle`, `appLogoSemantics` (EN and PL), `web/index.html` (title, description, apple title), `web/manifest.json`, `netlify/edge-functions/lib/meta_builder.ts` (`SITE_NAME`) and its test, the Android label, the iOS display name, `web/policies/volleyref/index.html` and `pl/index.html` (brand text in the header only), `web/referee/index.html` (the sentences naming the app), `pubspec.yaml` description, `scripts/check_policy_pages.sh` (the expected brand text).
- QR download file names: `gamegrid-<kebab>-qr.png` becomes `smyle-<kebab>-qr.png` (`lib/domain/qr_png.dart`, `lib/components/qr_actions.dart` comments, the tests).
- Code comments in `lib/`, `scripts/` and `supabase/` that name the product are updated to SMYLE where they are about the product (not about identifiers). SQL migrations already applied are NOT edited (including comments).
- Tests that assert the old name are updated, including the Deno tests.

## Files to create / change

| Path | Action | Purpose |
|---|---|---|
| `lib/l10n/app_en.arb`, `lib/l10n/app_pl.arb` | change | brand strings; `flutter gen-l10n` |
| `lib/domain/qr_png.dart`, `lib/components/qr_actions.dart`, comments in `lib/**` | change | file name prefix, comments |
| `web/index.html`, `web/manifest.json`, `web/policies/volleyref/**`, `web/referee/index.html` | change | names |
| `netlify/edge-functions/lib/meta_builder.ts`, `.test.ts` | change | site name |
| `android/app/src/main/AndroidManifest.xml`, `ios/Runner/Info.plist` | change | labels only |
| `pubspec.yaml`, `scripts/check_policy_pages.sh`, `scripts/run_referee_local.sh`, `scripts/data_sanity.sql`, `supabase/functions/README.md` | change | text only |
| `test/**` | change | assertions of the old name |

## Service API and Controller API

None.

## l10n keys

| Key | EN | PL |
|---|---|---|
| `appTitle` | SMYLE-volley | SMYLE-volley |
| `appLogoSemantics` | SMYLE logo | Logo SMYLE |

## Acceptance criteria

- [ ] `git grep -i "gamegrid"` in `lib/l10n`, `web`, `netlify`, the Android label and the iOS display name finds nothing user-visible; the remaining hits in `lib/`, `test/`, `android/`, `ios/`, `supabase/` are the identifiers listed in the Non-goals.
- [ ] A list of the remaining hits outside docs is in the Backtrack, each with the reason it stays.
- [ ] `flutter analyze`, `flutter test`, `deno test netlify/edge-functions/`, `scripts/check_policy_pages.sh`, `supabase test db` pass; the e2e spec files that look up the brand text are updated.
- [ ] Policy pages: only the header brand text differs from before.

## Tests to write

- Update the existing assertions (top bar, scaffold, smoke, QR file name, meta builder).

## Open questions

None. The final name is temporary (decision 0018).

## Done when

The standard checklist; the owner looks at the top bar, the tab title, a shared link preview and a downloaded QR file name.
