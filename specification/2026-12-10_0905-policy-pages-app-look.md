# S114 Policy pages in the look of the app

**Status:** Draft | **Release:** v0.7.1 Branding and sharing | **ID:** S114

**Depends on:** `2026-12-06_1245a-static-policy-pages.md`, `2026-12-06_0900a-app-branding-and-default-team-logo.md`, `2026-12-10_0900-brand-name-and-top-bar-without-section.md`

## TLDR

The static VolleyRef policy pages (EN and PL, plain HTML, no JavaScript) are restyled to match the Flutter app: the same colours, type, radii and spacing from the design tokens, and a header with the logo and the brand `GameGrid-volley` that links to `/`. The text of the policies does not change. Owner request 2026-12-10.

## Goal

A visitor who goes from the app to a policy page, or the other way, sees the same product.

## Non-goals

- No change of the legal text, headings or the list of links (decision 0017: every legal text change needs an owner review). Only structure around it (header, footer) and CSS.
- No JavaScript, no web fonts loaded from a third party, no tracking. The CSP stays as in `netlify.toml`.
- The GameGrid policy pages of v0.8.1 (S101) reuse this stylesheet; they are not built here.

## Legacy behaviour reference

- S67 static policy pages (CSS and HTML structure). NEW scope: owner request.

## Behaviour

- `web/policies/policy.css` takes its colour, radius and spacing values from `lib/design/tokens.dart` and the light and dark themes. The values are copied by hand into CSS custom properties; a comment names the Dart file they mirror. Light and dark follow `prefers-color-scheme`, as today.
- A header bar like the app top bar: logo (`assets/images/volleyref_logo.png` or the web icon already in `web/icons/`) and the text `GameGrid-volley`, linking to `/`. The language toggle stays on the page.
- The type is the app's Roboto (the files bundled in `assets/`), self-hosted from `/policies/fonts/` with `font-display: swap`, or the system stack when the owner prefers no font files (open question 1).
- The same `<h1>`, `<section>` and link structure, so `scripts/check_policy_pages.sh` keeps passing. The script gains a check for the header element.
- Print stylesheet unchanged or better (no header bar in print).

## Files to create / change

| Path | Action | Purpose |
|---|---|---|
| `web/policies/policy.css` | change | tokens, header, typography |
| `web/policies/volleyref/index.html`, `web/policies/volleyref/pl/index.html` | change | header markup only; text untouched |
| `web/policies/fonts/` | create (if open question 1 = self-host) | Roboto files |
| `scripts/check_policy_pages.sh` | change | header present, no `<script>`, EN and PL parity |
| `web/CLAUDE.md` or the root `CLAUDE.md` file map | change | docs rule, new folder |
| `netlify.toml` | change only if the font path needs a cache header | |

## Service API and Controller API

None.

## l10n keys

None (the static pages hold their own EN and PL text). The brand text is the literal `GameGrid-volley`.

## Acceptance criteria

- [ ] Header with logo and `GameGrid-volley` on both pages; the link goes to `/`.
- [ ] Colours match the app light and dark themes (checked side by side by the owner on the deployed site).
- [ ] No text of the policy changed: `git diff` of both HTML files shows only the header element.
- [ ] `scripts/check_policy_pages.sh` passes; no `<script>`, no external request.
- [ ] Readable at 320 dp and in print.

## Tests to write

- `scripts/check_policy_pages.sh` (extended: header element in both pages)

## Open questions

1. Self-host Roboto (about 150 KB, identical look) or keep the system font stack (no files, slightly different look). Default: self-host the regular and bold weights only.
2. The header logo: the launcher logo or the wide wordmark if one exists (S73). Default: the launcher logo.

## Done when

The standard checklist; the owner reviews the deployed pages in light and dark mode.
