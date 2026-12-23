# S75 RPC my_assigned_matches for the referee app

**Status:** Done | **Release:** v0.9.0 Referee integration | **ID:** S75

**Depends on:** `2026-12-06_1410-match-referee-assignment-schema.md`, `2026-12-06_1420-referee-result-submission.md`

## TLDR

Split from S66. RPC (or view) `my_assigned_matches()` returning the calling user's pending and confirmed (S63, updated 2026-12-09), not-yet-finished matches with team names, league name, scheduled time and `referee_status`, so the referee app can list its work after signing in with Supabase Auth (decision S66). ~~SECURITY INVOKER; the caller sees only rows allowed by the RLS of S63.~~ SECURITY DEFINER, filtered on the caller (see Backtrack).

## Goal

The one read endpoint the referee app needs, owned by this backend.

## Non-goals

- No result submission (S65).
- No change to the QR payload.

## Legacy behaviour reference

See [`docs/legacy/behaviour-inventory.md`](../docs/legacy/behaviour-inventory.md) (search the ids below).

- SCR-MATCH QR (the same ids), decision S66.

## Files to create / change

| Path | Action | Purpose |
|---|---|---|
| `supabase/migrations/<ts>_my_assigned_matches.sql` | create | function returning `(match_id, league_id, league_name, home_team, away_team, scheduled_at, status, referee_status)`; EXECUTE for authenticated only |
| `supabase/tests/my_assigned_matches.test.sql` | create | pgTAP |

## Service API

None in this spec.

## Controller API

None in this spec.

## l10n keys

None new (reuse existing keys; no hardcoded strings).

## Acceptance criteria

- [x] Returns only the caller's assignments; a user with none gets an empty set; anon is denied.
- [x] Finished matches are excluded; private-league matches are included when assigned.
- [x] Pending and confirmed assignments are returned with `referee_status`; declined, expired and revoked are not (so VolleyRef can offer confirm/decline through `respond_match_referee`).
- [x] ~~Function is SECURITY INVOKER with pinned `search_path` and EXECUTE revoked from PUBLIC/anon.~~ Function is SECURITY DEFINER (see Backtrack, 2026-12-23) with pinned `search_path` public and EXECUTE revoked from PUBLIC/anon, granted to authenticated.

## Tests to write

- `supabase/tests/my_assigned_matches.test.sql`

## Open questions

None.

## Backtrack

- 2026-12-09 (owner requirement E): the list includes pending assignments with `referee_status` so the referee can confirm in VolleyRef. Statistician matches are a separate RPC, `my_statistician_matches()` (S110).
- 2026-12-23 (S75 implementation, invoker criterion): the SECURITY INVOKER criterion does not hold. `leagues_select` (S56) admits a private league only to its members or its creator, and `teams_select` and `matches_select` read through `leagues`. An assigned referee who is not a member therefore sees no league and no teams of a private league under RLS, and an invoker join would drop the row, which contradicts the acceptance criterion "private-league matches are included when assigned". Same finding as S106 (`my_referee_assignments`). Changed to SECURITY DEFINER with `search_path = public`, filtering strictly on `referee_user_id = auth.uid()`; raises 42501 `not_authenticated` without a caller. RLS on `leagues`, `teams` and `matches` is not widened. The query is written out in the function, not shared with `my_referee_assignments()` (S106): that function stays untouched (applied migration, its result unchanged), at the cost of one duplicated join. Columns as specified, plus `league_id` and the match `status` (SCHEDULED or FINISHED; only non-FINISHED rows are returned). Migration `20261222160000_my_assigned_matches.sql`, test `supabase/tests/my_assigned_matches.test.sql`.

## Done when

- [x] Acceptance criteria above all checked
- [x] `flutter analyze` clean and `flutter test` green
- [x] New strings present in both ARB files, `flutter gen-l10n` run, no hardcoded user-facing strings
- [x] Relevant micro maps (`lib/**/AGENTS.md`) and `CLAUDE.md` updated if files/ownership changed
- [x] Roadmap row status updated in `specification/roadmap.md`
- [ ] One PR for this spec only
