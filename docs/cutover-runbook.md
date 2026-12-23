# First production deploy runbook (S53)

The ordered steps for the first production deploy of GameGrid: the Flutter web build goes to the existing Netlify site `https://gamegrid-volley.netlify.app` (it overwrites the old Astro site), and the hosted Supabase database is recreated from zero from `supabase/migrations/`. Nobody uses the Astro site or the hosted data, so nothing is preserved and there is no rollback to Astro; the new hosted database is a new Supabase project in an EU region, and the old project stays paused until the owner deletes it (decision [0016](decisions/0016-greenfield-production-deploy.md), 2026-12-09). Three environments exist since decision [0021](decisions/0021-test-environment-and-promotion-flow.md) (S135, 2026-12-23): `local`, `test` (a second hosted project and Netlify site, not covered by this runbook) and `prod` (hosted, this runbook).

This file is the step list. The owner records the results in [`cutover-signoff.md`](cutover-signoff.md) and the open items in [`../hitl-todo.md`](../hitl-todo.md). The steps that the 2026-12-09 decision removed are listed in the appendix "Dropped on 2026-12-09".

Sources: `specification/2026-12-06_1320-cutover-deploy-and-rollback.md` (S53), decisions [0001](decisions/0001-public-pages-hosting-and-seo.md) (public pages), [0012](decisions/0012-hosting-netlify-and-env-secrets.md) (hosting), [0015](decisions/0015-referee-qr-v2-link-and-claim-token.md) (referee link), [0016](decisions/0016-greenfield-production-deploy.md) (this flow), [`auth-redirect-urls.md`](auth-redirect-urls.md), [`../agent_docs/ci-cd.md`](../agent_docs/ci-cd.md), [`../e2e/README.md`](../e2e/README.md).

## Owners and conventions

- **OWNER-ONLY**: a hosted-project, Netlify, GitHub-settings or Supabase-dashboard action. An agent never runs it and never runs anything against a hosted or production service. The owner runs these steps by hand.
- **Agent (local)**: a repo check that runs against the local Supabase stack or on the repo only. An agent may run these, and the owner may too.
- `<SITE_URL>` is `https://gamegrid-volley.netlify.app` (GitHub repository variable `SITE_URL`, set 2026-12-09; `ENV_NAME=prod`). Placeholders in angle brackets are filled in by the owner and never committed: `<PROJECT_REF>`, `<SUPABASE_URL>`, `<KNOWN_MATCH_UUID>` (a match the owner creates in step 13).
- **CLI target**: the Supabase CLI is 'local by default' from 3.x (`supabase --version`, 3.2.0 when this was written). Every hosted command in this runbook passes `--remote` (the project from `supabase link`). `--linked` is deprecated and not used here. Record the CLI version in `cutover-signoff.md`.
- **Workflow target (N1)**: `.github/workflows/supabase-deploy.yml` used to run `supabase db push` without `--remote`, which on CLI 3.x targets the local database. It now runs `supabase db push --remote` (changed 2026-12-09 on `dev`; never run on GitHub). Its first run is checked in step 12; until then the `production` Environment reviewers (step 6) reject automatic runs.
- Every step has: **Owner**, **Do**, **Check** (stop when it fails) and **Rollback**.

## Gates

### G1. Repo state (Agent, local)

- **Owner**: Agent (local) for the scripts; owner reads the result.
- **Do**: on the commit to be merged to `master`, run `scripts/check_parity.sh`, `scripts/check_specs.sh`, `scripts/check_policy_pages.sh`, `scripts/audit_claude_md.sh`, `scripts/loc_check.sh`, `flutter analyze`, `flutter test`. Run `mise run e2e` (or `scripts/run_e2e.sh`) against the local stack, and `supabase db reset` then `supabase test db` (pgTAP) locally.
- **Check**: all green. `scripts/run_e2e.sh` runs only against `127.0.0.1`/`localhost` (it refuses other hosts).
- **Rollback**: none; do not continue until green.

### G2. Owner decisions (OWNER-ONLY)

- **Owner**: owner.
- **Do**: decide and record in the S53 Open questions (or a decision file):
  1. How the hosted database is recreated (step 2). **Decided 2026-12-09:** a new Supabase project in an EU region (option A). `supabase db reset --remote --no-seed` on the old project (option B) is only a documented fallback.
  2. Production web deploy trigger. **Decided 2026-12-09:** the first deploy keeps the deploy on every `master` push (`build-web.yml` unchanged). The next app version moves the production deploy to release tags `vX.Y.Z`, because the footer version comes from `git describe` (`scripts/version.sh`, S81); roadmap Backlog row "Tag-based production web deploy".
  3. CSP enforcing date (step 14 names the trigger). Open.
  4. Custom domain. **Decided 2026-12-09:** none before v1; development stays on `https://gamegrid-volley.netlify.app`. The domain is decided before any referee QR code is printed.
- **Check**: the answers are written down; only item 3 is open.
- **Rollback**: none.

## Phase 1: hosted Supabase

### 1. Confirm the hosted database holds nothing needed (OWNER-ONLY, read-only)

- **Owner**: owner. This is the gate before the old data is given up: before the old project is deleted (option A) or reset (fallback B).
- **Do**: in the Supabase dashboard of the current hosted project, open Table Editor and read the row counts of `profiles`, `leagues`, `teams` and `matches`; open Authentication > Users and read the user count. Look, do not export or copy anything.
- **Check**: the owner confirms in writing in `cutover-signoff.md` section 2 (date and the sentence "the hosted database holds nothing I need") before step 2. If anything is needed, stop: the old project is not deleted and decision 0016 is revisited.
- **Rollback**: none (read-only).

### 2. Create the new hosted project from zero (OWNER-ONLY)

- **Owner**: owner, after step 1. Never run by an agent.
- **Do** (option A, decided 2026-12-09):
  1. Create a new Supabase project in an EU region (record the region for the privacy policy, S90 owner item). Keep its database password in the owner's password manager only.
  2. Apply the migrations:

     ```bash
     supabase link --project-ref <PROJECT_REF>
     supabase db push --remote --dry-run
     supabase db push --remote
     ```

     `<PROJECT_REF>` is the NEW project's ref. The dry run must list exactly the 13 files of `supabase/migrations/` (four baseline `20260101000000` to `20260101000300`, the guard `20260101000400`, the S89 delta `20260601000000` and seven S86 files `20261208120000` to `20261208150200`). `db push` never runs the seed.
  3. The new project's `SUPABASE_URL`, anon key and project ref replace the old ones everywhere: GitHub repository secrets `SUPABASE_URL` and `SUPABASE_ANON_KEY` (step 8), the `production` Environment secrets `SUPABASE_PROJECT_REF` and `SUPABASE_DB_PASSWORD` (step 6), the Netlify site variables (step 7), the Auth settings and templates of the new project (steps 4 and 5), and the exact host in the CSP (step 14).
  4. The old project stays paused and untouched (pause it in the dashboard; do not delete it) until the owner deletes it in a later, separate step. Every secret of the old project is obsolete from now on: its URL, anon key, service-role key, database password and project ref. Nothing new may use them; delete them wherever the owner kept them.
- **Fallback B (only if option A cannot be used): reset the old project.**

    ```bash
    supabase link --project-ref <PROJECT_REF>
    supabase db reset --remote --no-seed
    ```

    `--no-seed` is mandatory: `supabase/config.toml` has `[db.seed] enabled = true`, so a reset without it loads `supabase/seed.sql` (dev users with a known password) into production. The command asks for confirmation; do not pass `--yes`.

  A connection password, if the CLI asks for one, goes into the owner's shell only (never printed, never committed).
- **Check**: the commands end without error; step 3 passes; the old project is paused, not deleted.
- **Rollback**: option A changes nothing in the old project; until it is deleted, nothing is lost. Fallback B destroys the old data by design (step 1 is the gate). A failed migration is fixed forward with a new timestamped migration, never by editing an applied one (`supabase/CLAUDE.md`).

### 3. Verify the recreated database (OWNER-ONLY, read-only)

- **Owner**: owner.
- **Do** and **Check**:
  - `supabase migration list --remote`: the local and remote columns list the same 13 versions; no legacy `2025*` version.
  - `supabase db diff --remote --schema public` prints nothing (the hosted `public` schema equals `supabase/migrations/`).
  - Cron job (not covered by the `public` diff), in the dashboard SQL editor: `select jobname, command from cron.job;` shows `transition-planned-leagues-to-started` with `select public.transition_planned_leagues_to_started();`.
  - Authentication > Users: only the two banned system users of `20260101000400`. No `dev-owner@example.com` (that would mean the seed ran). Fallback B only: delete any leftover legacy user in the dashboard (unused by decision 0016); if the seed ran, reset again with `--no-seed`.
  - Edge Functions (fallback B only): delete any legacy function that is not in `supabase/functions/`.
  - Anonymous RLS spot check with the anon key only (`$SUPABASE_ANON_KEY` from the owner's shell, never printed):

    ```bash
    curl -s "<SUPABASE_URL>/rest/v1/leagues?select=id&is_public=eq.false" -H "apikey: $SUPABASE_ANON_KEY" -H "Authorization: Bearer $SUPABASE_ANON_KEY"
    ```

    Expected: `[]`.
- **Rollback**: none (read-only). A failure stops the deploy; fix forward.

### 4. Auth URL configuration (OWNER-ONLY)

- **Owner**: owner.
- **Do**: Authentication > URL Configuration. Site URL `https://gamegrid-volley.netlify.app`. Redirect URLs exactly the production list of [`auth-redirect-urls.md`](auth-redirect-urls.md): `https://gamegrid-volley.netlify.app/auth/callback`, `io.gamegrid.app://auth-callback`, `volleyref://auth-callback`. The new project starts empty; with fallback B, remove the old Astro `/api/auth/callback` entries and any other entry.
- **Check**: the list matches `auth-redirect-urls.md` exactly. The emails are checked in step 13.
- **Rollback**: re-enter the previous list (keep a copy before editing).

### 4a. Invite function secrets for browser calls (OWNER-ONLY, S61)

- **Owner**: owner.
- **Do**: `supabase secrets set SITE_URL=https://gamegrid-volley.netlify.app --project-ref <ref>` (the same value as step 4; the Edge Function `invite-member` answers the browser only for this origin, see `docs/smtp-setup.md` section 1). Leave `CORS_ALLOWED_ORIGINS` unset unless a second web origin is needed. Then deploy `invite-member`.
- **Check**: in the web app on the production URL, the owner sends one invitation from the Members tab and it is accepted without a browser CORS error (devtools console empty). A preflight `OPTIONS` to `https://<ref>.supabase.co/functions/v1/invite-member` with `Origin: https://gamegrid-volley.netlify.app` answers 204 with `Access-Control-Allow-Origin` set.
- **Rollback**: `supabase secrets unset CORS_ALLOWED_ORIGINS`; the browser invitations then stop, the rest of the app is unaffected.

### 5. Email templates (OWNER-ONLY)

- **Owner**: owner.
- **Do**: Authentication > Email Templates, "Confirm signup" and "Reset password". The links use `{{ .ConfirmationURL }}` (or `{{ .SiteURL }}` plus `/auth/callback`). The legacy text `{{ .SiteURL }}/api/auth/callback?type=signup` (and `?type=recovery`, see `docs/legacy/ops/SUPABASE_CONFIGURATION.md`) must not be there. Custom SMTP is a separate item (S104 owner items); the built-in sender is rate-limited.
- **Check**: no template contains `/api/auth/callback`. The rendered links are checked in step 13.
- **Rollback**: restore the previous template text (keep a copy before editing).

## Phase 2: GitHub and Netlify

### 6. GitHub Environment `production` (OWNER-ONLY, before any merge to `master`)

- **Owner**: owner.
- **Do**: Settings > Environments > `production`: Required reviewers (the owner), deployment branches restricted to `master`. Environment secrets `SUPABASE_ACCESS_TOKEN`, `SUPABASE_PROJECT_REF` and `SUPABASE_DB_PASSWORD` (both of the NEW project of step 2) (`agent_docs/ci-cd.md`).
- **Check**: the Environment exists with reviewers before step 10. Otherwise GitHub creates it unprotected on the first `supabase-deploy.yml` run, and the `workflow_run` trigger would run it after the green CI on `master`.
- **Rollback**: none needed.

### 7. Take over the existing Netlify site (OWNER-ONLY)

- **Owner**: owner, in the Netlify UI of the site `gamegrid-volley` (the old Astro site).
- **Do**:
  1. Site configuration > Build & deploy > Continuous deployment: unlink the Git repository (or stop builds), so no Astro build can run and overwrite the Flutter deploy. Turn off deploy previews and branch deploys from Git. Deploys come from GitHub Actions only (`build-web.yml`).
  2. Site configuration > Environment variables: delete every old Astro variable. If one of them was a Supabase service-role key or `MOBILE_API_KEY`, treat it as exposed history: it belongs to the old project, whose secrets are obsolete (step 2.4); with fallback B rotate the keys in the Supabase dashboard (Settings > API).
  3. Add the site environment variables `SUPABASE_URL` and `SUPABASE_ANON_KEY` (URL and anon key of the NEW project of step 2, never the service-role key) for the `meta-injection` edge function (S68).
  4. Note the Site ID (Site configuration > Site details) for step 8. Do not rename the site: its name is the production URL.
- **Check**: no Git repository linked; the variable list holds only the two new names.
- **Rollback**: none. The old Astro deploys stay in the deploy list but are not a rollback target (decision 0016).

### 8. Repository secrets (OWNER-ONLY)

- **Owner**: owner.
- **Do**: Settings > Secrets and variables > Actions, repository secrets `SUPABASE_URL` and `SUPABASE_ANON_KEY` (the NEW project of step 2), `NETLIFY_AUTH_TOKEN` and `NETLIFY_SITE_ID` (the existing site, step 7.4). The variables `SITE_URL=https://gamegrid-volley.netlify.app` and `ENV_NAME=prod` are already set.
- **Check**: the four names exist (values are not readable back, that is expected).
- **Rollback**: none needed.

### 9. First E2E workflow run on GitHub (OWNER-ONLY)

- **Owner**: owner.
- **Do**: run the `E2E` workflow once through `workflow_dispatch` (`.github/workflows/e2e.yml`). It runs against a local stack inside the runner, not against production.
- **Check**: green, or the first failure recorded in the S48 Backtrack.
- **Rollback**: none.

## Phase 3: first deploy

### 10. Merge to `master`: production web deploy (owner merge, then CI)

- **Owner**: owner merges; CI builds and deploys.
- **Do**: merge `dev` into `master` by PR (CI green). For this first deploy the trigger stays the `master` push (G2.2); tag-based deploys come with the next app version. The `build-web.yml` job `build` produces the artifact and the `deploy` job runs `netlify-cli@17 deploy --dir=build/web --prod` (S53 Backtrack 1). `supabase-deploy.yml` then waits for approval in the `production` Environment: handle it in step 12, not before.
- **Check**: the deploy log shows a production deploy to the existing site and the edge function list of exactly one function, `meta-injection` (S68 Backtrack 14).
- **Rollback**: `Publish deploy` of an earlier Flutter deploy, or revert the merge commit and redeploy. Before the first Flutter deploy there is no earlier Flutter deploy: fix forward.

### 11. First deploy checks (OWNER-ONLY, read-only `curl`)

- **Owner**: owner, on `https://gamegrid-volley.netlify.app`.
- **Do** and **Check**:
  - Flutter build: `curl -s https://gamegrid-volley.netlify.app/ | grep -c flutter_bootstrap.js` prints `1` (not the Astro page).
  - Headers on `/`: `curl -sI https://gamegrid-volley.netlify.app/` contains `X-Frame-Options: DENY`, `Referrer-Policy: strict-origin-when-cross-origin`, `Strict-Transport-Security`, and `Content-Security-Policy-Report-Only` (not the enforcing header yet).
  - Policy pages (S67): `curl -sI .../policies/volleyref` and `.../policies/volleyref/pl` return 200, the body has the policy `<h1>`, served from the static file, not from `index.html`.
  - SPA fallback: `curl -sI .../some/unknown/path` returns 200 with `index.html`.
  - Referee fallback (S86 A3, decision 0015): `curl -sI .../referee/<any-uuid>` returns 200 and `Referrer-Policy: no-referrer`. If two `Referrer-Policy` values are returned, stop: the merge of the `/*` and `/referee/*` header rules on Netlify is not verified (`hitl-todo.md`, S86 A3).
  - Association files: `curl -sI .../.well-known/assetlinks.json` and `.../.well-known/apple-app-site-association` return 200 with `Content-Type: application/json` and no redirect. They still hold the TODO placeholders until step 15.
  - Netlify UI: the deploy lists exactly one edge function, `meta-injection`, and no Netlify Functions (no leftover Astro `/api/*` function).
- **Rollback**: step 10 rollback.

### 12. `supabase-deploy.yml` first run (OWNER-ONLY, note N1)

- **Owner**: owner.
- **Do**: approve one run in the `production` Environment (the one queued by step 10, or a `workflow_dispatch` run) after reading the commit. Reject any other queued run until this one is checked.
- **Check**: the log shows `supabase link` to `<PROJECT_REF>`, `supabase db push --remote` reporting that the remote database is up to date (step 2 applied every migration), and `supabase functions deploy` deploying `transition-league-status`. Any sign that it targeted a local database stops automatic approvals until fixed.
- **Rollback**: none needed for an up-to-date push. A wrong push is fixed forward with a new migration.

### 13. Production smoke (OWNER-ONLY)

- **Owner**: owner, with an owner test account on the production backend (the database is empty, so the owner creates the data).
- **Do**:
  - sign up, confirm by the email link (link host is `<SITE_URL>`, path `/auth/callback`, the Flutter page opens), sign in;
  - reset password from the email link, sign in with the new password;
  - create a league, add 4 teams, generate the schedule, enter one result, check the standings; note one match id as `<KNOWN_MATCH_UUID>`;
  - open `/matches/<KNOWN_MATCH_UUID>` in a private window: a public match shows, a private match gives not found;
  - bot meta (S68): `curl -sA facebookexternalhit https://gamegrid-volley.netlify.app/matches/<KNOWN_MATCH_UUID> -D - | grep -i -E 'cache-control|vary|<title>'` shows `Cache-Control: public, max-age=300`, `Vary` with `User-Agent`, and a `<title>`; the security headers still apply to the injected response;
  - open `/referee/<uuid>#t=<token>&v=2` without the app: the fallback page with the store buttons shows;
  - reload a deep link (for example `/dashboard`): the SPA fallback works;
  - on a device, the `io.gamegrid.app://auth-callback` email link opens the app (if mobile is in scope);
  - delete a PLANNED league, change the password and check the old one fails.
- **Check**: every item passes. A failure stops the sign-off; record it in S48 Backtrack or the hitl item. Delete the smoke data afterwards if it should not stay public.
- **Rollback**: step 10 rollback for a frontend fault.

### 13a. Invitation live check (OWNER-ONLY, S128)

- **Owner**: owner, with a real owner account on the production backend and a SECOND account with its own mailbox that the owner controls (a different address from the owner's: the league owner is already a member, so inviting the owner's own address is refused with 409 `already_member` and no mail is queued). Run after step 13. The local check (`mise run check-invite-flow`) proves the same chain on the local stack only.
- **Do**:
  - set the Edge Function secrets for the hosted project, as in `docs/smtp-setup.md` section 1 (`EMAIL_WORKER_SECRET` (same as the Vault value), `SITE_URL`, `EMAIL_TRANSPORT=smtp` and the `SMTP_*` and `EMAIL_FROM` values). Never write them into the repository. `invite-member` needs no secret of its own; `supabase functions deploy --yes` (the `supabase-deploy.yml` workflow) deploys it with `email-worker`;
  - in the app, open a league of the owner and invite the address of the second account (role viewer) with the invite action (S60);
  - wait for the mail (the cron tick runs every minute; allow about two minutes);
  - check the mail arrives from the verified sender domain of `EMAIL_FROM` (Gmail "Show original": SPF, DKIM and DMARC `pass`) and that the link points to `<SITE_URL>/invitations/<token>`;
  - open the link, sign in with the second account (confirmed, same address as invited) and accept;
  - in the SQL editor (as postgres, read-only): `select status, payload = '{}'::jsonb as payload_empty, sent_at from public.email_outbox where template = 'league_invitation' order by created_at desc limit 1;`
- **Check**: the mail arrives from the verified domain; the link opens; accepting shows the league; the membership is there; the query returns `sent` and `payload_empty = true`. A `dead` or `failed` row, or a non-empty payload, stops the sign-off: record it in `cutover-signoff.md`.
- **Rollback**: the owner revokes the invitation in the app (it stays in the table as revoked). Delete the test league only if it should not stay. No other data changes.

## Phase 4: after the first deploy

### 14. CSP: from report-only to enforcing (OWNER-ONLY decision, then a repo change)

- **Owner**: owner decides the date (G2.3). `netlify.toml` keeps `Content-Security-Policy-Report-Only` until the smoke (step 13) passes on the production build.
- **Do**: after the decision, a PR renames the key `Content-Security-Policy-Report-Only` to `Content-Security-Policy` in `netlify.toml`; the value stays, except that `https://*.supabase.co` and `wss://*.supabase.co` become the exact project host (TODO in `netlify.toml`). Before the PR, check the browser console of the production build for CSP violations (Flutter needs inline bootstrap, wasm and CanvasKit from gstatic).
- **Check**: no CSP violation on sign-in, the schedule and the public match page.
- **Rollback**: revert the PR and redeploy `master`.

### 15. Referee link follow-ups, before any referee QR is printed (OWNER-ONLY values, then a repo change)

- **Owner**: owner supplies the values (`hitl-todo.md`, S86 A3).
- **Do**: the VolleyRef signing-key SHA-256 fingerprint in `web/.well-known/assetlinks.json`, the Apple team id (only with iOS) in `apple-app-site-association`, and the store URLs in `web/referee/index.html`. Deploy, then repeat the association checks of step 11 and run Google's Digital Asset Links tester for `<SITE_URL>/referee/*`.
- **Check**: the tester verifies `io.github.aboshii.referee`; the fallback page shows real store links.
- **Rollback**: revert the PR.

### 16. Monitoring, first 7 days (OWNER-ONLY)

- **Owner**: owner.
- **Do and check**: Netlify deploy log and 404 counts on `/referee/*` and `/matches/*`; the `meta-injection` function log (errors; a bot request still returns the meta); Supabase Auth logs (failed sign-ins, redirect errors, email delivery); the cron job runs daily (`cron.job_run_details`); the browser console for CSP report-only violations until step 14.
- **Rollback**: step 10 rollback for a frontend fault; backend faults are fixed forward.

### 17. Sign-off and release tag (OWNER-ONLY)

- **Owner**: owner.
- **Do**: fill in `cutover-signoff.md`, decide go or no-go, then tag the release commit on `master` (`vX.Y.Z`, pushed alone, never `--tags` in bulk).
- **Check**: every OWNER-ONLY step above is ticked with a date.
- **Rollback**: none.

## Not part of this deploy

- **Custom domain.** Decided 2026-12-09 (G2.4): no custom domain before v1; `https://gamegrid-volley.netlify.app` is the production URL during development. Printed QR codes (follow and referee) and the App Link association carry the host, so the domain is decided before any referee QR code is printed or handed to referees.
- **Deleting the old Supabase project.** A later owner step, after this runbook; the old project stays paused until then.
- **VolleyRef Firebase share stays.** The referee app's live score share (Firebase) stays until GameGrid replaces it (S86, Q-S86-2 answered 2026-12-08). This deploy does not touch the referee app or its Firebase project.
- **Legacy `/api/*` endpoints** are not ported (parity rows API-AUTH-*, Q-14). They disappear with the Astro site; nobody uses it (decision 0016).

## Done when

- [ ] Every OWNER-ONLY step above is ticked in `cutover-signoff.md` with a date.
- [ ] `supabase db diff --remote --schema public` prints nothing and the cron job shows `select public.transition_planned_leagues_to_started();` (step 3).
- [ ] The first deploy checks (step 11), the first `supabase-deploy.yml` run (step 12) and the production smoke (step 13) passed.

## Appendix: Dropped on 2026-12-09

Decision [0016](decisions/0016-greenfield-production-deploy.md): the Astro site and the hosted data are unused, so the cutover that preserved them is replaced by a first deploy. Removed from the previous runbook (G1 to G3 and steps 1 to 23, see git history of this file):

| Previous step | What it did | Why dropped |
|---|---|---|
| G3 | Record the last Astro deploy as the rollback target | No rollback to Astro |
| 1, 5 | Staging target and a staging rehearsal of the switch | No staging environment; only `prod` and `local` |
| 4 (hosted part) | Staging smoke, incl. a legacy account sign-in | Moved to the production smoke (step 13) without the legacy account: there are no legacy users |
| 6, 20 | Freeze window and admin communication | No users to freeze or inform; the `supabase-deploy.yml` gate is now the `production` Environment (step 6) |
| 7, 19 | `scripts/data_sanity.sql` counts before and after | No data to preserve |
| 8, 10 | Migration history before-state and repair of the 13 legacy versions | The database is recreated from zero; no legacy history exists afterwards |
| 9 | Schema diff against the delta list E1 to E9, cron gate on the legacy text, `/api/*` gate | No legacy schema; the `/api/*` question is closed by decision 0016 |
| 11 (most) | Scratch gate on a production dump, S86 read-through, nine-file dry run | A from-zero apply has no existing rows or legacy objects; the post-apply diff, cron and anon checks are kept in step 3 |
| 14 | Re-confirm no legacy caller on the day | Same as step 9 |
| 15 to 17 | DNS TTL, custom domain, DNS switch | The `netlify.app` URL is the production URL |
| 18 | Confirm the cutover is live | Merged into step 13 |
| 22 | Keep the Astro site deployable for 30 days | No rollback to Astro |
| Communication note | Text for league admins | No users |

The S89 delta migration stays in `supabase/migrations/` (applied migrations are never edited); on a from-zero database it is one of the 13 files and changes nothing (S89 Backtrack, 2026-12-09).
