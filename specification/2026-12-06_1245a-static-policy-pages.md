# S67 Static policy pages (HTML) for VolleyRef

**Status:** Draft | **Release:** v0.6.0 Public pages | **ID:** S67

**Depends on:** `2026-12-06_0925-router-skeleton-and-route-table.md`

## TLDR

Per decision S47 (option D), `/policies/volleyref` and `/policies/volleyref/pl` are plain static HTML files in `web/policies/`, copied verbatim (content and structure) from the legacy Astro pages in `docs/legacy/reference-code/policies-astro/volleyref/`, served at identical URLs with explicit 200 rewrites. They replace the Flutter policy pages of S46. The referee app store listings point at these URLs, so they must work without JavaScript.

## Goal

Keep the published privacy-policy URLs alive and robust for store reviewers and crawlers.

## Non-goals

- No Flutter widget, no ARB keys (policy text is content, not UI).
- No edit UI or CMS.
- No content changes (legal text is owned by the referee app; any change is a separate decision).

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

- [ ] `/policies/volleyref` and `/policies/volleyref/pl` return 200 with the full text and no JavaScript; the URLs never change (no redirect).
- [ ] Text is a faithful copy: every heading and paragraph of the Astro source is present, including the "Last updated" date (owner reviews the diff).
- [ ] `flutter build web` copies `web/policies/**` into `build/web/policies/**` (checked by listing the folder, no builds in tests).
- [ ] Both pages have `<html lang>`, `<title>`, a viewport meta tag and the language switch link.
- [ ] The Flutter route table has no route for these paths and the SPA fallback does not shadow them.

## Tests to write

- `test/web/policy_pages_test.dart`
- `scripts/check_policy_pages.sh` (also run in CI by S09 once this lands)

## Open questions

None. Decided 2026-12-06. Consider moving the policy text to the referee app's own site later (separate decision).

## Done when

- [ ] Acceptance criteria above all checked
- [ ] `flutter analyze` clean and `flutter test` green
- [ ] New strings present in both ARB files, `flutter gen-l10n` run, no hardcoded user-facing strings
- [ ] Relevant micro maps (`lib/**/AGENTS.md`) and `CLAUDE.md` updated if files/ownership changed
- [ ] Roadmap row status updated in `specification/roadmap.md`
- [ ] One PR for this spec only
