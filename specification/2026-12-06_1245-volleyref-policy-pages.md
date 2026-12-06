# S46 VolleyRef privacy policy pages (EN / PL)

**Status:** Superseded (2026-12-06, by S67) | **Release:** v0.6.0 Public pages | **ID:** S46

**Depends on:** `2026-12-06_0925-router-skeleton-and-route-table.md`

## TLDR

> SUPERSEDED 2026-12-06: decision S47 (option D) serves `/policies/*` as plain static HTML files, not as Flutter pages. Implement S67 (`2026-12-06_1245a-static-policy-pages.md`) instead. The text below is kept as history; do not implement it.

Static `/policies/volleyref` and `/policies/volleyref/pl` GDPR pages for the referee mobile app, with the language toggle, kept at identical URLs so store listings do not break.

## Goal

Do not break the referee app's published privacy-policy URL when the old site is retired.

## Non-goals

- No editing UI; no CMS.

## Legacy behaviour reference

See [`docs/legacy/behaviour-inventory.md`](../docs/legacy/behaviour-inventory.md) (search the ids below).

- SCR-POLICY, Q-17, `docs/legacy/reference-code/policies-astro/`.

## Files to create / change

| Path | Action | Purpose |
|---|---|---|
| `lib/pages/policies/volleyref_policy_page.dart` | create | renders content for `Locale en|pl` from constants |
| `lib/pages/policies/volleyref_policy_content_en.dart` | create | text blocks |
| `lib/pages/policies/volleyref_policy_content_pl.dart` | create | text blocks |

## Service API

None in this spec.

## Controller API

None in this spec.

## l10n keys

None new (reuse existing keys; no hardcoded strings).

## Acceptance criteria

- [ ] Both URLs return 200 for anonymous users, no top bar.
- [ ] Content is a faithful copy of the Astro pages (headings, sections, 'Last updated' date) - diff reviewed by the owner.
- [ ] Language toggle switches between the two URLs.
- [ ] Strings are policy content, not UI strings: exempt from ARB (documented), but page chrome (toggle label) uses l10n.

## Tests to write

- `test/pages/policies/volleyref_policy_page_test.dart`: EN and PL render, toggle navigates

## Open questions

None. Superseded by S67 (decision 2026-12-06).

## Done when

- [ ] Acceptance criteria above all checked
- [ ] `flutter analyze` clean and `flutter test` green
- [ ] New strings present in both ARB files, `flutter gen-l10n` run, no hardcoded user-facing strings
- [ ] Relevant micro maps (`lib/**/AGENTS.md`) and `CLAUDE.md` updated if files/ownership changed
- [ ] Roadmap row status updated in `specification/roadmap.md`
- [ ] One PR for this spec only
