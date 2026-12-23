# S135 Test environment: branch test, separate Netlify site and database, promotion flow

**Status:** Done | **Release:** v0.8.1 Teams core | **ID:** S135

**Depends on:** `2026-12-06_1320-cutover-deploy-and-rollback.md`

## TLDR

Owner request 2026-12-23, decision 0021. A third environment `test`: branch `test`, its own Netlify site and its own hosted Supabase project. Push to `test` deploys the web app to the test site and migrations plus Edge Functions to the test database after green CI. PR previews move from the production site to the test site. A manual workflow loads the demo data into the test database. From now on changes go `dev` -> `test` -> `master`, and CI refuses a PR to `master` that does not come from `test`, and a PR to `test` that does not come from `dev`.

## Goal

Hosted features (Auth e-mails, Edge Functions, the VolleyRef link; first S134) can be checked on a real environment before production, and no unmerged code touches production data.

## Non-goals

- Creating the Netlify site, the Supabase project, secrets and rulesets (owner steps, `hitl-todo.md`).
- An e-mail provider for the test project (Backlog, decision 0009); the test project uses the Supabase default mailer until then.
- A test build of the Android app; Android release builds stay on `vX.Y.Z` tags.
- E2E (`e2e.yml`) against the hosted test project.

## Legacy behaviour reference

None (infrastructure).

## Design

### Values

Production values stay where they are (repository secrets and variables, Environment `production`). Test values are separate:

| Name | Kind | Where | Used by |
|---|---|---|---|
| `TEST_SUPABASE_URL` | secret | repository | build-web (test pushes and PR previews) |
| `TEST_SUPABASE_ANON_KEY` | secret | repository | build-web |
| `TEST_NETLIFY_SITE_ID` | secret | repository | build-web deploy (test site) |
| `TEST_SITE_URL` | variable | repository | build-web |
| `SUPABASE_ACCESS_TOKEN`, `SUPABASE_PROJECT_REF`, `SUPABASE_DB_PASSWORD` | secrets | Environment `test` | supabase-deploy (test job); test project ref and password |
| `TEST_DB_URL` | secret | Environment `test` | test-demo-data (session pooler connection string of the test project) |
| `TEST_DEMO_PASSWORD` | secret | Environment `test` | test-demo-data |

`NETLIFY_AUTH_TOKEN` is shared (one Netlify account). `ENV_NAME` for test builds is the literal `integration` in the workflow (decision 0021), not a variable.

### Workflows

| File | Change |
|---|---|
| `ci.yml` | push branches `[dev, test, master]`. (The `branch-flow` job is NOT in `ci.yml`; see `branch-flow.yml` below.) |
| `branch-flow.yml` (new, Backtrack) | Workflow `Branch flow`, job `branch-flow`, check name `Branch flow / branch-flow`; PR types `opened, synchronize, reopened, edited` (`edited` so that a changed base re-runs it): base `master` requires head `test`, base `test` requires head `dev`, any other base passes. Fails with a message naming the allowed head. |
| `supabase.yml` | push branches `[dev, test, master]`. |
| `build-web.yml` | push branches `[test, master]`. The build picks values by target: push to `master` -> production values and `vars.ENV_NAME` (unchanged); push to `test` and pull requests -> `TEST_*` values and `ENV_NAME=integration`. Deploy: `master` -> production site `--prod` (unchanged); `test` -> test site `--prod`; PR -> test site preview `--alias pr-<number>` with the PR comment. The test target checks `TEST_NETLIFY_SITE_ID` (and `NETLIFY_AUTH_TOKEN`) and skips with a notice while unset or `TODO`; a PR preview never falls back to the production site. |
| `supabase-deploy.yml` | `workflow_run` branches `[master, test]`. Two jobs: `production` (head branch `master`, Environment `production`, unchanged steps) and `test` (head branch `test`, Environment `test`, same steps). `workflow_dispatch` gets a required choice input `target` (`test`, `production`); each job runs only for its target. Separate concurrency groups per target. |
| `test-demo-data.yml` (new) | `workflow_dispatch` only, input `confirm` that must equal `test`. Job in Environment `test`: skips with a notice while `TEST_DB_URL` or `TEST_DEMO_PASSWORD` is unset; installs `postgresql-client`; runs `psql "$TEST_DB_URL" -v ON_ERROR_STOP=1 -v demo_password="$TEST_DEMO_PASSWORD" -f supabase/demo_data.sql`. Never prints the URL or the password. |

### Demo data

`supabase/demo_data.sql` reads the password from the psql variable `demo_password` (`:'demo_password'`) instead of the literal. `scripts/demo_data.sh` passes `-v demo_password=devpassword123`, so the local behaviour and its printed accounts are unchanged. Header comments: local stack or the test project only, never production. The fixed ids and `on conflict do nothing` stay, so a re-run on test is idempotent.

### Docs

- `CLAUDE.md` Workflow Rules: branches `dev`, `test`, `master`; the promotion flow; `master` only from `test`; ruleset `protect-test` beside `protect-dev` and `protect-master`.
- `agent_docs/ci-cd.md`: three environments, the table above, the workflow rows, the release flow (`dev` -> `test` PR, check on test, `test` -> `master` PR, tag), manual steps for the test site, project, Environment `test` and ruleset.
- `agent_docs/environment-setup.md`: `integration` is the test environment.
- `docs/auth-redirect-urls.md`: a `test` row (Site URL `<TEST_SITE_URL>`, `<TEST_SITE_URL>/auth/callback`, preview pattern `https://pr-*--<test-site>.netlify.app/**`, the two mobile schemes).
- `docs/decisions/0021-...` (this decision) and its row in `docs/decisions/README.md`; a note in 0016 that 0021 amends it.
- `hitl-todo.md`: owner steps below.

## Files to create / change

| Path | Action |
|---|---|
| `.github/workflows/ci.yml` | change |
| `.github/workflows/supabase.yml` | change |
| `.github/workflows/build-web.yml` | change |
| `.github/workflows/supabase-deploy.yml` | change |
| `.github/workflows/test-demo-data.yml` | create |
| `supabase/demo_data.sql`, `scripts/demo_data.sh` | change |
| `CLAUDE.md`, `agent_docs/ci-cd.md`, `agent_docs/environment-setup.md`, `docs/auth-redirect-urls.md` | change |
| `docs/decisions/0021-test-environment-and-promotion-flow.md`, `docs/decisions/README.md`, `docs/decisions/0016-greenfield-production-deploy.md` | create / change |
| `hitl-todo.md`, `specification/roadmap.md`, `specification/dependency-graph.md` | change |

## Owner steps (hitl-todo.md)

1. Create the test Netlify site (no Git link, no builds; deploys from Actions only) and set its environment variables `SUPABASE_URL` and `SUPABASE_ANON_KEY` to the test project (S68 edge function).
2. Create the test Supabase project (EU region). Auth: Site URL and redirect URLs of the `test` row in `docs/auth-redirect-urls.md`.
3. Repository secrets `TEST_SUPABASE_URL`, `TEST_SUPABASE_ANON_KEY`, `TEST_NETLIFY_SITE_ID`; repository variable `TEST_SITE_URL`.
4. GitHub Environment `test`: no reviewers, deployment branches `master` and `test` (the automatic test job runs with ref `master`, see decision 0021);  secrets `SUPABASE_ACCESS_TOKEN`, `SUPABASE_PROJECT_REF`, `SUPABASE_DB_PASSWORD` (test project), `TEST_DB_URL`, `TEST_DEMO_PASSWORD`.
5. Create branch `test` from `dev` on GitHub and the ruleset `protect-test` (PR required, checks `CI / analyze`, `CI / test`, `CI / build-web`, `Branch flow / branch-flow`, no force push). Add `Branch flow / branch-flow` to `protect-master`.
6. First run: merge the `dev` -> `test` PR, check the test site, the test database (`supabase-deploy` test job), then run `test-demo-data.yml` once and sign in as `demo-owner@example.com`. Until this change reaches `master`, the automatic test deploy does not exist (a `workflow_run` trigger uses the workflow file of the default branch): run `supabase-deploy.yml` by hand with `target = test` from ref `test`, and dispatch `test-demo-data.yml` from ref `test` too (the Environment check uses that ref).

## Acceptance criteria

- [ ] A push to `test` builds with the `TEST_*` values and `ENV_NAME=integration`, deploys to the test site and, after green CI, pushes migrations and functions to the test project; production jobs do not run.
- [ ] A push to `master` behaves exactly as before.
- [ ] A PR preview builds with the test values and deploys only to the test site; with `TEST_NETLIFY_SITE_ID` unset it is skipped with a notice.
- [ ] `Branch flow / branch-flow` fails a PR to `master` from any branch but `test` and a PR to `test` from any branch but `dev`, and passes every other PR.
- [ ] `test-demo-data.yml` runs only by hand with `confirm=test`, only in Environment `test`, and never prints secrets.
- [x] `mise run db-demo` locally gives the same accounts and password as before.
- [x] No workflow references a production secret in a test job or a test secret in a production job.

## Tests to write

- No Dart tests (no app code changes). Checks: `actionlint` on the changed workflows when available (else a YAML parse), `mise run db-reset-demo` locally and a sign-in check with `devpassword123` in SQL (`crypt`), `scripts/check_specs.sh`, `scripts/audit_claude_md.sh`.

## Open questions

None (owner decisions 2026-12-23: ENV_NAME `integration`, automatic test DB deploy, previews on the test site, demo data on test).

## Done when

- [ ] Acceptance criteria above all checked (the hosted ones after the owner steps; repo side done 2026-12-23)
- [x] `flutter analyze` clean and `flutter test` green
- [x] Relevant `CLAUDE.md` maps updated
- [x] Roadmap row status updated in `specification/roadmap.md`
- [ ] One PR for this spec only

## Backtrack

- `build-web.yml` (Design, Values): the target values use `(cond && production) || (!cond && test) || ''` instead of `cond && production || test`. In the spec form an empty production secret or variable (for example `vars.ENV_NAME` or `secrets.SUPABASE_URL` unset) falls through to the test value, so a `master` build could silently use test values. With the form used, an empty production value gives an empty define (ConfigErrorPage), never a test value. The job also sets `IS_PROD` for the deploy steps.
- `build-web.yml` (deploy): the chosen site id (`NETLIFY_SITE_ID` or `TEST_NETLIFY_SITE_ID`) is built the same way in the job env, so a PR or test push never sees the production id. The "Check Netlify secrets" notice names the secret of the chosen target.
- `supabase-deploy.yml`: both jobs also require `github.event.workflow_run.event == 'push'`. Without it, a pull request whose source branch is named `master` or `test` (for example a PR from `test` to `master`) would run the deploy after its CI run succeeded, with the head sha of that PR. The push check keeps the deploy to the pushed branches.
- `supabase-deploy.yml` and `test-demo-data.yml`: the step names of the test job say "test" (for example "Link test project"), and the `test-demo-data.yml` psql step is named "Load demo data into the test project". Only wording, no behaviour change.
- `scripts/demo_data.sh`: the header comment says "Local only; the test project is loaded by test-demo-data.yml (S135)." The spec asked for the comment to say local only; this wording names the test workflow as well. The printed text is unchanged.
- Iteration 2 (verifier findings):
  - `branch-flow` moved out of `ci.yml` into `.github/workflows/branch-flow.yml` (workflow `Branch flow`, job `branch-flow`, PR types `opened, synchronize, reopened, edited`, `permissions: contents: read`, concurrency `branch-flow-<pr number>` with cancel-in-progress). Reason: the default `pull_request` types miss `edited`, so a PR whose base is changed (for example `dev` -> `master`) kept a stale green check. Required check name is now `Branch flow / branch-flow` (was `CI / branch-flow`); everywhere in the docs, Owner steps 5 and the acceptance criterion. `ci.yml` has no `branch-flow` job and no `edited` type. The Files table lacks `branch-flow.yml`; it is listed here.
  - Environment `test`: deployment branches are `master` and `test`, not `test` only. The automatic test job in `supabase-deploy.yml` (`workflow_run`) runs with the default branch as its ref, so a `test`-only rule rejects it. The job's `if` still limits the automatic deploy to a `test` push. Changed in Design (Owner step 4), decision 0021, `agent_docs/ci-cd.md`, `hitl-todo.md`.
  - Until this change reaches `master` the automatic test deploy does not run (the `workflow_run` trigger uses the default branch's workflow file). The first test deploy is a manual `supabase-deploy.yml` dispatch with `target = test` from ref `test`, and `test-demo-data.yml` is dispatched from ref `test`. Recorded in Owner step 6, `agent_docs/ci-cd.md` (Manual steps 2b and Release flow) and `hitl-todo.md` step 6.
  - Files not in the Files table (docs with stale environment counts, found by the verifier): `README.md` (dev logins: the demo accounts also exist in the test project, password of the test project), `docs/cutover-runbook.md` (line 3, "Only two environments exist" replaced by a pointer to 0021), `supabase/CLAUDE.md` (the `demo_data.sql` entry: also run by `test-demo-data.yml` on the test project, not production). `supabase/CLAUDE.md` line 49 had no environment count; the stale line was line 51.

Owner decisions after implementation (2026-12-23):

- The GitHub Environment is named `integration` (created by the owner), not `test`: `environment: integration` in the `test` job of `supabase-deploy.yml` and in `test-demo-data.yml`; `agent_docs/ci-cd.md`, `hitl-todo.md` and decision 0021 say Environment `integration`. The design text above keeps "Environment `test`"; read it as `integration`. Job ids, the branch, the dispatch target and the `confirm` value stay `test`.
- An interim one-database mode (test site on the production project) was recorded and withdrawn the same day: the owner created the test Supabase project, so the design above applies unchanged.
- Test database deploy on push (owner, 2026-12-23, after the first `test` deploy): the `test` job of `supabase-deploy.yml` runs on `push` to `test` instead of `workflow_run` after CI. Code reaches `test` only through a PR from `dev` with green checks (ruleset `protect-test`), so the second CI wait added nothing, and `workflow_run` uses the workflow file of the default branch, which delayed the automatic test deploy until the change reached `master`. Environment `integration` needs only the branch `test`; the earlier notes about `master` on that Environment and about a manual first deploy are superseded. Production keeps `workflow_run` on `master`.
- Found on the first run (2026-12-23): `workflow_dispatch` is offered only for workflow files on the default branch, so `test-demo-data.yml` (and the manual `target = test` run of `supabase-deploy.yml`) returned 404 until S135 reaches `master`. The push-triggered test deploy is not affected (it ran and applied every migration). Until the release the owner loads the demo data with `psql` from their own terminal; recorded in `agent_docs/ci-cd.md` and `hitl-todo.md`.
