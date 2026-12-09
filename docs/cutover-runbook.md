# Cutover runbook (S53)

The ordered steps for switching the public frontend of GameGrid from the legacy Astro app to the Flutter web build on Netlify, with the Supabase backend untouched except for the approved migrations. This file is the step list. The owner records the results in [`cutover-signoff.md`](cutover-signoff.md) (sections 2 to 6) and the open items in [`../hitl-todo.md`](../hitl-todo.md).

Sources: `specification/2026-12-06_1320-cutover-deploy-and-rollback.md` (S53), `specification/2026-12-09_1200-production-hardening-delta-migration.md` (S89, the production hardening delta), `specification/2026-12-06_1250-public-hosting-and-seo-decision.md` (S47, decision [0001](decisions/0001-public-pages-hosting-and-seo.md)), [0007](decisions/0007-security-gaps-closed-by-squashed-migrations.md) (squashed migrations), [0012](decisions/0012-hosting-netlify-and-env-secrets.md) (hosting), [0015](decisions/0015-referee-qr-v2-link-and-claim-token.md) (referee link), [`auth-redirect-urls.md`](auth-redirect-urls.md), [`parity-checklist.md`](parity-checklist.md), [`../scripts/data_sanity.sql`](../scripts/data_sanity.sql), [`../e2e/README.md`](../e2e/README.md).

## Owners and conventions

- **OWNER-ONLY**: a hosted-project, DNS, Netlify, GitHub-settings or Supabase-dashboard action. An agent never runs it and never runs anything against a hosted or production service. The owner runs these steps by hand.
- **Agent (local)**: a repo check that runs against the local Supabase stack or on the repo only. An agent may run these, and the owner may too.
- Placeholders in angle brackets are filled in by the owner and never committed: `<SITE_URL>` (the environment's public site URL), `<STAGING_SITE_URL>`, `<PROJECT_REF>`, `<READONLY_DATABASE_URL>`, `<KNOWN_MATCH_UUID>`, `<FREEZE_START>`, `<SWITCH_DATE>`, `<DEPLOY_REFERENCE>`, `<OUTSIDE_REPO>` (a directory outside the repository for schema dumps), `<SCRATCH_DB_URL>` (a throwaway local Postgres, never a hosted host).
- **CLI target**: the Supabase CLI is 'local by default' from 3.x (`supabase --version`). Every hosted command in this runbook passes `--remote` (the project from `supabase link`). `--linked` still works on CLI 3.x only, is deprecated and will be removed in v4; this runbook does not use it. Run `supabase --version` before the first hosted command and record the version in `cutover-signoff.md`.
- **Workflow target (N1)**: `.github/workflows/supabase-deploy.yml` ran `supabase db push` without `--remote`, so on CLI 3.x it targeted the local database, not the hosted project. The workflow now runs `supabase db push --remote` (changed 2026-12-09 on `dev`; never run on GitHub). Until it is on `master` and its first run is checked in the Supabase deploy log, its `workflow_run` trigger stays disabled (steps 6 and 20).
- Every step has: **Owner**, **Do**, **Check** (stop when it fails) and **Rollback**.

## Gates before the freeze

### G1. Repo and spec state (Agent, local)

- **Owner**: Agent (local) for the scripts; owner reads the result.
- **Do**: on `master`, run `scripts/check_parity.sh`, `scripts/check_specs.sh`, `scripts/check_policy_pages.sh`, `scripts/audit_claude_md.sh`, `scripts/loc_check.sh`, `flutter analyze`, `flutter test`. Run `mise run e2e` (or `scripts/run_e2e.sh`) against the local stack.
- **Check**: all green. `scripts/run_e2e.sh` runs only against `127.0.0.1`/`localhost` (it refuses other hosts). The S89 delta migration (`supabase/migrations/20260601000000_production_hardening_delta.sql`) is on `master`: steps 9 to 11 need it.
- **Rollback**: none; do not start the freeze until green.

### G2. Owner gates (OWNER-ONLY)

- **Owner**: owner.
- **Do**: decide and record in the S53 Open questions (or a decision file) the six items below. None of them is decided in the repo.
  1. Staging backend: the production Supabase project, or a separate integration project (`ENV_NAME=integration`).
  2. Production web deploy trigger: keep the current deploy on every `master` push (as `ci-cd.md` describes) or move it to `vX.Y.Z` tags and manual dispatch (see step 12).
  3. Freeze length: from `<FREEZE_START>` to the end of step 20.
  4. CSP enforcing date (step 21 names the trigger).
  5. Referee app and `/api/*`: the referee app does not call `externalLogin` or `MOBILE_API_KEY` (step 9).
  6. S89 delta: applied in the same session as steps 10 and 11, and only after the scratch gate of step 11.1 passed (default recommended in S89 Open questions 2).
- **Check**: the six answers are written down; the parity rows `unverified` for API-AUTH-EXTERNAL, Q-13 and RULE-SORT are still open until the owner decides them.
- **Rollback**: none.

### G3. Rollback target identified (OWNER-ONLY)

- **Owner**: owner.
- **Do**: in the Netlify UI of the legacy Astro site, note the ID and date of the last Astro production deploy. Write it into `cutover-signoff.md` section 5 (`[DEPLOY REFERENCE]`). Do not deploy or delete anything on that site.
- **Check**: the deploy still appears in the Astro site's deploy list and can be restored with "Publish deploy" (owner check, not run now).
- **Rollback**: none needed.

## Phase 1: preparation (before the freeze)

### 1. Staging target (OWNER-ONLY)

- **Owner**: owner.
- **Do**: create a staging target for the Flutter build (a separate Netlify site, or a deploy alias of the Flutter site). The staging build uses `SITE_URL=<STAGING_SITE_URL>` and `ENV_NAME` as decided in G2.1. Note: `build-web.yml` builds with one `SITE_URL` and one `ENV_NAME` (repository variables), so a staging build needs either a second variable set or a local build with `flutter build web --release --dart-define=...` and a manual deploy. Choose one and write it into `hitl-todo.md`.
- **Check**: `curl -sI https://<STAGING_SITE_URL>/` is 200 and `curl -s https://<STAGING_SITE_URL>/ | grep -c flutter_bootstrap.js` prints `1`.
- **Rollback**: delete or disable the staging target (no production effect).

### 2. Auth redirect URLs, staging and production (OWNER-ONLY, additive)

- **Owner**: owner.
- **Do**: in the hosted Supabase project, Authentication > URL Configuration, add the entries of [`auth-redirect-urls.md`](auth-redirect-urls.md) for the environment: `<STAGING_SITE_URL>/auth/callback`, `io.gamegrid.app://auth-callback`, `volleyref://auth-callback`, and for production `<SITE_URL>/auth/callback` with the same two mobile schemes. Check the Site URL. If the production `<SITE_URL>` is the same hostname the Astro site uses today (DNS switch only), the Site URL does not change.
- **Check**: the list matches `auth-redirect-urls.md` exactly. Nothing is removed. The legacy `<SITE_URL>/api/auth/callback` entries stay (see the rule in `auth-redirect-urls.md`).
- **Rollback**: none needed; the additions are harmless if the switch is rolled back. Do not remove entries before the DNS switch.

### 3. Email templates point to valid URLs (OWNER-ONLY)

- **Owner**: owner.
- **Do**: in Authentication > Email Templates, open "Confirm signup" and "Reset password". The links must use `{{ .ConfirmationURL }}` (or `{{ .SiteURL }}` plus the `/auth/callback` path). The legacy template text `{{ .SiteURL }}/api/auth/callback?type=signup` (and `?type=recovery`) in `docs/legacy/ops/SUPABASE_CONFIGURATION.md` must not survive. Send one sign-up and one reset email to a real inbox on staging.
- **Check**: the link host is the staging `SITE_URL`, the path is `/auth/callback`, and the page opens (Flutter web), not a 404 or a blank page. On a device, the mobile scheme opens the app.
- **Rollback**: restore the previous template text from the dashboard history (keep a copy before editing).

### 4. Staging smoke (Agent (local) then OWNER-ONLY)

- **Owner**: agent for the local run; owner for the hosted run.
- **Do**:
  1. Agent (local): `mise run db-start` then `mise run e2e` (or `scripts/run_e2e.sh`). It covers the S48 scenarios: full flow, 3 teams, delete league, change password, anonymous public and private match, other user's league.
  2. OWNER-ONLY: on GitHub, run the `E2E` workflow once through `workflow_dispatch` (`.github/workflows/e2e.yml`). It is the first run on GitHub; the result is recorded in the S48 Backtrack (already in `hitl-todo.md`).
  3. OWNER-ONLY: manual staging smoke on `<STAGING_SITE_URL>` with the staging backend:
     - sign up, confirm by the email link, sign in;
     - reset password from the email link, then sign in with the new password;
     - sign in with a legacy account and its old password, and see its leagues on `/dashboard` (`cutover-signoff.md` section 4);
     - create a league, add 4 teams, generate the schedule, enter one result, check the standings;
     - open `/matches/<KNOWN_MATCH_UUID>` in a private window (anonymous): a public match shows, a private match gives not found;
     - open `/policies/volleyref` and `/policies/volleyref/pl`;
     - open `/referee/<uuid>#t=<token>&v=2` without the app: the fallback page with the store buttons shows;
     - reload a deep link (for example `/dashboard`) and check the SPA fallback works;
     - delete a PLANNED league, change the password and check the old one fails.
- **Check**: every item passes. Any failure stops the switch; record it in S48 Backtrack or the hitl item.
- **Rollback**: none; staging only.

### 5. Staging rehearsal of the switch (OWNER-ONLY)

- **Owner**: owner.
- **Do**: run steps 12 to 19 once against the staging target and the staging backend (a dry run). The DNS part (steps 15 to 17) is replaced by the staging alias.
- **Check**: the rehearsal log is written in `cutover-signoff.md` (section 1, "Runbook rehearsed on staging"). Any step that could not be run is listed as an open item.
- **Rollback**: none; staging only.

## Phase 2: freeze and backend reconciliation

### 6. Freeze window starts (OWNER-ONLY)

- **Owner**: owner.
- **Do**: announce `<FREEZE_START>` to the league admins (see the communication note). No merges to `master` and no `Supabase deploy` runs until step 20 is done: step 12 merges `dev` into `master`, and the `workflow_run` trigger would fire on that green CI. Disable or gate the automatic `supabase-deploy.yml` run on `master` (its `workflow_run` trigger runs `supabase db push` after every green CI on `master`; see note N1). Record the `master` commit that will be deployed: `git rev-parse master`.
- **Check**: no `Supabase deploy` run is queued or in progress in the GitHub Actions tab. The recorded commit is the one that will be built.
- **Rollback**: announce the end of the freeze; re-enable the workflow trigger only after note N1 is fixed.

### 7. Data sanity before (OWNER-ONLY, read-only)

- **Owner**: owner, with a read-only role or connection.
- **Do**:

  ```bash
  psql "$READONLY_DATABASE_URL" -v ON_ERROR_STOP=1 -At -F '|' -f scripts/data_sanity.sql > before.txt
  ```

  Keep `before.txt` out of the repository. Copy the `summary` line into `cutover-signoff.md` section 3 ("Before").
- **Check**: the file exists and has a `summary` line. The script is read-only (`begin read only` and `rollback`).
- **Rollback**: none (read-only).

### 8. Migration history: before-state (OWNER-ONLY, read-only)

- **Owner**: owner.
- **Do**:

  ```bash
  supabase link --project-ref <PROJECT_REF>
  supabase migration list --remote
  ```

  `supabase link` only writes the local CLI link; it changes nothing in the database.
- **Check**: the remote column lists the 13 legacy versions (`20251010184255` to `20251116120000`) and nothing else. The local column lists the 13 files in `supabase/migrations/`: four baseline (`20260101000000`, `20260101000100`, `20260101000200`, `20260101000300`), the guard `20260101000400`, the S89 delta `20260601000000` and seven S86 files (`20261208120000` to `20261208150200`). Any other row stops the cutover.
- **Rollback**: none (read-only).

### 9. Schema diff and API gate (OWNER-ONLY, read-only)

- **Owner**: owner.
- **Do**:
  1. Schema diff against the hosted project (default output, no `-f`, so no migration file is written):

     ```bash
     supabase db diff --remote --schema public
     ```

     The diff compares a shadow database built from `supabase/migrations/` with the hosted project. **It is expected to be non-empty.** The squashed baseline differs from the legacy schema on purpose (decision 0007 and `docs/legacy/migration-squash-report.md`, "Behaviour changes"), and production still has the 13 legacy definitions. Step 10 does not change the schema (it writes only the history table). The S89 delta migration (`20260601000000_production_hardening_delta.sql`) is what makes the hosted schema equal the baseline in step 11.

     The owner compares the diff with the list below, item by item. Every difference must match one entry. **Any other line stops the cutover.** The list is the expected delta; it is not a reason to skip the diff.

     | Entry | Object (hosted side = legacy definition) | Squash report item | Expected change after S89 |
     |---|---|---|---|
     | E1 | view `league_standings` | 1 | option `security_invoker = true` added |
     | E2 | functions `generate_league_schedule`, `transition_league_status_safe` | 2 | SECURITY DEFINER becomes SECURITY INVOKER; `search_path` pinned; `generate_league_schedule` ignores `league_id` inside the JSON |
     | E3 | EXECUTE on all functions | 3 | revoked from PUBLIC and anon; `transition_planned_leagues_to_started()` only for `postgres` and `service_role`; RPCs for `authenticated` and `service_role` |
     | E4 | cron job `transition-planned-leagues-to-started` (row in `cron.job`, schema `cron`: **not visible in the `--schema public` diff**; checked by the cron query of step 9.2) | 3 | command text becomes `select public.transition_planned_leagues_to_started();` (name unchanged) |
     | E5 | RLS policies on `profiles`, `leagues`, `teams`, `matches` | 4, 5, 7 | policy set renamed and merged (one per action); no read of the archive user's private leagues; `matches` insert and update require both teams to belong to the match's league |
     | E6 | `handle_profile_deletion`, `handle_audit_fields` | 6 | `handle_profile_deletion` SECURITY DEFINER and reassigns `created_by`/`updated_by` to the archive user; the audit function body honours the transaction-local flag `app.archiving_profile` |
     | E7 | constraint `leagues_status_transition_valid`, index `idx_leagues_version` | 7 | present on the hosted project only; dropped by the delta |
     | E8 | `search_path` on every function | 8 | pinned on every function that lacks it, for example `anonymize_team`, `increment_league_version`, `validate_set_scores`, `update_league_status_from_matches`, the cron function and the lifecycle triggers |
     | E9 | objects of the pending files `20260101000400` and `20261208*` | - | not applied on production yet (new tables, columns, functions, triggers, policies); they disappear from the diff after step 11 |

     Not in the expected list, so any line about it stops the cutover: tables, columns, enums, constraints other than E7, indexes other than E7, triggers other than those named above, table grants, extensions, and the MVP audit mode of squash item 9 (kept as it is, so it must not show).
  2. **Cron gate (E4, read-only).** The schema diff above cannot show the cron job, because `cron.job` is in the `cron` schema and `--schema public` skips it. Run this read-only query with the owner's read-only role (`READONLY_DATABASE_URL`; the role must be allowed to read `cron.job`):

     ```bash
     psql "$READONLY_DATABASE_URL" -v ON_ERROR_STOP=1 -At -c "select jobname, btrim(regexp_replace(command, '\s+', ' ', 'g')) as command from cron.job where jobname = 'transition-planned-leagues-to-started';"
     ```

     Expected before the push (legacy text, from `docs/legacy/reference-code/sql/20251106130000_setup_league_status_cron.sql`; the whitespace is normalised by the query): `transition-planned-leagues-to-started|select transition_planned_leagues_to_started();`. Any other output (no row, another command, or the schema-qualified text already present) stops the cutover until the owner explains it.
  3. `/api/*` gate: the referee app does not call `externalLogin` or the Bearer path with `MOBILE_API_KEY` (parity row API-AUTH-EXTERNAL, S53 open question). The owner confirms this in writing (for example in `cutover-signoff.md` section 2 with a date). If the referee app does call them, stop: the Astro site stays until a replacement exists.
- **Check**: the diff contains only the entries E1 to E9, each matched to the list (E4 is matched by the cron query of item 2, not by the diff); the cron query prints the legacy line; the `/api/*` confirmation is written down. (The S18 open question on `created_by` and `updated_by` is answered by the E6 line of the diff.)
- **Rollback**: none (read-only). A stop here changes nothing.

### 10. Migration history reconciliation (OWNER-ONLY, writes the migration table)

- **Owner**: owner, after step 9 is green. Never run by an agent. Run step 10 and step 11 in the same session.
- **Do**: mark the 13 legacy versions as reverted, then the four baseline versions as applied.

  ```bash
  supabase migration repair --status reverted --remote 20251010184255 20251010184256 20251010184257 20251010184258 20251010190000 20251010200001 20251017191120 20251018120000 20251030145244 20251106120000 20251106130000 20251107091552 20251116120000

  supabase migration repair --status applied --remote 20260101000000 20260101000100 20260101000200 20260101000300
  ```

  After this step the history table says the baseline is applied, but the hosted schema still has the legacy definitions of E1 to E8 until step 11 pushes the S89 delta. That gap is why both steps run in one session. Do not stop between them unless the rollback below is run.

  If the installed CLI rejects `--remote`, stop: check `supabase migration repair --help`, record the CLI version and ask the owner. A connection URL, if the CLI needs one, goes into the owner's shell only (never printed, never committed, never in a command line that lands in the shell history).
- **Check**: `supabase migration list --remote` again. The four baseline versions and the 13 legacy versions are reconciled; the pending rows are exactly `20260101000400`, the S89 delta `20260601000000` and the seven `20261208*` files.
- **Rollback**: `supabase migration repair --status applied --remote <the 13 legacy versions>` and `--status reverted --remote 20260101000000 20260101000100 20260101000200 20260101000300` restore the previous history table. This changes only the CLI history table, not the schema. Do not run it without the owner's decision. If step 11 pushed nothing, this rollback leaves production exactly as it was.

### 11. Apply the pending migrations (OWNER-ONLY, writes the production schema)

- **Owner**: owner. Run in this order, which is the timestamp order the CLI uses.
  1. **Scratch gate (no hosted write).** Prove the delta on a copy of the production schema first:
     - Dump the hosted schema read-only, outside the repository: `supabase db dump --remote --schema public -f <OUTSIDE_REPO>/prod_schema.sql`.
     - Restore it into a fresh local database `<SCRATCH_DB_URL>` (the local stack from `supabase start` has the `auth` schema the baseline needs; never a hosted host). Then apply the pending files in order with `psql -v ON_ERROR_STOP=1 -f`: `20260101000400`, `20260601000000` (S89), and the seven `20261208*` files.
     - Schema check: `supabase db diff --from migrations --to <SCRATCH_DB_URL> --schema public` prints nothing.
     - pgTAP on the scratch copy: `supabase test db` targets only the local stack or `--remote`, so run the files in `supabase/tests/` with `pg_prove` against the scratch database (pgTAP must be installed there). All green.
     - Any failure stops here; production is not touched.
  2. **Read the S86 migrations once more before pushing.** S86 calls them additive; they drop and replace objects, so this is a read-through, not an assumption. Nothing in them destroys existing rows:
     - `20261208140000` adds columns to `matches` with defaults (`stats_status` defaults to `'none'`) and creates the new tables.
     - `20261208140100` drops two constraints and a not-null on `match_referee_invites`, a table created by `20261208140000` and empty on production. It also drops and recreates the trigger `trigger_guard_live_match` on `matches` (same name, wider event list); no row changes.
     - `20261208150000` and `20261208150100` contain `delete` statements on `match_live`, `match_referees` and `match_referee_claim_attempts`, but only inside the RPC bodies (`submit_match_result`, `abort_live_match`, `claim_match_referee`, and the housekeeping in `claim_match_referee`). They run when those RPCs are called, not during the migration.
     - `20261208120000` replaces the lifecycle function and updates no rows.

     The owner confirms this read-through in writing (S53 open question, `hitl-todo.md`).
  3. The pgTAP and RLS check runs on a fresh local stack built from the same files: `supabase db reset` then `supabase test db` (CI job `supabase.yml`). Do not run pgTAP against production (it writes test data inside transactions).
  4. Dry run:

     ```bash
     supabase db push --remote --dry-run
     ```

     The list must be exactly: `20260101000400_system_users_guard.sql`, `20260601000000_production_hardening_delta.sql` (S89), `20261208120000_lifecycle_edge_cases.sql`, `20261208130000_match_result_log.sql`, `20261208140000_referee_link_schema.sql`, `20261208140100_referee_link_schema_fixes.sql`, `20261208150000_referee_link_rpcs.sql`, `20261208150100_referee_link_fixes.sql`, `20261208150200_referee_link_fixes2.sql`.
  5. Push:

     ```bash
     supabase db push --remote
     ```

  6. Schema check after the push: `supabase db diff --remote --schema public` must print nothing (the hosted schema equals `supabase/migrations/`). This covers the `public` schema only. It does not cover the cron job, so the cron gate (E4) is the query below:

     ```bash
     psql "$READONLY_DATABASE_URL" -v ON_ERROR_STOP=1 -At -c "select jobname, btrim(regexp_replace(command, '\s+', ' ', 'g')) as command from cron.job where jobname = 'transition-planned-leagues-to-started';"
     ```

     Expected after the push: `transition-planned-leagues-to-started|select public.transition_planned_leagues_to_started();` (the baseline text of `supabase/migrations/20260101000300_cron.sql`, with the whitespace normalised). Anything else stops the cutover. The pgTAP check of the same command runs only on the scratch copy (step 11.1), never on production.
  7. Production RLS spot check, read-only, with the anon key only (`$SUPABASE_ANON_KEY` from the owner's shell, never printed):

     ```bash
     curl -s "<SUPABASE_URL>/rest/v1/leagues?select=id&is_public=eq.false" -H "apikey: $SUPABASE_ANON_KEY" -H "Authorization: Bearer $SUPABASE_ANON_KEY"
     ```

     Expected: `[]`. A private league must not be readable anonymously.
- **Check**: `supabase migration list --remote` shows every local file as applied; the schema check of item 6 prints nothing (public schema only); the cron query of item 6 prints the schema-qualified command (E4 gate); `scripts/data_sanity.sql` is run again later (step 20) and must still match.
- **Rollback**: there is no automatic down migration. A failed push stops the sequence; the owner decides the fix. Fix forward with a new timestamped migration, never by editing an applied one (`supabase/CLAUDE.md`). The delta has no down step: reverting a hardening change means a new migration. The frontend rollback (step 22) does not roll back the schema.

### 12. Production web deploy (OWNER-ONLY configuration, then CI)

- **Owner**: owner for the settings; CI does the build and deploy.
- **Do**:
  1. Netlify site for the Flutter build (new site, deploys come from Actions, no Git connection). Site environment variables: `SUPABASE_URL` and `SUPABASE_ANON_KEY` (anon key only) for the `meta-injection` edge function (`hitl-todo.md`, S68).
  2. GitHub: repository secrets `SUPABASE_URL`, `SUPABASE_ANON_KEY`, `NETLIFY_AUTH_TOKEN`, `NETLIFY_SITE_ID`; repository variables `SITE_URL=<SITE_URL>` and `ENV_NAME=prod`.
  3. Merge `dev` into `master` by PR (CI green). The `build-web.yml` job `build` produces the artifact and the `deploy` job runs `netlify-cli@17 deploy --dir=build/web --prod` on the `master` push. The workflow is reused as is; see the S53 Backtrack for why no `deploy-web.yml` was created.
- **Check**: the deploy log shows the production deploy and the edge function list of exactly one function, `meta-injection`. Continue with step 13 only after the checks pass.
- **Rollback**: `Publish deploy` on the Netlify site for the previous deploy ID, or revert the merge commit and redeploy. The Astro site is not touched.

### 13. Production checks on the Netlify URL, before DNS (OWNER-ONLY, read-only `curl`)

- **Owner**: owner. Use the Netlify production URL (`<NETLIFY_PROD_URL>`) until DNS is switched. Auth flows are not checked here: their redirect target is the final `<SITE_URL>`, which is not live yet (checked on staging in step 4).
- **Do** and **Check**:
  - Policy pages (S67): `curl -sI https://<NETLIFY_PROD_URL>/policies/volleyref` and `.../policies/volleyref/pl` return 200, and the body has the policy `<h1>`.
  - Match page (S68 and SPA): `curl -sI https://<NETLIFY_PROD_URL>/matches/<KNOWN_MATCH_UUID>` returns 200 and the body is the Flutter `index.html`. A bot gets the meta: `curl -sA facebookexternalhit https://<NETLIFY_PROD_URL>/matches/<KNOWN_MATCH_UUID> | grep -o '<title>[^<]*'` shows a title. Expected headers: `Cache-Control: public, max-age=300` and `Vary` contains `User-Agent` (`hitl-todo.md`, S68).
  - Referee fallback (S86 A3, decision 0015): `curl -sI https://<NETLIFY_PROD_URL>/referee/<KNOWN_MATCH_UUID>` returns 200 and `Referrer-Policy: no-referrer`. If two `Referrer-Policy` values are returned, stop: the merge of the `/*` and `/referee/*` header rules on Netlify is not verified (`hitl-todo.md`, S86 A3).
  - Association files: `curl -sI https://<NETLIFY_PROD_URL>/.well-known/assetlinks.json` and `.../.well-known/apple-app-site-association` return 200 with `Content-Type: application/json` and no redirect. The two files still contain the TODO placeholders until the owner fills them (`hitl-todo.md`, S86 A3).
  - Headers on `/`: `curl -sI https://<NETLIFY_PROD_URL>/` contains `X-Frame-Options: DENY`, `Referrer-Policy: strict-origin-when-cross-origin`, `Strict-Transport-Security`, and `Content-Security-Policy-Report-Only` (not the enforcing header yet).
  - Edge function: the deploy log lists exactly one function, `meta-injection` (S68 Backtrack 14).
  - Static redirects: `curl -sI https://<NETLIFY_PROD_URL>/some/unknown/path` returns 200 with `index.html` (SPA fallback), and `/policies/volleyref` is served from the static file, not from `index.html`.
- **Rollback**: the Netlify URL is not public; nothing to roll back. A failed check blocks step 14.

### 14. Gate: no legacy caller (OWNER-ONLY, see step 9)

- **Owner**: owner.
- **Do**: confirm the step 9 answer is still true on the day of the switch.
- **Check**: written confirmation dated the same day.
- **Rollback**: stop; keep the Astro site on DNS.

## Phase 3: DNS switch

### 15. Lower DNS TTL (OWNER-ONLY)

- **Owner**: owner, at least one old TTL before the switch.
- **Do**: lower the TTL of the record (or the alias) to 300 seconds at the DNS provider.
- **Check**: `dig +short <PROD_HOST> A` (or CNAME) shows the Astro target and the new TTL.
- **Rollback**: restore the previous TTL after the retention period.

### 16. Attach the production domain to the Netlify site (OWNER-ONLY)

- **Owner**: owner.
- **Do**: in Netlify, add `<PROD_HOST>` as a custom domain of the Flutter site. Netlify shows the record it needs. Do not change DNS yet.
- **Check**: Netlify shows the domain as "awaiting DNS". Netlify provisions the certificate after DNS.
- **Rollback**: remove the domain from the Flutter site. The Astro site keeps its domain.

### 17. Switch DNS or the host alias (OWNER-ONLY)

- **Owner**: owner.
- **Do**: point `<PROD_HOST>` to the Flutter site (the record from step 16). The hostname does not change, so the referee QR codes printed with `https://<SITE_URL>/referee/...` and the follow QR codes remain valid (S86 risk "host change at cutover"). Do not change the hostname.
- **Check**: `curl -sI https://<PROD_HOST>/` is 200 with a valid certificate; `curl -s https://<PROD_HOST>/ | grep -c flutter_bootstrap.js` prints `1`; the policy and match URLs from step 13 pass on `<PROD_HOST>`; one sign-in on the production build works (owner). The Flutter build is the one from step 12.
- **Rollback**: re-point the DNS record or the alias to the last Astro deployment (`<DEPLOY_REFERENCE>`, G3). No data rollback: the frontend switch changes no data and no schema. Keep the lowered TTL until the rollback is confirmed.

### 18. Confirm the cutover is live (OWNER-ONLY)

- **Owner**: owner.
- **Do**: from a private window, load `https://<PROD_HOST>/`, `/policies/volleyref`, `/matches/<KNOWN_MATCH_UUID>` (public and private cases), and sign in with a test account on the production backend (owner account, not an end-user account).
- **Check**: all pages load; sign-in works; no error page.
- **Rollback**: step 17 rollback.

### 19. Data sanity after (OWNER-ONLY, read-only)

- **Owner**: owner, same role and command as step 7.

  ```bash
  psql "$READONLY_DATABASE_URL" -v ON_ERROR_STOP=1 -At -F '|' -f scripts/data_sanity.sql > after.txt
  diff before.txt after.txt
  ```

  Copy the `summary` line into `cutover-signoff.md` section 3 ("After"). Check the `started_at` line too (S86; expected 0 before and after).
- **Check**: `diff` prints nothing. Any difference stops the cutover until the owner explains it.
- **Rollback**: if a difference is not explained, roll back the DNS (step 17). Data is not rolled back.

### 20. Freeze window ends (OWNER-ONLY)

- **Owner**: owner.
- **Do**: announce the end of the freeze. Re-enable the automatic `supabase-deploy.yml` trigger only if G2.2 keeps it, and only after note N1 (`--remote` in the workflow) is on `master` and its first log is checked.
- **Check**: `cutover-signoff.md` sections 2 and 3 are complete.
- **Rollback**: the freeze can be restarted before the end of the day.

## Phase 4: after the switch

### 21. CSP: from report-only to enforcing (OWNER-ONLY decision, then a repo change)

- **Owner**: owner decides the date. `netlify.toml` keeps `Content-Security-Policy-Report-Only` until then: the e2e smoke tests (S48) must pass on the production build first.
- **Do**: after the owner decides, a PR renames the key `Content-Security-Policy-Report-Only` to `Content-Security-Policy` in `netlify.toml`. The policy value stays. Before the PR, the owner checks the browser console of the production build for CSP violations (Flutter needs inline bootstrap, wasm and CanvasKit from gstatic). Replace `https://*.supabase.co` by the exact project host once known (TODO in `netlify.toml`).
- **Check**: the production build runs with no CSP violation on sign-in, the schedule, and the public match page.
- **Rollback**: revert the PR and redeploy `master`.

### 22. Old Astro site kept deployable for 30 days (OWNER-ONLY)

- **Owner**: owner.
- **Do**: keep the Astro Netlify site and its last deploy (`<DEPLOY_REFERENCE>`) until `<SWITCH_DATE>` + 30 days. Do not delete the site or its deploys. Its only route to users is the DNS record of step 17 (rollback), so it does not need traffic.
- **Check**: the deploy is still listed on the Astro site.
- **Rollback**: step 17 rollback, which requires the site to still exist.
- After 30 days (a later owner decision, not part of S53): remove the legacy `<SITE_URL>/api/auth/callback` entries from the Supabase allow-list (see `auth-redirect-urls.md`), then delete the Astro site.

### 23. Monitoring after the switch (OWNER-ONLY)

- **Owner**: owner, for the first 7 days.
- **Do and check**:
  - Netlify: deploy log of the production site, 404 counts on `/api/*` (legacy callers, expected to fall to zero), 404 counts on `/referee/*` and `/matches/*`.
  - Netlify edge function `meta-injection`: errors in the function log; a bot request still returns the meta.
  - Supabase Auth logs: failed sign-ins, redirect errors, email delivery (sign-up and reset).
  - `scripts/data_sanity.sql` run once more on day 1 and day 7: counts match `after.txt` unless league admins created rows (explain each change).
  - Browser console on the production build for CSP report-only violations (until step 21).
  - Admin reports: missing leagues, failed sign-ins, links that open a blank page.
- **Rollback**: step 17 if the errors are not fixable on the Flutter site within the owner's window.

## Not part of this cutover

- **VolleyRef Firebase share stays.** The referee app's live score share (Firebase) stays until GameGrid replaces it (decision from S86, Q-S86-2 answered 2026-12-08: "Firebase share stays until GameGrid is functional and replaces it"). The cutover does not touch the referee app or its Firebase project.
- **Supabase backend is not rolled back.** The frontend rollback (step 17) does not revert the migrations of steps 10 and 11. A rollback therefore leaves the migrated schema in place, so the rehearsal (step 5) must show that the Astro site's queries still work on it.
- **Legacy `/api/*` endpoints** are not ported (parity rows API-AUTH-*, Q-14). They are removed by the switch; no caller is expected (step 9).

## Communication note

Text for the league admins, to be sent by the owner (adapt the dates):

> From `<FREEZE_START>` to `<FREEZE_END>` the GameGrid site is being moved to its new version. Please do not change results or schedules during this window. The site address stays the same. If you use an e-mail link to confirm your account or reset your password that was sent before `<SWITCH_DATE>`, please request a new link from the sign-in page: the old links point to the previous version of the site.

Notes for the owner:

- Old e-mail links (`/api/auth/callback?...`) sent before the switch do not work on the Flutter site: the PKCE code is kept by the old app. Users request a new link. Reset links expire after one hour anyway.
- Printed QR codes (follow and referee) keep working: the hostname does not change.
- The VolleyRef referee app is not part of this announcement. Referees see no change until the owner announces the referee release.
- The `/policies/volleyref` URLs are the privacy policies in the VolleyRef store listings. They must not change in this switch.

## Done when

- [ ] Every OWNER-ONLY step above is ticked in `cutover-signoff.md` with a date and a name role.
- [ ] `diff before.txt after.txt` is empty (step 19).
- [ ] `supabase db diff --remote --schema public` prints nothing after step 11 (hosted schema equals `supabase/migrations/`), and the cron query of step 11.6 shows `select public.transition_planned_leagues_to_started();` (E4).
- [ ] Rollback target `<DEPLOY_REFERENCE>` is written and retained for 30 days (step 22).
