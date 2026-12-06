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

- [ ] Every inventory id appears once; rows with status 'deviation' link to an owner-approved decision (S08, S35, S47, Q-10, Q-11...).
- [ ] A legacy account (password from the old app) signs in via the Flutter app on staging.
- [ ] Pre/post count script run against production (read-only) shows identical counts before and after the frontend switch.
- [ ] Open questions of all specs are resolved or explicitly deferred in the checklist.

## Tests to write

- `(manual + script)`: checklist reviewed with the owner

## Open questions

- Who signs off? Owner.

## Done when

- [ ] Acceptance criteria above all checked
- [ ] `flutter analyze` clean and `flutter test` green
- [ ] New strings present in both ARB files, `flutter gen-l10n` run, no hardcoded user-facing strings
- [ ] Relevant micro maps (`lib/**/AGENTS.md`) and `CLAUDE.md` updated if files/ownership changed
- [ ] Roadmap row status updated in `specification/roadmap.md`
- [ ] One PR for this spec only
