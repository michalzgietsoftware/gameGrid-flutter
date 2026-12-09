# Cutover sign-off (template)

Owner sign-off for the first production deploy of the Flutter web app on `https://gamegrid-volley.netlify.app` with a hosted database recreated from zero (roadmap v0.7.0, specs S50 and S53, decision [0016](decisions/0016-greenfield-production-deploy.md)). This file is a template: the owner fills in the boxes, dates and names. Do not add real names, emails or account data to this file; use the role placeholders.

Sources: [`cutover-runbook.md`](cutover-runbook.md) (steps), [`parity-checklist.md`](parity-checklist.md) (inventory ids, status), [`../specification/roadmap.md`](../specification/roadmap.md) (v0.7.0 exit criteria), `specification/2026-12-06_1305-parity-checklist-and-data-verification.md` (S50), `specification/2026-12-06_1320-cutover-deploy-and-rollback.md` (S53).

Changed on 2026-12-09 (decision 0016): the before/after count comparison, the legacy account sign-in on staging and the Astro rollback reference were removed, because the Astro site and the hosted data are unused and nothing is preserved.

## 1. Roadmap v0.7.0 exit criteria

- [ ] E2E smoke tests green (S48: first `e2e.yml` run on GitHub, runbook step 9) and the production smoke passed (runbook step 13).
- [ ] RLS and visibility integration tests green (S49).
- [ ] Every inventory id covered in `docs/parity-checklist.md` (`scripts/check_parity.sh` prints OK).
- [ ] Hosted database recreated from `supabase/migrations/`: `supabase migration list --remote` lists the 13 local versions, `supabase db diff --remote --schema public` prints nothing, the cron job shows the schema-qualified command (runbook step 3).
- [ ] Flutter web build live on `https://gamegrid-volley.netlify.app`; the old Astro Git link and build settings removed (runbook steps 7, 10, 11).
- [ ] Policy URLs verified: `/policies/volleyref` and `/policies/volleyref/pl` (S67).
- [ ] Edge function `meta-injection` live (S68; runbook steps 11 and 13).
- [ ] Zero open `Q-*` items without an owner decision (see the open-question list in `parity-checklist.md`).

## 2. Owner gates

- [ ] Hosted database holds nothing needed, confirmed before the reset (runbook step 1). Date: `[YYYY-MM-DD]`. Statement: "the hosted database holds nothing I need".
- [ ] Recreate method used (runbook G2.1, step 2): `[ ] A new project   [ ] B db reset --remote --no-seed`. Supabase CLI version: `____`.
- [ ] Owner has read `docs/parity-checklist.md`, including the 18 `deviation` rows, and accepts them.
- [ ] Owner has checked the `unverified` rows (7): API-AUTH-LOGIN, API-AUTH-REGISTER, SCR-REGISTER, API-AUTH-EXTERNAL, Q-14, RULE-SORT and Q-13 (the last two: plain lowercase name tie-break in the standings, S38 only, no decision record yet). API-AUTH-EXTERNAL and Q-14: the Astro `/api/*` endpoints go away with the site (decision 0016).

## 3. First deploy results

| Runbook step | Result | Date |
|---|---|---|
| 3. Recreated database verified (migration list, diff, cron, users, anon `[]`) | `____` | `[YYYY-MM-DD]` |
| 4, 5. Auth URL list and email templates | `____` | `[YYYY-MM-DD]` |
| 7. Netlify site: Git unlinked, old variables removed, edge variables set | `____` | `[YYYY-MM-DD]` |
| 9. First `e2e.yml` run on GitHub | `____` | `[YYYY-MM-DD]` |
| 11. First deploy checks (`curl`) | `____` | `[YYYY-MM-DD]` |
| 12. First `supabase-deploy.yml` run (N1) | `____` | `[YYYY-MM-DD]` |
| 13. Production smoke (sign-up and reset emails, league flow, public match, bot meta, referee fallback) | `____` | `[YYYY-MM-DD]` |

## 4. Decision and sign-off

Decision: [ ] go   [ ] no-go   [ ] go with the open items listed here: `____`

| Role | Name | Date | Signature or confirmation |
|---|---|---|---|
| Owner | `[OWNER NAME]` | `[YYYY-MM-DD]` | `____` |
| Engineer who ran the checks | `[ENGINEER NAME]` | `[YYYY-MM-DD]` | `____` |
