# S70 Match result audit log (trigger)

**Status:** Draft | **Release:** v0.5.0 Results & Standings | **ID:** S70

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

- [ ] First result on a match writes one row of kind `entered` with `changed_by = auth.uid()`.
- [ ] Updating the result of a FINISHED match writes a row of kind `overwritten` with old and new scores.
- [ ] Updates that do not change result columns write nothing.
- [ ] Clients cannot insert, update or delete log rows; a non-owner cannot read them; deleting a match removes its log (cascade).

## Tests to write

- `supabase/tests/match_result_log.test.sql`

## Open questions

None. Decided 2026-12-06 (Q-05 option b, step 1): record every overwrite.

## Done when

- [ ] Acceptance criteria above all checked
- [ ] `flutter analyze` clean and `flutter test` green
- [ ] New strings present in both ARB files, `flutter gen-l10n` run, no hardcoded user-facing strings
- [ ] Relevant micro maps (`lib/**/AGENTS.md`) and `CLAUDE.md` updated if files/ownership changed
- [ ] Roadmap row status updated in `specification/roadmap.md`
- [ ] One PR for this spec only
