# Cutover sign-off (template)

Owner sign-off for the switch of the public frontend from the legacy Astro app to the Flutter web app (roadmap v0.7.0, specs S50 and S53). This file is a template: the owner fills in the boxes, dates and names. Do not add real names, emails or account data to this file; use the role placeholders.

Sources: [`parity-checklist.md`](parity-checklist.md) (inventory ids, status), [`../scripts/data_sanity.sql`](../scripts/data_sanity.sql) (counts), [`../specification/roadmap.md`](../specification/roadmap.md) (v0.7.0 exit criteria), `specification/2026-12-06_1305-parity-checklist-and-data-verification.md` (S50), `specification/2026-12-06_1320-cutover-deploy-and-rollback.md` (S53).

## 1. Roadmap v0.7.0 exit criteria

- [ ] E2E smoke tests green on the production build (S48, currently Draft).
- [ ] RLS and visibility integration tests green (S49, currently Approved).
- [ ] Every inventory id covered in `docs/parity-checklist.md` (`scripts/check_parity.sh` prints OK).
- [ ] Runbook rehearsed on staging (S53: freeze window, staging deploy, smoke, redirect URLs, DNS, sanity script).
- [ ] DNS (or host alias) switched to the Flutter web build.
- [ ] Rollback available for 30 days (S53 rollback: re-point DNS or the alias to the last Astro deployment).
- [ ] Policy URLs verified: `/policies/volleyref` and `/policies/volleyref/pl` (S67, S53).
- [ ] Edge function `meta-injection` live (S68; `hitl-todo.md` lists the checks).
- [ ] Supabase migration history repaired on the hosted project (S53, S72).
- [ ] Zero open `Q-*` items without an owner decision (see the open-question list in `parity-checklist.md`).

## 2. S50 gates

- [ ] Owner has read `docs/parity-checklist.md`, including the 18 `deviation` rows, and accepts them.
- [ ] Owner has checked the `unverified` rows (7): API-AUTH-LOGIN, API-AUTH-REGISTER, SCR-REGISTER, API-AUTH-EXTERNAL, Q-14, RULE-SORT and Q-13 (the last two: plain lowercase name tie-break in the standings, S38 only, no decision record yet).
- [ ] Legacy account signs in through the Flutter app on staging (section 4). Not ticked until done.
- [ ] Production read-only count run BEFORE the switch (section 3, "Before").
- [ ] Production read-only count run AFTER the switch (section 3, "After").
- [ ] Before and after outputs are identical (section 3, "Equal?").

## 3. Count comparison

Run `scripts/data_sanity.sql` read-only against production, before and after the switch:

```bash
psql "$READONLY_DATABASE_URL" -v ON_ERROR_STOP=1 -At -F '|' -f scripts/data_sanity.sql > before.txt
psql "$READONLY_DATABASE_URL" -v ON_ERROR_STOP=1 -At -F '|' -f scripts/data_sanity.sql > after.txt
diff before.txt after.txt
```

Use a read-only role or connection. The script writes nothing. Keep the two files out of the repository (they contain counts for the production database).

| Item (from the `summary` line) | Before (date, UTC time) | After (date, UTC time) | Equal? |
|---|---|---|---|
| leagues | `____` | `____` | [ ] |
| public | `____` | `____` | [ ] |
| archived | `____` | `____` | [ ] |
| teams | `____` | `____` | [ ] |
| matches | `____` | `____` | [ ] |
| finished | `____` | `____` | [ ] |
| scheduled | `____` | `____` | [ ] |
| started (S86 `started_at`) | `____` | `____` | [ ] |
| orphans (sum of the orphan lines) | `____` | `____` | [ ] |
| duplicate email groups | `____` | `____` | [ ] |
| fingerprint (md5 of detail lines) | `____` | `____` | [ ] |

Expected: every row equal. Any difference stops the switch until the owner has explained it.

## 4. Legacy account sign-in on staging

Goal: an account created in the legacy app, with its old password, signs in through the Flutter app on the staging build. No password is written down anywhere.

- [ ] Staging URL used: `____` (the `SITE_URL` of the staging build).
- [ ] Legacy test account: role `[LEGACY ACCOUNT, owner-provided]`, created before the switch.
- [ ] Sign-in with the old password succeeds on the Flutter web build (`/login`). Result: `____`
- [ ] The same account sees its own leagues on `/dashboard` (count matches the production read-only count for that user, owner check). Result: `____`
- [ ] Sign-in works on one mobile target, if mobile is in scope for the cutover. Result: `____`
- Date of check: `[YYYY-MM-DD]`. Checked by: `[OWNER ROLE]`.

## 5. Rollback

Rollback is a DNS or host-alias change back to the last Astro deployment, which stays deployable for 30 days (S53 acceptance). No data rollback is needed: the backend schema and data are not changed by the frontend switch. The runbook with the exact steps is [`cutover-runbook.md`](cutover-runbook.md) (S53, step 17 is the DNS switch, step 22 the 30-day retention). Do not switch without that runbook and a staging rehearsal.

- [ ] Rollback steps read and understood by the owner.
- [ ] Last Astro deployment identified and kept deployable: `[DEPLOY REFERENCE]`.

## 6. Decision and sign-off

Decision: [ ] go   [ ] no-go   [ ] go with the open items listed here: `____`

| Role | Name | Date | Signature or confirmation |
|---|---|---|---|
| Owner | `[OWNER NAME]` | `[YYYY-MM-DD]` | `____` |
| Engineer who ran the checks | `[ENGINEER NAME]` | `[YYYY-MM-DD]` | `____` |
