# S50 Parity checklist and data verification

**Status:** Draft | **Release:** v0.7.0 Parity hardening (e2e, polish, cutover) | **ID:** S50

**Depends on:** `2026-12-06_1255-e2e-smoke-web.md`, `2026-12-06_1300-rls-visibility-integration-tests.md`

## TLDR

A living checklist mapping every inventory id (SCR-*, TAB-*, DLG-*, API-*, RULE-*) to the spec/test that covers it and its status, plus a data-compatibility check on the real project (existing users can log in; existing leagues display; counts match). No data migration exists: the backend is unchanged.

## Goal

Make 'done' for the migration objective and auditable.

## Non-goals

- No new features.

## Legacy behaviour reference

See [`docs/legacy/behaviour-inventory.md`](../docs/legacy/behaviour-inventory.md) (search the ids below).

- The whole inventory.

## Files to create / change

| Path | Action | Purpose |
|---|---|---|
| `docs/parity-checklist.md` | create | table: inventory id | covered by spec | test file | status | notes |
| `scripts/data_sanity.sql` | create | read-only counts: leagues by status, teams, matches by status, orphaned rows |
| `docs/cutover-signoff.md` | create | owner sign-off template |

## Service API

None in this spec.

## Controller API

None in this spec.

## l10n keys

None new (reuse existing keys; no hardcoded strings).

## Acceptance criteria

- [x] Every inventory id appears once; rows with status 'deviation' link to an owner-approved decision (S08, S35, S47, Q-10, Q-11...). Checked by `scripts/check_parity.sh` (73 ids, once each); the deviation links are decision records, spec Backtracks or Q-ids that record an owner answer (see Backtrack, iteration 2 item 5).
- [ ] ~~A legacy account (password from the old app) signs in via the Flutter app on staging.~~ Dropped 2026-12-09 (Backtrack, decision 0016): no legacy users and no staging; replaced by the sign-up and sign-in of the production smoke (`docs/cutover-runbook.md` step 13).
- [ ] ~~Pre/post count script run against production (read-only) shows identical counts before and after the frontend switch.~~ Dropped 2026-12-09 (Backtrack, decision 0016): the hosted database is recreated from zero, so there is nothing to compare. The script was run against the local stack only and stays in the repo.
- [x] Open questions of all specs are resolved or explicitly deferred in the checklist (`docs/parity-checklist.md`, section 'Open questions (all specs)'). Owner items are listed there and in `docs/cutover-signoff.md`.

## Tests to write

- `(manual + script)`: checklist reviewed with the owner

## Backtrack

Recorded during implementation (S50, iteration 1, docs and SQL only; no `lib/`, `test/` or migration changes):
- **Extra file `scripts/check_parity.sh`** (not in the file table). Plain bash and grep. It checks that every inventory id appears once in `docs/parity-checklist.md`, that status values are valid, that `deviation` rows carry a link, that `done` rows name a test file, and that every test path mentioned in the checklist exists. Added to `CLAUDE.md` dev commands and to the `ci.yml` analyze job next to `check_specs.sh`.
- **Extra edits.** `CLAUDE.md` (project structure, dev commands), `hitl-todo.md` (four owner items: staging sign-in, before and after count, sign-off), `docs/parity-checklist.md` (the table, the extras table, the open-question table and a discrepancy list).
- **Inventory ids.** 73 ids: 22 screens, dialogs and tabs (`DLG-ADD-TEAM` and `DLG-EDIT-TEAM` are two ids), 12 rules (six `RULE-*` are bullets in section 4 of the inventory, so the script reads them too), 21 API ids, `DB-RLS`, and Q-01 to Q-17. The route table and the feature-flag table have no ids and are only referenced in notes.
- **`scripts/data_sanity.sql` shape.** Read-only (`begin read only ... rollback`), prints `section|item|count` lines and one `summary` line with counts and an md5 fingerprint. Emails are never printed, only counts. `matches.started_at` (S86) is read through `to_jsonb()` so the script also runs before that migration is applied to a database. Checked against the local stack only: two identical runs, no error.
- **Status of covering specs.** The checklist marks `done` only where the covering spec is `Done` in its file and a test file exists. S49 (Approved), S51, S52, S68 (Draft, code on dev), S86 (Approved) therefore give `partial` or a note, not `done`.
- **Owner-approved deviations.** Decision records 0003, 0005 and 0015, spec Backtracks S28, S83 and S16 (Backtrack 1), and the owner's answer in S15 Open questions are the links. Q-13 and RULE-SORT were removed from `deviation` in iteration 2 (see below). API-AUTH-EXTERNAL is `unverified` (no decision record for dropping `externalLogin`; the referee-app call is an S53 open question).
- **Discrepancy for the owner.** Resolved in iteration 2 as a text error: decision 0015 now says the follow QR stays on the owner's match page (S88 and the code), so it is no longer an owner question.
- **Iteration 2 (verifier findings, 2026-12-09; docs only).**
  1. Decision 0015 text corrected to the S88 rule (owner-only follow QR), a text error, not a product change. Checklist SCR-MATCH note, Discrepancies item 1, the S38 row of the open-question table and the hitl-todo sign-off item updated; the 0015 versus S88 question is removed everywhere.
  2. SCR-PROFILE moved from `done` to `deviation`. The change password redirect to `/login` is immediate, with no timer: S16 Backtrack 1 (owner accepted 2026-12-07). Link: that Backtrack.
  3. RULE-SORT and Q-13 moved from `deviation` to `unverified`: S38 is the only record, and no owner decision file exists. They are listed in `docs/cutover-signoff.md` section 2 and in a new owner item in `hitl-todo.md`.
  4. Counts after iteration 2 (checked by a one-liner over the table): done 37, partial 9, deviation 18, deferred 2, unverified 7, total 73. Summary table, cutover-signoff and this Backtrack agree.
  5. Acceptance bullet 1 stays ticked. Every one of the 18 `deviation` rows links an owner-approved record: 0003 (SCR-DASHBOARD, SCR-LEAGUE, TAB-TEAMS, TAB-SCHEDULE, RULE-LIFECYCLE, Q-01), 0005 (SCR-LOGIN, RULE-PW, Q-10, Q-11), 0015 (SCR-MATCH), S15 Open questions with the owner's 2026-12-07 answer (SCR-UPDATE-PW), S16 Backtrack 1 (SCR-PROFILE), S28 Backtrack with the owner decision of 2026-12-08 (DLG-DELETE-TEAM, API-TEAM-DELETE), S83 Backtrack with the owner decision of 2026-12-08 (RULE-DATES, API-SCHEDULE-GENERATE, Q-04).
- **Status of this spec.** Stays `Draft`: the staging sign-in and the production count runs are not done, so `Done` is not reached. The roadmap row is unchanged.
- **Greenfield first deploy (2026-12-09, docs only).** Owner decision [0016](../docs/decisions/0016-greenfield-production-deploy.md): the Astro site and the hosted data are unused, and the hosted database is recreated from zero. The two owner acceptance items (legacy account sign-in on staging, before/after counts with `scripts/data_sanity.sql`) are struck through, not deleted; their hitl-todo items are removed; `docs/cutover-signoff.md` drops the count table, the legacy sign-in section and the rollback section and now records the first deploy results. `scripts/data_sanity.sql` stays (a read-only count script, still usable locally); its CLAUDE.md line no longer says it runs against production before and after. Remaining for `Done`: the owner sign-off in `docs/cutover-signoff.md` and the owner answers on the `unverified` rows. The API-AUTH-LOGIN note now points to the production smoke. Later the same day the owner confirmed that VolleyRef does not call `externalLogin`, the Bearer path or `MOBILE_API_KEY`; API-AUTH-EXTERNAL moved from `unverified` to `deviation` (an owner-approved non-port linked to decision 0016, as the legend allows). Counts now: done 37, partial 9, deviation 19, deferred 2, unverified 6, total 73.

## Open questions

- Who signs off? Owner. Resolved in the checklist: the owner signs `docs/cutover-signoff.md` (sign-off itself still pending).

## Done when

- [ ] Acceptance criteria above all checked
- [ ] `flutter analyze` clean and `flutter test` green
- [ ] New strings present in both ARB files, `flutter gen-l10n` run, no hardcoded user-facing strings
- [ ] Relevant micro maps (`lib/**/AGENTS.md`) and `CLAUDE.md` updated if files/ownership changed
- [ ] Roadmap row status updated in `specification/roadmap.md`
- [ ] One PR for this spec only
