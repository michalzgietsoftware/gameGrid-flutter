# S47 Public pages hosting and SEO: decision record

**Status:** Approved | **Release:** v0.6.0 Public pages | **ID:** S47

**Depends on:** `2026-12-06_0925-router-skeleton-and-route-table.md`

## TLDR

DECIDED 2026-12-06 (owner): option C plus D. The app stays one Flutter Web build on Netlify. A Netlify edge function injects per-page `<title>` and Open Graph meta for `/matches/*` and `/leagues/*` (data fetched from Supabase with the anon key); `/policies/*` are plain static HTML files. This spec is the decision record only (no code); the work is split into S67 (static policy pages) and S68 (edge meta injection).

## Goal

Make the SEO/preview trade-off explicit and unblock S43, S45, S46/S67, S68 and the cutover (S53).

## Non-goals

- No implementation here (see S67, S68).
- No server-side rendering of page content; organic search traffic for public leagues is not a goal.

## Legacy behaviour reference

See [`docs/legacy/behaviour-inventory.md`](../docs/legacy/behaviour-inventory.md) (search the ids below).

- SCR-MATCH and SCR-POLICY (server-rendered in the old app), README (Netlify SSR), Q-17.

## Files to create / change

| Path | Action | Purpose |
|---|---|---|
| `docs/decisions/0001-public-pages-hosting-and-seo.md` | create | the decision record (done with this change) |

## Service API

None in this spec.

## Controller API

None in this spec.

## l10n keys

None new (reuse existing keys; no hardcoded strings).

## Design notes

**Honest limitation:** a pure Flutter Web build cannot do true server-side rendering. Link-preview bots (WhatsApp, Slack, Facebook) do not run JS and see only `index.html`; titles set at runtime appear only after load.

| Option | Verdict (2026-12-06) |
|---|---|
| A. Flutter Web only | Rejected: generic previews. |
| B. Keep a thin Astro public site | Rejected: two codebases, duplicated standings logic. |
| **C. Flutter Web + Netlify edge meta injection** | **Chosen** for `/matches/*` and `/leagues/*` (S68). Bots only get the meta; humans get the app. |
| **D. Static policy pages** | **Chosen**: `/policies/*` as plain static HTML in `web/policies/`, notably `/policies/volleyref*` used by the referee app store listings (S67). |

Hosting is Netlify (see `netlify.toml`, `agent_docs/ci-cd.md`). Record: `docs/decisions/0001-public-pages-hosting-and-seo.md`.

## Acceptance criteria

- [ ] Decision record states the chosen option, date, owner and consequences (`docs/decisions/0001-public-pages-hosting-and-seo.md`).
- [ ] S67 and S68 exist in the roadmap and the dependency graph; S46 is marked superseded by S67.
- [ ] S53 (cutover) depends on S67 and S68.

## Tests to write

- `(none)`: decision record

## Open questions

None. Resolved 2026-12-06.

## Done when

- [ ] Acceptance criteria above all checked
- [ ] `flutter analyze` clean and `flutter test` green
- [ ] New strings present in both ARB files, `flutter gen-l10n` run, no hardcoded user-facing strings
- [ ] Relevant micro maps (`lib/**/AGENTS.md`) and `CLAUDE.md` updated if files/ownership changed
- [ ] Roadmap row status updated in `specification/roadmap.md`
- [ ] One PR for this spec only
