# S53 Cutover: deployment, DNS, auth redirect URLs, rollback

**Status:** Draft | **Release:** v0.7.0 Parity hardening (e2e, polish, cutover) | **ID:** S53

**Depends on:** `2026-12-06_1245a-static-policy-pages.md`, `2026-12-06_1255a-netlify-edge-meta-injection.md`, `2026-12-06_1305-parity-checklist-and-data-verification.md`, `2026-12-06_1250-public-hosting-and-seo-decision.md`, `2026-12-06_1010-update-password-screen-and-auth-deeplinks.md`

## TLDR

Deploy the Flutter web build to the chosen host, configure rewrites, add the new origins and mobile scheme to Supabase Auth redirect URLs, retire the Astro site, keep `/policies/volleyref*`, and define rollback.

## Goal

A reversible switch of the frontend with the backend untouched.

## Non-goals

- No backend schema change (apart from hardening migrations approved earlier).

## Legacy behaviour reference

See [`docs/legacy/behaviour-inventory.md`](../docs/legacy/behaviour-inventory.md) (search the ids below).

- Section 0, Q-16, Q-17, `docs/legacy/ops/SUPABASE_CONFIGURATION.md`, old `netlify.toml`.

## Files to create / change

| Path | Action | Purpose |
|---|---|---|
| `.github/workflows/deploy-web.yml` | create | build with prod defines and deploy |
| `web/_redirects or netlify.toml` | create | SPA rewrite `/* /index.html 200`, cache headers for `main.dart.js` |
| `docs/cutover-runbook.md` | create | step list, owners, checks, rollback |
| `docs/auth-redirect-urls.md` | change | final list |

## Service API

None in this spec.

## Controller API

None in this spec.

## l10n keys

None new (reuse existing keys; no hardcoded strings).

## Acceptance criteria

- [ ] Runbook lists: freeze window, deploy to staging domain, smoke (S48) against staging, add redirect URLs, switch DNS/host alias, run `data_sanity.sql`, check `/policies/volleyref` and `/matches/<known id>`.
- [ ] Rollback = re-point DNS/alias to the last Astro deployment (kept deployable for 30 days); no data rollback needed.
- [ ] Supabase Auth URL configuration contains the new site URL and mobile scheme before DNS switch; email templates still point to valid URLs.
- [ ] Hosted Supabase migration history is reconciled with the squashed baseline: the production project recorded the 13 legacy migrations, so run `supabase migration repair` (mark the legacy versions reverted and the four `20260101...` versions applied) after confirming the schema diff is empty, before the first `supabase db push`.
- [ ] Static policy pages (S67) and the edge meta function (S68) are live on the production Netlify site; `netlify.toml` redirects verified.
- [ ] Old `/api/*` endpoints are gone: confirm nothing else calls them (mobile app uses Supabase directly; `externalLogin` unused) - owner confirms the referee app does not use `MOBILE_API_KEY`.

## Tests to write

- `(runbook rehearsal)`: dry run on staging

## Open questions

- Does the referee mobile app (refereeApp) call the old `externalLogin`/Bearer endpoints today? The old docs headers say PLANNED but the endpoint exists in code (`externalLogin.ts`); verify before shutting it down.

## Done when

- [ ] Acceptance criteria above all checked
- [ ] `flutter analyze` clean and `flutter test` green
- [ ] New strings present in both ARB files, `flutter gen-l10n` run, no hardcoded user-facing strings
- [ ] Relevant micro maps (`lib/**/AGENTS.md`) and `CLAUDE.md` updated if files/ownership changed
- [ ] Roadmap row status updated in `specification/roadmap.md`
- [ ] One PR for this spec only
