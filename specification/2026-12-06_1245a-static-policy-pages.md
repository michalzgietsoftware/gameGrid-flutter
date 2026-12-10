# S67 Static policy pages (HTML) for VolleyRef

**Status:** Done (text superseded by decision 0017, 2026-12-10) | **Release:** v0.6.0 Public pages | **ID:** S67

**Depends on:** `2026-12-06_0925-router-skeleton-and-route-table.md`

## TLDR

Per decision S47 (option D), `/policies/volleyref` and `/policies/volleyref/pl` are plain static HTML files in `web/policies/`, copied verbatim (content and structure) from the legacy Astro pages in `docs/legacy/reference-code/policies-astro/volleyref/`, served at identical URLs with explicit 200 rewrites. They replace the Flutter policy pages of S46. The referee app store listings point at these URLs, so they must work without JavaScript.

## Goal

Keep the published privacy-policy URLs alive and robust for store reviewers and crawlers.

## Non-goals

- No Flutter widget, no ARB keys (policy text is content, not UI).
- No edit UI or CMS.
- No content changes (legal text is owned by the referee app; any change is a separate decision). **Superseded by decision 0017 (2026-12-10):** the text was updated for live match sharing; the legacy Astro files are history only, the HTML pages are the source of truth, and `scripts/check_policy_pages.sh` now checks structure and EN/PL parity instead of comparing with the Astro text.

## Legacy behaviour reference

See [`docs/legacy/behaviour-inventory.md`](../docs/legacy/behaviour-inventory.md) (search the ids below).

- SCR-POLICY, Q-17, `docs/legacy/reference-code/policies-astro/volleyref/index.astro` and `pl.astro`.

## Files to create / change

| Path | Action | Purpose |
|---|---|---|
| `web/policies/volleyref/index.html` | create | English page; copy of the Astro markup, Tailwind classes replaced by the small inline `policy.css`; language link to `/policies/volleyref/pl` |
| `web/policies/volleyref/pl/index.html` | create | Polish page; language link back |
| `web/policies/policy.css` | create | about 60 lines, light and dark via `prefers-color-scheme` |
| `netlify.toml` | change | rewrites `/policies/volleyref` and `/policies/volleyref/pl` (and trailing-slash variants) to the files with status 200 (no redirect, URL unchanged); policy pages excluded from the SPA fallback |
| `lib/router/routes.dart` | change | remove the `policyVolleyref*` placeholder routes (static files are served before the app) |
| `scripts/check_policy_pages.sh` | create | asserts that the headings and section count of the HTML equal the Astro source (diff guard) |
| `test/web/policy_pages_test.dart` | create | parses the HTML files: title, `lang`, h1, 11+ sections, language links, no `<script>` |

## Service API

None in this spec.

## Controller API

None in this spec.

## l10n keys

None new (reuse existing keys; no hardcoded strings).

## Design notes

Static files win over the SPA fallback on Netlify unless `force = true` is set, so no rule is needed for other files; the explicit 200 rewrites make `/policies/volleyref` (no trailing slash) work with and without Netlify pretty URLs. Decision record: `docs/decisions/0001-public-pages-hosting-and-seo.md`.

## Acceptance criteria

- [ ] `/policies/volleyref` and `/policies/volleyref/pl` return 200 with the full text and no JavaScript; the URLs never change (no redirect). Not checked: needs the Netlify deploy and a browser (only the netlify.toml rules and the no-script rule are covered by tests).
- [x] Text is a faithful copy: every heading and paragraph of the Astro source is present, including the "Last updated" date (`scripts/check_policy_pages.sh` compares headings, section count, links and all visible words; the owner still reviews the diff).
- [ ] `flutter build web` copies `web/policies/**` into `build/web/policies/**` (checked by listing the folder, no builds in tests). Not checked: the build was not run in this change; CI `build-web` covers it.
- [x] Both pages have `<html lang>`, `<title>`, a viewport meta tag and the language switch link.
- [x] The Flutter route table has no route for these paths and the SPA fallback does not shadow them (the rewrites come before `from = "/*"`, checked in `test/web/policy_pages_test.dart`).

## Tests to write

- `test/web/policy_pages_test.dart`
- `scripts/check_policy_pages.sh` (also run in CI by S09 once this lands)

## Open questions

None. Decided 2026-12-06. Consider moving the policy text to the referee app's own site later (separate decision).

## Done when

- [ ] Acceptance criteria above all checked (two browser and Netlify checks left open, see above)
- [x] `flutter analyze` clean and `flutter test` green
- [x] New strings present in both ARB files, `flutter gen-l10n` run, no hardcoded user-facing strings (no new strings: the policy text is content, not UI)
- [x] Relevant micro maps (`lib/**/AGENTS.md`) and `CLAUDE.md` updated if files/ownership changed
- [x] Roadmap row status updated in `specification/roadmap.md`
- [ ] One PR for this spec only (not yet committed)

## Backtrack

- **Diff guard is stronger than the spec.** `scripts/check_policy_pages.sh` compares the headings and section count (as specified) and also the link `href` values and the full sequence of visible words of `<main>` against the Astro source, plus the lang, title, viewport, stylesheet and no-script rules. A headings-only check cannot catch a changed paragraph, which the text criterion requires.
- **Section count.** The spec says "11+ sections". The Astro sources have 13 each, so the tests assert exactly 13.
- **Extra test.** `test/web/policy_pages_test.dart` also checks the `netlify.toml` rewrites (status 200, before `from = "/*"`, with and without trailing slash) and the dark-mode rule in `policy.css`. The rewrite order is the only guard for the SPA fallback.
- **Trailing-slash rewrites.** Added `/policies/volleyref/` and `/policies/volleyref/pl/` next to the four paths in the spec table, as the Design notes ask for trailing-slash variants.
- **Extra files.** `lib/router/app_router.dart` also loses the `placeholder_page.dart` import and the `_placeholder` helper (both only served the policy routes), and its doc comment changes. `test/router/routes_test.dart`, `test/router/app_router_test.dart` and `test/components/app_top_bar_test.dart` drop the policy placeholder expectations (the paths now show NotFoundPage). `lib/components/app_scaffold.dart` changes a doc comment only. `CLAUDE.md`, `lib/router/CLAUDE.md`, `lib/pages/CLAUDE.md` and `test/CLAUDE.md` are updated for the docs rule.
- **`PlaceholderPage` kept.** The class in `lib/pages/placeholder_page.dart` is no longer used by any route, but the router and smoke tests still assert `findsNothing` on it. It is not deleted here.
- **Security headers unchanged.** The CSP in `netlify.toml` is still report-only and `style-src 'self'` already allows `/policies/policy.css`. The pages have no inline script or style.
- **No flutter build web run.** The `build/web/policies/**` check is left for CI (`build-web`).

Recorded in owner feedback (2026-12-08, item 3): `http://127.0.0.1:3000/policies/volleyref` showed the 404 page under `flutter run`.

- **Deviation: dev-only redirect routes.** The criterion "The Flutter route table has no route for these paths" no longer holds. Flutter routes `/policies/volleyref`, `/policies/volleyref/` (and `/pl` variants) are registered in `lib/router/app_router.dart` (`Routes.policyVolleyref`, `Routes.policyVolleyrefPl`) and build `lib/pages/policy/policy_redirect_page.dart` (`PolicyRedirectPage(target)`). On the web the page does a full-page replace to `/policies/volleyref/index.html` (resp. `/pl/index.html`) through `window.location.replace` (`dart:js_interop`, conditional import `replace_location.dart`, stub on other platforms, no new dependency). Off the web it shows `NotFoundPage`.
- **Production unchanged.** On Netlify the rewrites in `netlify.toml` answer these paths before the SPA fallback (`test/web/policy_pages_test.dart` still checks that), so the Flutter route is never reached there. The auth guard keeps `/policies/*` always open (no change).
- **Why.** The Flutter dev web server serves `web/policies/volleyref/index.html` only at its file path; `/policies/volleyref` and its trailing-slash form fell back to the SPA `index.html`.
- **Not verified in a browser.** The full-page replace could not be run here. Covered: routes (with and without trailing slash) and the off-web 404 in `test/router/app_router_test.dart` and `test/pages/policy/policy_redirect_page_test.dart`. The web branch is not unit-tested (VM only).
