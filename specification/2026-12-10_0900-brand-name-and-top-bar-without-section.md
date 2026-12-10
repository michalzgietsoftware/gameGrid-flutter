# S113 App name GameGrid-volley and a top bar without the page title

**Status:** Draft | **Release:** v0.7.1 Branding and sharing | **ID:** S113

**Depends on:** `2026-12-06_1020-landing-and-top-bar-user-menu.md`, `2026-12-06_1310-responsive-accessibility-polish.md`

## TLDR

The top bar shows the brand `GameGrid-volley` and nothing after it: the separator and the page title (`{SECTION_NAME}`) are removed, because the title jumps in after the page loads and sometimes shows a placeholder. The app name becomes `GameGrid-volley` everywhere a user sees it. Owner request 2026-12-10, after the first production deploy.

## Goal

A top bar that never changes while the page loads, and one product name used consistently.

## Non-goals

- No redesign of the top bar actions or the user menu (S17, S51 stay as they are).
- No new page headings are invented here. Where a page loses its only title, the page content gets the heading (see Behaviour).
- The VolleyRef policy pages and their look: S114.
- No change of the Android/iOS package id, the launcher label of a store listing, or the domain.

## Legacy behaviour reference

- SCR-TOPBAR (S17). NEW scope: owner request, no legacy equivalent.

## Behaviour

- `AppTopBar` renders the logo and the brand text only. `AppScaffold.title` stays as a parameter, but it no longer feeds the top bar. It is used for the browser tab title (`Title` widget, `GameGrid-volley - <title>` when set, the plain brand otherwise) and for the semantics label of the page. No separator (`topBarSeparator`) and no second text in the bar.
- The brand text is the l10n value `appTitle`: `GameGrid-volley` in EN and PL.
- Pages whose title was only in the bar (profile, dashboard, 404, league and match pages that relied on it) show their title as a heading at the top of the page body. A page that already has a heading in its body gets no duplicate.
- The browser tab title never shows a placeholder: while data loads it is the plain brand.
- Everywhere else the name appears: `web/index.html` `<title>`, the web manifest `name` and `short_name`, `MaterialApp.title`, the Netlify edge function `siteName` (S68) and its test, the policy pages footer text if any. The launcher label of the Android app and the display name of the iOS app are `GameGrid-volley` too (owner decision 2026-12-10, question 1).

## Files to create / change

| Path | Action | Purpose |
|---|---|---|
| `lib/components/app_top_bar.dart` | change | drop the title, the separator and the title region of `_Brand` |
| `lib/components/app_scaffold.dart` | change | `title` feeds `Title` and semantics only |
| `lib/pages/**` | change | headings in the body where the bar was the only title |
| `lib/l10n/app_en.arb`, `lib/l10n/app_pl.arb` | change | `appTitle` = `GameGrid-volley`; `flutter gen-l10n` |
| `android/app/src/main/AndroidManifest.xml`, `ios/Runner/Info.plist` | change | launcher label and display name |
| `web/index.html`, `web/manifest.json` | change | name and title |
| `netlify/edge-functions/lib/meta_builder.ts` and its test | change | site name in link previews |
| `lib/components/CLAUDE.md`, `lib/pages/CLAUDE.md` | change if files move | docs rule |

## Service API and Controller API

None.

## l10n keys

| Key | EN | PL |
|---|---|---|
| `appTitle` | GameGrid-volley | GameGrid-volley |

New heading keys only where a page has no heading in its body today; each in both ARB files.

## Acceptance criteria

- [ ] The top bar contains the logo, `GameGrid-volley`, the actions and the account control, nothing else. Key `topBarSeparator` no longer exists.
- [ ] The bar is identical before and after a page loads (widget test: same children while a controller is loading and loaded).
- [ ] No overflow at 320 dp and at text scale 2 (S51 tests updated: fewer elements in the bar).
- [ ] The document title is the brand while loading and never contains a placeholder.
- [ ] `GameGrid-volley` in `web/index.html`, the manifest, `MaterialApp.title` and the S68 site name; the S68 Deno tests pass.
- [ ] No page lost its title: each former bar title is a heading in the body, once.

## Tests to write

- `test/components/app_top_bar_test.dart` (no separator, no title text, same content while loading)
- `test/components/app_scaffold_test.dart` (`title` reaches `Title`, not the bar)
- `netlify/edge-functions/lib/meta_builder.test.ts` (site name)
- affected page tests that looked up the title in the bar

## Open questions

1. DECIDED 2026-12-10 (owner): the Android launcher label and the iOS display name change to `GameGrid-volley` as well. Store listing texts are not part of this spec.
2. Is the product written `GameGrid-volley` with a lowercase `v` exactly? Default: yes, as in the owner's request.
3. Headings on pages that lose their bar title: default is one `Text` heading with the existing l10n key of the page.

## Done when

The standard checklist: `dart format`, `flutter analyze`, `flutter test`, `deno test netlify/edge-functions/`, both ARB files in sync, `scripts/audit_claude_md.sh`, Backtrack filled in this spec.
