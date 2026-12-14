# S121 Rename the product to SMYLE-volley (user-visible)

**Status:** Done | **Release:** v0.7.2 UI polish | **ID:** S121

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

## Backtrack

Remaining `git grep -i gamegrid` hits outside `docs/`, `agent_docs/` and `specification/` after the rename (generator iteration 1). None is user-visible text, except `README.md` (repo readme, see below).

- `CLAUDE.md` (root line 3), `lib/**/CLAUDE.md`, `test/CLAUDE.md`, `.claude/skills/implement/SKILL.md`: CLAUDE.md and tooling files are not in the table; the file maps name classes and identifiers that stay. Rename later with the docs.
- `README.md` line 1 (`# GameGrid`): repository readme, not in the table and not shown in the app. Follow-up with the docs rename.
- `hitl-todo.md`: owner TODO list with the Netlify site `gamegrid-volley`, the hosts and the `web/policies/gamegrid/` path; docs-type file, kept until the docs rename.
- `mise.toml` line 1: repo name in a comment; the file is on the must-not-change list.
- `android/` namespace, applicationId, `MainActivity.kt` package, `ios/Runner.xcodeproj` `PRODUCT_BUNDLE_IDENTIFIER`: application ids (Non-goals).
- `io.gamegrid.app` deep link: `AndroidManifest.xml`, `Info.plist`, `supabase/config.toml`, `lib/services/supabase/supabase_auth_service.dart`, `test/services/supabase_auth_redirect_test.dart` (scheme kept, Non-goals).
- `supabase/config.toml` `project_id = "gamegrid"` (Non-goals).
- `supabase/migrations/*` comments: applied migrations are not edited.
- `e2e/package.json` name `gamegrid-e2e`: e2e package name (Non-goals).
- `lib/main.dart`, `lib/app.dart`, `lib/router/app_router.dart` comment, test files with `GameGridApp`: class name (Non-goals).
- `gamegrid.example`, `gamegrid.test` hosts in `test/**`, `netlify/edge-functions/lib/meta_builder.test.ts`, `test/contract/referee_link_v2_vectors.json`: example hosts (Non-goals). The vectors JSON description says "GameGrid to VolleyRef link" and is shared with the referee repo, so it stays until both repos change together.
- `scripts/data_sanity.sql` line 19 and `test/scripts/demo_data_test.dart`: container name `supabase_db_gamegrid` (Non-goals).
- `test/services/supabase_match_live_service_test.dart` line 145: a test comment ("a GameGrid call"); the spec names test assertions, not test comments, so it stays.
- Review (iteration 1, minor, fixed by the orchestrator): three lines in `lib/domain/CLAUDE.md` and `lib/components/CLAUDE.md` still named `gamegrid-<kebab>-qr.png` and `GameGrid-volley - <title>`; they describe behaviour this spec changed and now say `smyle-` and `SMYLE-volley`. The first heading of `README.md` also changed to `SMYLE-volley` (the repository front page is user-visible). The rest of `README.md`, `hitl-todo.md` and the other docs keep the old name until the rename of the documentation.
- One test comment (`test/services/supabase_match_live_service_test.dart:145`) still says GameGrid; it is internal and left.
