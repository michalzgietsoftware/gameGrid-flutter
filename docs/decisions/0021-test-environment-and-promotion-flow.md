# 0021 Test environment and the dev -> test -> master promotion flow

**Date:** 2026-12-23 | **Decided by:** owner | **Specs:** S135 | **Amends:** [0016](0016-greenfield-production-deploy.md) (only `local` and `prod` exist)

## Context

Decision 0016 kept two environments, `local` and `prod`. S134 (account deletion Edge Function, `client=volleyref` through the Auth e-mails) cannot be checked on the local stack alone: it needs hosted Auth e-mails, a real Edge Function deploy and a reachable URL for the VolleyRef app. Until now PR previews deployed to the production Netlify site and used the production database, so unmerged code could write production data.

## Decision

- **A third environment `test`.** A separate Netlify site (the test site) and a separate hosted Supabase project (the test project, EU region like production). Nothing is shared with production: other URL, anon key, project ref, database password, Netlify site id.
- **`ENV_NAME=integration`** for test builds (owner, 2026-12-23). The value already exists in `AppEnv` and turns every feature flag on, like `prod`; no app code changes.
- **Branch `test`.** Promotion flow: feature branch -> PR to `dev` -> PR `dev` -> `test` -> PR `test` -> `master`. `master` receives PRs only from `test`, `test` only from `dev`. A CI check enforces the head branch of these PRs.
- **Deploys.**
  - push to `master`: production site and production database, as today (production database behind the `production` Environment with required reviewers).
  - push to `test`: test site (`--prod` on the test site) and the test database, automatically after green CI (owner, 2026-12-23); Environment `test` without reviewers, deployment branches `master` and `test` (a `workflow_run` job runs with the default branch as ref, so `master` must be allowed; the job's `if` still limits the automatic deploy to a `test` push).
  - pull requests: previews on the **test** site with the test database (owner, 2026-12-23). No preview ever uses production values. While the test values are unset, previews are skipped with a notice.
- **Demo data on test.** A manual workflow loads `supabase/demo_data.sql` into the test project (owner, 2026-12-23). The demo password comes from a secret of the `test` Environment, never the local `devpassword123`. The demo data never goes to production.
- Release tags (`vX.Y.Z` on `master`, `-dev` tags) are unchanged.

## Interim: one shared database (owner, 2026-12-23)

Until the owner creates the test Supabase project, the test environment has its own Netlify site but uses the **production** Supabase project. The workflows do not change; only the values do:

- `TEST_SUPABASE_URL`, `TEST_SUPABASE_ANON_KEY` and the test site's `SUPABASE_URL` / `SUPABASE_ANON_KEY` hold the production project's URL and anon key.
- Environment `test` holds **no** Supabase secrets (`SUPABASE_ACCESS_TOKEN`, `SUPABASE_PROJECT_REF`, `SUPABASE_DB_PASSWORD`, `TEST_DB_URL`, `TEST_DEMO_PASSWORD`), so the `test` job of `supabase-deploy.yml` and `test-demo-data.yml` skip with a notice. Demo accounts with a known password never reach production.
- Database changes (migrations, Edge Functions) are deployed to production by hand (`supabase-deploy.yml`, `target = production`, owner approval) when a change is promoted to `test`, not only at `master`.
- Every migration in that window must work with the app version on `master` (expand only: add tables, columns, functions; no drop, rename or changed meaning until the app that needs it is on `master`).
- The test site and the PR previews write production data. Tests use dedicated test accounts, never real users' accounts (account deletion, S134, cannot be undone).
- The production Auth allow-list also gets the test site entries (`docs/auth-redirect-urls.md`, interim note).

The interim mode ends when the owner sets the test project's values (S135 owner steps); nothing in the repository changes then.

## Reasoning

- A hosted copy of production is the only place where Auth e-mails, Edge Functions, Netlify edge functions and the referee app link can be checked together before a release.
- Previews on the test site close the gap where unmerged code ran against production data.
- `integration` avoids a code change for a name that only shows in the footer.

## Consequences

- Owner steps (accounts, secrets, rulesets, Auth settings) in `hitl-todo.md` under S135.
- `CLAUDE.md` workflow rules, `agent_docs/ci-cd.md`, `agent_docs/environment-setup.md` and `docs/auth-redirect-urls.md` describe three environments.
- Every test project secret is separate from production; a production value in a test secret is a mistake to fix at once.
