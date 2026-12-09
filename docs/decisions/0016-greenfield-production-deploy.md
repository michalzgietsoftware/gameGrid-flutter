# 0016 Greenfield production deploy: existing Netlify site, recreated database

**Date:** 2026-12-09 | **Decided by:** owner | **Specs:** S53, S50, S89

## Decision

- The legacy Astro frontend is not used by anyone and is wiped. The Flutter web build is deployed to the same Netlify site, `https://gamegrid-volley.netlify.app`, overwriting it. That URL is the production URL (GitHub repository variables `SITE_URL=https://gamegrid-volley.netlify.app` and `ENV_NAME=prod`, set 2026-12-09). A custom domain is a later, optional step.
- The hosted Supabase database is also unused. It is recreated from zero from `supabase/migrations/`, after an explicit owner-only confirmation that it holds nothing needed. How (a new project or `supabase db reset --remote --no-seed`) is an owner choice in the runbook.
- Only two environments exist for now: `prod` (hosted) and `local`. There is no staging or integration environment.

## Reasoning

Owner answers (2026-12-09): the Astro site has no users, and "Baza też jest nieużywana" (the database is unused too). Preserving a system and data that nobody uses cost more steps and risk (migration history repair, a legacy-to-baseline delta on a real dump, DNS switch, rollback window) than it protected.

## Consequences

- `docs/cutover-runbook.md` is a first production deploy runbook. Dropped: rollback to Astro and its 30-day retention, DNS TTL and custom domain switch, freeze window and admin communication, legacy account sign-in on staging, before/after counts with `scripts/data_sanity.sql`, the production schema dump and the S89 scratch gate on it, the repair of the 13 legacy migration versions, and the staging dry run. The list is in the runbook appendix "Dropped on 2026-12-09".
- Kept: hosted Auth settings (site URL, redirect allow-list, email templates), applying all migrations to the hosted project, the Netlify takeover of the existing site (unlink the Astro Git repository and builds, clear old variables, set the edge function variables), secrets, the `production` GitHub Environment, the first `supabase-deploy.yml` and `e2e.yml` runs, the first deploy checks, the CSP decision, the S86 referee link follow-ups and the sign-off.
- The S89 migration `20260601000000_production_hardening_delta.sql` stays (applied migrations are never edited); its production purpose no longer applies and its owner items are closed (S89 Backtrack). Decision 0007 ("No hardening migration specs remain") holds for production again, because production is built from the repository.
- The legacy `/api/*` endpoints, including `externalLogin`, go away with the Astro site; the S53 question whether the referee app calls them is closed.
- The `ENV_NAME` value `integration` stays valid in the app code, but no environment uses it.
- Printed QR codes and App Links carry the host, so a custom domain is decided before QR codes are printed or given to referees.
