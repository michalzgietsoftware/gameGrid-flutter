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

- [x] Runbook lists: freeze window, deploy to staging domain, smoke (S48) against staging, add redirect URLs, switch DNS/host alias, run `data_sanity.sql`, check `/policies/volleyref` and `/matches/<known id>`. (Repo: `docs/cutover-runbook.md`, steps 1 to 23; each step is owner-run, the steps are not executed yet.)
- [x] Rollback = re-point DNS/alias to the last Astro deployment (kept deployable for 30 days); no data rollback needed. (Repo: runbook steps 17 and 22; the rollback itself is not rehearsed yet, see the Done when list.)
- [ ] Supabase Auth URL configuration contains the new site URL and mobile scheme before DNS switch; email templates still point to valid URLs.
- [ ] Hosted Supabase migration history is reconciled with the squashed baseline: the production project recorded the 13 legacy migrations, so run `supabase migration repair --remote` (mark the legacy versions reverted and the four `20260101...` versions applied) only after `supabase db diff --remote --schema public` shows exactly the expected delta list E1 to E9 of runbook step 9 (the diff covers the `public` schema only; the cron job E4 is checked by the read-only cron query of step 9.2), and the hardening delta migration (S89, `20260601000000_production_hardening_delta.sql`) is applied in the same session, before the first `supabase db push` of the S86 files. The schema diff is not empty before the push; it is empty after it (runbook step 11).
- [ ] Static policy pages (S67) and the edge meta function (S68) are live on the production Netlify site; `netlify.toml` redirects verified.
- [ ] Old `/api/*` endpoints are gone: confirm nothing else calls them (mobile app uses Supabase directly; `externalLogin` unused) - owner confirms the referee app does not use `MOBILE_API_KEY`.

## Tests to write

- `(runbook rehearsal)`: dry run on staging

## Open questions

- Does the referee mobile app (refereeApp) call the old `externalLogin`/Bearer endpoints today? The old docs headers say PLANNED but the endpoint exists in code (`externalLogin.ts`); verify before shutting it down.
  Owner answer: pending. Runbook step 9 (gate) and G2.5; hitl-todo item S53 (owner).
- Freeze length and the date of the switch (runbook G2.3, steps 6 and 20). Owner.
- Staging: which backend (production or integration project) and how a staging build gets its own `SITE_URL` and `ENV_NAME` (runbook step 1; `build-web.yml` has one pair of repository variables). Owner.
- Production web deploy trigger: deploy on every `master` push (current `build-web.yml`) or on `vX.Y.Z` tags and manual dispatch (this spec's Files table and Done when). Owner; see Backtrack 1.
- CSP: the enforcing date for `Content-Security-Policy` (runbook step 21). Owner decision, the repo keeps report-only until then.
- S86 migrations in production (`20261208140100_referee_link_schema_fixes.sql` drops two constraints and a not-null on `match_referee_invites` and drops and recreates the trigger on `matches`; `20261208150000_referee_link_rpcs.sql` and `20261208150100_referee_link_fixes.sql` delete rows inside RPC bodies). S86 calls them additive; they drop and replace objects, and no row is destroyed by the migration itself. The owner confirms the read-through before the push (runbook step 11.2).
- Hardening delta (S89): production runs the legacy definitions, so the schema diff of runbook step 9 is non-empty by design (the 'Behaviour changes' of `docs/legacy/migration-squash-report.md`, entries E1 to E9). S89 (`2026-12-09_1200-production-hardening-delta-migration.md`) is the migration that applies them. S53 is blocked by S89 for runbook steps 8 to 11. It is named here in prose and not in `Depends on:`, because S89 sorts after this file (naming rule in `specification/README.md`). Owner: the production dump, the apply window and the scratch gate (S89 Open questions 1 and 2).
- `/assets/*` is cached for one week with `stale-while-revalidate` (`netlify.toml`) and the Flutter asset names are not hashed. After a deploy that adds an asset, returning browsers can keep the old `AssetManifest` for up to a week. Owner decision whether to revalidate (`must-revalidate`) instead; not changed here.

## Done when

- [ ] Acceptance criteria above all checked
- [ ] `flutter analyze` clean and `flutter test` green
- [ ] New strings present in both ARB files, `flutter gen-l10n` run, no hardcoded user-facing strings
- [ ] Relevant micro maps (`lib/**/AGENTS.md`) and `CLAUDE.md` updated if files/ownership changed
- [ ] Roadmap row status updated in `specification/roadmap.md`
- [ ] One PR for this spec only

## Backtrack

Deviations from this spec made during implementation (date 2026-12-09, iteration 1, repo side only; no hosted or production action was taken):

1. **`deploy-web.yml` not created; `build-web.yml` reused.** `build-web.yml` already has a `build` job (`flutter build web --release` with `SUPABASE_URL`, `SUPABASE_ANON_KEY`, `SITE_URL`, `ENV_NAME`, `APP_VERSION` from `scripts/version.sh`) and a `deploy` job (Netlify CLI `netlify-cli@17`, `--prod` on a `master` push, preview with `--alias pr-<number>`). A second workflow would duplicate the build. The file is not changed for the deploy, because the current behaviour is the documented release flow (`agent_docs/ci-cd.md`) and cannot be verified without GitHub and Netlify. Gaps against the spec text, all for the owner (`hitl-todo.md`, S53 items): (a) the URL and anon key come from repository **secrets** (`secrets.SUPABASE_URL`, `secrets.SUPABASE_ANON_KEY`), not repository variables; (b) the deploy runs on every `master` push, not only on `vX.Y.Z` tags or `workflow_dispatch`; (c) the web production deploy has no `production` Environment gate (only `supabase-deploy.yml` has one); (d) one `SITE_URL`/`ENV_NAME` pair serves every build, so a staging build needs a second build (runbook step 1).
2. **`netlify.toml` caching.** `/icons/*` was `public, max-age=31536000, immutable`. Icons are not content-hashed (S77 regenerates them under the same names), so `immutable` was contrary to this spec's rule. Changed to `public, max-age=0, must-revalidate`. Added an explicit `/main.dart.js` rule with `public, max-age=0, must-revalidate` (not immutable). The file row "`web/_redirects or netlify.toml`": `netlify.toml` is used, no `_redirects`. SPA rewrite, `/referee/*`, `.well-known` headers, the `meta-injection` edge function and the policy rules are unchanged.
3. **Migration reconciliation counts.** The spec says "the four `20260101...` versions applied" and "13 legacy versions". The repo has 12 files in `supabase/migrations/`: four baseline (`20260101000000` to `20260101000300`), the S72 guard `20260101000400_system_users_guard.sql` (not part of the squash, never repaired), and seven S86 files (`20261208120000` to `20261208150200`). The 13 legacy versions are taken from `docs/legacy/migration-squash-report.md` (the legacy migration directory of the old project). The runbook therefore pushes eight pending files (guard and seven S86 files) after the repair, in timestamp order (`docs/cutover-runbook.md` steps 8 to 11). *Corrected in iteration 2: nine files are pushed, the S89 delta sits between the guard and the S86 files; see item 8.*
4. **Runbook scope.** `docs/cutover-runbook.md` covers the spec list plus gates G1 to G3, the staging rehearsal, the freeze and the automatic `supabase-deploy.yml` gate (the `workflow_run` trigger would push migrations after any green `master` CI), the Netlify production URL checks before DNS, a monitoring list and a communication note.
5. **`docs/auth-redirect-urls.md`.** Added the staging row, the final list for the cutover, the rule that nothing is removed before the DNS switch, and the email template check. No new entries were invented: the production and staging values are placeholders.
6. **Acceptance boxes.** Two boxes ticked because the repo file satisfies them (runbook content). All others stay open: they are owner actions on hosted systems (redirect URLs, migration history, DNS, Netlify, retention) or owner answers (`externalLogin`, `/api/*`).
7. **No new decision record.** The open owner choices (see Open questions) are in `hitl-todo.md`, not in `docs/decisions/`. The Firebase share decision (Q-S86-2) is recorded in S86 and is cited in the runbook only.
8. **Iteration 2 (2026-12-09, repo side only; no hosted or production action).** Verifier BLOCKER: the squashed baseline differs from the production schema on purpose (the eight 'Behaviour changes' of `docs/legacy/migration-squash-report.md`; production still runs the 13 legacy definitions). The acceptance text 'after confirming the schema diff is empty' was wrong: the diff is expected to be non-empty and must match the delta list E1 to E9 (runbook step 9). The hardening delta `20260601000000_production_hardening_delta.sql` (S89, `specification/2026-12-09_1200-production-hardening-delta-migration.md`) carries the changes to production. It is applied after the history repair and before the S86 files, because the S86 files replace objects the delta touches. The baseline files are not edited. Also changed in iteration 2: the runbook uses `--remote` instead of `--linked` (CLI 3.x: 'local by default'; `--linked` deprecated); the freeze in step 6 lasts until step 20 (step 12 merges to `master`); the S86 read-through in step 11.2 says that nothing destroys rows (the trigger on `matches` is dropped and recreated, the constraints and the not-null are on `match_referee_invites`, created empty by the previous file, and the `delete` statements are inside RPC bodies); the `supabase-deploy.yml` `db push` without `--remote` targets the local database on CLI 3.x, so it is recorded as follow-up N1 (runbook, `hitl-todo.md`) and the workflow is not edited here. (Later, 2026-12-09: the workflow now runs `supabase db push --remote`; still unrun on GitHub.)
