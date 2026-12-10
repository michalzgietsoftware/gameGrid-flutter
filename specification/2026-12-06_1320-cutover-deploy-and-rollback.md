# S53 Cutover: deployment, DNS, auth redirect URLs, rollback

**Status:** Draft | **Release:** v0.7.0 Parity hardening (e2e, polish, cutover) | **ID:** S53

**Depends on:** `2026-12-06_1245a-static-policy-pages.md`, `2026-12-06_1255a-netlify-edge-meta-injection.md`, `2026-12-06_1305-parity-checklist-and-data-verification.md`, `2026-12-06_1250-public-hosting-and-seo-decision.md`, `2026-12-06_1010-update-password-screen-and-auth-deeplinks.md`

## TLDR

Deploy the Flutter web build to the chosen host, configure rewrites, add the new origins and mobile scheme to Supabase Auth redirect URLs, retire the Astro site, keep `/policies/volleyref*`, and define rollback.

Changed 2026-12-09 (Backtrack 9, decision [0016](../docs/decisions/0016-greenfield-production-deploy.md)): the Astro site and the hosted data are unused. The Flutter build is deployed to the existing Netlify site `https://gamegrid-volley.netlify.app`, overwriting the Astro site, and the hosted database is recreated from zero from `supabase/migrations/`. No DNS switch, no staging, no rollback to Astro. The title and file name are kept for references.

## Goal

A reversible switch of the frontend with the backend untouched. *Superseded 2026-12-09 (Backtrack 9):* a first production deploy of the Flutter web build and a hosted database recreated from the repo migrations, with an explicit owner confirmation before the destructive reset.

## Non-goals

- No backend schema change (apart from hardening migrations approved earlier). *2026-12-09:* the schema is not changed by this spec either; the hosted database is rebuilt from the existing migrations.

## Legacy behaviour reference

See [`docs/legacy/behaviour-inventory.md`](../docs/legacy/behaviour-inventory.md) (search the ids below).

- Section 0, Q-16, Q-17, `docs/legacy/ops/SUPABASE_CONFIGURATION.md`, old `netlify.toml`.

## Files to create / change

| Path | Action | Purpose |
|---|---|---|
| `.github/workflows/deploy-web.yml` | create | build with prod defines and deploy |
| `web/_redirects or netlify.toml` | create | SPA rewrite `/* /index.html 200`, cache headers for `main.dart.js` |
| `docs/cutover-runbook.md` | create | step list, owners, checks, rollback (rewritten 2026-12-09 as the first production deploy runbook, Backtrack 9) |
| `docs/auth-redirect-urls.md` | change | final list |
| `docs/decisions/0016-greenfield-production-deploy.md` | create | 2026-12-09 owner decision (Backtrack 9) |

## Service API

None in this spec.

## Controller API

None in this spec.

## l10n keys

None new (reuse existing keys; no hardcoded strings).

## Acceptance criteria

Superseded on 2026-12-09 (Backtrack 9; kept for history, not to be ticked):

- [x] ~~Runbook lists: freeze window, deploy to staging domain, smoke (S48) against staging, add redirect URLs, switch DNS/host alias, run `data_sanity.sql`, check `/policies/volleyref` and `/matches/<known id>`.~~ (Was satisfied by the old runbook, steps 1 to 23.)
- [x] ~~Rollback = re-point DNS/alias to the last Astro deployment (kept deployable for 30 days); no data rollback needed.~~ (Was satisfied by the old runbook, steps 17 and 22.)
- [ ] ~~Hosted Supabase migration history is reconciled with the squashed baseline (`supabase migration repair --remote` of the 13 legacy versions after the E1 to E9 diff, S89 delta in the same session).~~ No legacy history exists after the from-zero recreate.

Current criteria (2026-12-09):

- [x] Runbook lists, as the first production deploy: owner confirmation that the hosted database holds nothing needed, recreate from zero with `--no-seed` or a new project, verification (migration list, empty `public` diff, cron command, anon check), redirect URLs and templates, the `production` Environment, the Netlify takeover of the existing site (Git unlinked, old variables cleared), secrets, first deploy checks, the first `supabase-deploy.yml` run, the production smoke, CSP and the referee link follow-ups. (Repo: `docs/cutover-runbook.md`, G1, G2 and steps 1 to 17; owner-run, not executed yet.)
- [x] Rollback is defined per step: a frontend fault goes back to an earlier Flutter deploy or a reverted merge; the backend is fixed forward with a new migration; no rollback to Astro (decision 0016). (Repo: runbook.)
- [ ] Supabase Auth URL configuration holds exactly the production site URL and the two mobile schemes before the first deploy; email templates point to valid URLs (runbook steps 4, 5 and 13).
- [ ] The production database is a new Supabase project (EU region) built from `supabase/migrations/`, after the owner's written confirmation that the old one holds nothing needed (runbook step 1); the old project stays paused; afterwards `supabase migration list --remote` lists the 13 local versions, `supabase db diff --remote --schema public` prints nothing and the cron job has the schema-qualified command (runbook steps 2 and 3).
- [ ] Static policy pages (S67) and the edge meta function (S68) are live on `https://gamegrid-volley.netlify.app`; `netlify.toml` redirects verified (runbook steps 11 and 13).
- [ ] Old `/api/*` endpoints are gone with the Astro site; nobody uses that site and the owner confirmed on 2026-12-09 that VolleyRef does not call them (decision 0016).

## Tests to write

- ~~`(runbook rehearsal)`: dry run on staging~~ (no staging, Backtrack 9)
- `(manual)`: production smoke, runbook step 13

## Open questions

- Does the referee mobile app (refereeApp) call the old `externalLogin`/Bearer endpoints today? The old docs headers say PLANNED but the endpoint exists in code (`externalLogin.ts`); verify before shutting it down.
  Owner answer (2026-12-09, decision 0016): the Astro site is not used by anyone; it is wiped. The owner also confirmed that VolleyRef does not call `externalLogin`, the Bearer path or `MOBILE_API_KEY`. Closed; parity row API-AUTH-EXTERNAL is `deviation`.
- ~~Freeze length and the date of the switch.~~ Obsolete 2026-12-09: no users, no freeze.
- ~~Staging: which backend and how a staging build gets its own `SITE_URL` and `ENV_NAME`.~~ Obsolete 2026-12-09: only `prod` and `local` (decision 0016).
- How the hosted database is recreated (runbook G2.1, step 2). Owner answer (2026-12-09): a NEW Supabase project in an EU region, migrations applied with `supabase db push --remote`; the old project stays paused until the owner deletes it and all its secrets are obsolete. `supabase db reset --remote --no-seed` stays only as a documented fallback. Closed.
- Production web deploy trigger: deploy on every `master` push (current `build-web.yml`) or on `vX.Y.Z` tags and manual dispatch (this spec's Files table and Done when). Owner answer (2026-12-09): the first deploy keeps the `master` push (`build-web.yml` unchanged); the next app version moves to `vX.Y.Z` tags because the footer version comes from `git describe` (S81). Roadmap Backlog "Tag-based production web deploy". Closed for S53; see Backtrack 1. Runbook G2.2.
- Custom domain. Owner answer (2026-12-09): none before v1; development stays on `https://gamegrid-volley.netlify.app`; the domain is decided before any referee QR code is printed (runbook G2.4, roadmap Backlog). Closed.
- CSP: the enforcing date for `Content-Security-Policy` (runbook step 14). Owner decision, the repo keeps report-only until then.
- *Obsolete 2026-12-09 (from-zero apply, no existing rows):* S86 migrations in production (`20261208140100_referee_link_schema_fixes.sql` drops two constraints and a not-null on `match_referee_invites` and drops and recreates the trigger on `matches`; `20261208150000_referee_link_rpcs.sql` and `20261208150100_referee_link_fixes.sql` delete rows inside RPC bodies). S86 calls them additive; they drop and replace objects, and no row is destroyed by the migration itself. The owner confirms the read-through before the push (old runbook step 11.2).
- *Obsolete 2026-12-09 (no legacy schema, S89 Backtrack):* Hardening delta (S89): production runs the legacy definitions, so the schema diff of runbook step 9 is non-empty by design (the 'Behaviour changes' of `docs/legacy/migration-squash-report.md`, entries E1 to E9). S89 (`2026-12-09_1200-production-hardening-delta-migration.md`) is the migration that applies them. S53 is blocked by S89 for runbook steps 8 to 11. It is named here in prose and not in `Depends on:`, because S89 sorts after this file (naming rule in `specification/README.md`). Owner: the production dump, the apply window and the scratch gate (S89 Open questions 1 and 2). Step numbers in these two obsolete items refer to the runbook before 2026-12-09.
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
9. **Greenfield first deploy (2026-12-09, docs only; no hosted or production action).** Owner decision recorded as [0016](../docs/decisions/0016-greenfield-production-deploy.md): nobody uses the legacy Astro frontend or the hosted Supabase data. The Flutter web build goes to the same Netlify site `https://gamegrid-volley.netlify.app` (GitHub variables `SITE_URL` and `ENV_NAME=prod` already set), and the hosted database is recreated from zero from `supabase/migrations/`. Only `prod` and `local` exist. Consequences in this spec: the goal is no longer a reversible switch; the staging, freeze, DNS, data count, migration repair, E1 to E9 diff, scratch gate on a production dump and 30-day Astro retention parts are dropped (the old acceptance criteria are struck through, not deleted); `docs/cutover-runbook.md` is rewritten as G1, G2 and steps 1 to 17 with a "Dropped on 2026-12-09" appendix; the `/api/*` question is closed by the decision. New in the runbook: an owner-only confirmation before the destructive reset, `--no-seed` on `supabase db reset --remote` (the local seed is enabled in `config.toml`), the takeover of the existing Netlify site (unlink the Astro Git repository and builds, clear old variables), and the `production` Environment before the first `master` merge. Backtrack items 3, 4, 5 and 8 describe the previous runbook and stay as history. The title and file name keep "DNS" and "rollback" so links stay valid.
10. **Owner answers to the G2 gates (2026-12-09, docs only).** New Supabase project in an EU region (option A is the path, reset is a fallback; old project paused, its secrets obsolete); deploy trigger stays the `master` push for the first deploy, tag-based deploy planned for the next app version (roadmap Backlog, `build-web.yml` unchanged); no custom domain before v1; VolleyRef confirmed not to call `externalLogin`, the Bearer path or `MOBILE_API_KEY` (parity row API-AUTH-EXTERNAL now `deviation`). Open: the CSP enforcing date only.
