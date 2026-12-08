# S70 Match result audit log (trigger)

**Status:** Done | **Release:** v0.5.0 Results & Standings | **ID:** S70

**Depends on:** -

## TLDR

Decision Q-05 requires every result overwrite to be recorded. The existing audit trigger `handle_audit_fields` is attached only to `profiles` and `leagues`; `matches` has no audit columns. This spec adds an append-only table `match_result_log` and an AFTER UPDATE trigger on `matches` that records who and when whenever `status`, `home_score`, `away_score` or `set_scores` change, with the old and new values and a kind (`entered` for the first result, `overwritten` afterwards).

## Goal

Overwrites are never silent, in parity mode (S35) and later in one-time mode (S69).

## Non-goals

- No UI to read the log (Backlog).
- Does not block overwrites (S69 does).
- No audit of teams or other tables.

## Legacy behaviour reference

See [`docs/legacy/behaviour-inventory.md`](../docs/legacy/behaviour-inventory.md) (search the ids below).

- API-MATCH-PATCH, Q-05; squash report (audit trigger covers only profiles/leagues).

## Files to create / change

| Path | Action | Purpose |
|---|---|---|
| `supabase/migrations/<ts>_match_result_log.sql` | create | table `match_result_log(id, match_id fk cascade, league_id, kind, changed_by, changed_at, old_*, new_*)`, SECURITY DEFINER trigger function with pinned `search_path`, RLS: league owner may select, nobody may insert/update/delete directly |
| `supabase/tests/match_result_log.test.sql` | create | pgTAP |

## Service API

None in this spec.

## Controller API

None in this spec.

## l10n keys

None new (reuse existing keys; no hardcoded strings).

## Acceptance criteria

- [x] First result on a match writes one row of kind `entered` with `changed_by = auth.uid()`.
- [x] Updating the result of a FINISHED match writes a row of kind `overwritten` with old and new scores.
- [x] Updates that do not change result columns write nothing.
- [x] Clients cannot insert, update or delete log rows; a non-owner cannot read them; deleting a match removes its log (cascade).

## Tests to write

- `supabase/tests/match_result_log.test.sql`

## Open questions

None. Decided 2026-12-06 (Q-05 option b, step 1): record every overwrite.

## Done when

- [x] Acceptance criteria above all checked
- [x] `flutter analyze` clean and `flutter test` green (N/A, backend only; full suite run unaffected)
- [x] New strings present in both ARB files, `flutter gen-l10n` run, no hardcoded user-facing strings
- [x] Relevant micro maps (`lib/**/AGENTS.md`) and `CLAUDE.md` updated if files/ownership changed
- [x] Roadmap row status updated in `specification/roadmap.md`
- [ ] One PR for this spec only

## Backtrack

Recorded during implementation (migration `20261208130000_match_result_log.sql`, test `supabase/tests/match_result_log.test.sql`):

- Columns added beyond the file table: `old_status` / `new_status` (the spec lists the result columns and status changes, so the status is logged too), `changed_at` is `timestamptz default now()`, `changed_by` is nullable (system writes have no `auth.uid()`), and `new_status` is not null.
- `changed_by` references `auth.users(id) on delete set null`, not a plain FK, so deleting an account is not blocked by its audit rows.
- `league_id` references `leagues(id) on delete cascade` (the spec names the match FK only). Deleting a league then removes its log rows directly, not only through the matches.
- Indexes on `match_id` and `league_id` (repo convention: index the FKs).
- Kind rule: `entered` when both previous scores were null, or the match becomes FINISHED for the first time; otherwise `overwritten`. A `set_scores` write on a match without scores is therefore logged as `entered`.
- Revoke is table-level (`revoke all ... from anon, authenticated`, then `grant select to authenticated`), plus the trigger function is revoked from public, anon and authenticated, as the baseline does for other functions.
- The log is append-only for clients only; no trigger blocks service_role updates or deletes.
- Test count: 25 assertions (`plan(25)`); the match and league cascade checks run as a privileged role after `reset role`.

