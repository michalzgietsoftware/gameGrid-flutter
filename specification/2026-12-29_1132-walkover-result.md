# S160 Walkover result

**Status:** Approved | **Release:** v0.10.0 Teams & managers | **ID:** S160

**Depends on:** `2026-12-06_1335a-one-time-result-entry-and-owner-correction.md`, `2026-12-29_1127-match-rules-schema-and-contract.md`, `2026-12-29_1130-tournament-rpcs-and-advancement.md`

## TLDR

Owner decision 2026-12-29 (S145 Q4, T16): when a team does not show up, the owner or an admin records a walkover for the other team. The match becomes FINISHED with a full win for that team (3:0, or 2:0 when the match rules say two sets to win), every set counts 25:0 for the small points, and the match is marked "w.o." everywhere. It works in leagues, tournament groups and the knockout bracket (the winner advances as after any result).

## Goal

1. `matches.walkover boolean not null default false` (new migration).
2. RPC `record_walkover(p_match_id, p_winner_team_id)` (owner, admin; the match is SCHEDULED and not started): sets the score to `sets_to_win : 0` from the effective rules (S158), `set_scores` with `sets_to_win` sets of 25:0, `walkover = true`, status FINISHED; writes the S70 result log with source `walkover`. A started match (referee live) is refused (`match_started`); the referee's live row, if any, stays untouched.
3. Undo: the S69 owner correction may clear a walkover (back to SCHEDULED) or replace it by a real result, under the same locks as any result (S151 group and knockout locks).
4. Standings and ranking: a walkover counts as a normal win with those sets and points (3 points for the winner, 0 for the other); S147 and S157 need no special case because the stored scores are complete.
5. UI: in the match menu (owner, admin) "Walkover" with a choice of the winner and a confirmation; the "w.o." badge (`walkoverBadge`, defined in S153) in the match row, the match page and the public match page.

## Non-goals

- No penalty points, no withdrawal of a team from the whole tournament, no automatic walkover for later matches of the absent team.
- No walkover from VolleyRef (the referee app has no such action; Backlog if needed).

## Legacy behaviour reference

NEW. Extends S69 (correction), S70 (result log source).

## Files to create / change

| Path | Action | Purpose |
|---|---|---|
| `supabase/migrations/<ts>_walkover.sql` | create | column, RPC, log source, correction path |
| `supabase/tests/walkover.test.sql` | create | roles, states, scores per rules, advancement, undo |
| `lib/models/match.dart`, `lib/services/match_service.dart`, `lib/services/supabase/supabase_match_service.dart`, `test/fakes/fake_match_service.dart` | change | `walkover`, `recordWalkover` |
| `lib/pages/league/walkover_dialog.dart`, `lib/pages/league/match_row.dart` | create / change | action and badge |
| public match page | change | badge (the bracket node shows it through S153's `walkover` field, set by S155) |
| `lib/l10n/app_en.arb`, `lib/l10n/app_pl.arb` | change | keys below |
| `test/pages/league/walkover_dialog_test.dart`, `test/services/supabase/supabase_match_service_test.dart` | create / change | tests |

## Service API

```dart
Future<Result<Match>> recordWalkover(String matchId, String winnerTeamId); // MatchService
```

## Controller API

The existing schedule controller gets `recordWalkover`, with the error mapping.

## l10n keys

| Key | EN | PL |
|---|---|---|
| `walkoverAction` | Walkover | Walkower |
| `walkoverTitle` | Record a walkover | Wpisz walkower |
| `walkoverWinner` | Team that wins | Drużyna, która wygrywa |
| `walkoverBody` | The match ends {score} for {team}, every set 25:0. | Mecz kończy się wynikiem {score} dla drużyny {team}, każdy set 25:0. |
| `conflictMatchStarted` | The match has already started. | Mecz już się rozpoczął. |

## Acceptance criteria

- [ ] Best of 5: walkover gives 3:0 with three 25:0 sets; best of 3: 2:0 with two 25:0 sets; standings give 3 and 0 points (pgTAP and Dart).
- [ ] In a knockout match the walkover winner advances and the next match is created (S151 trigger).
- [ ] Viewer, stranger and `anon` are refused; a started match is refused with `match_started`.
- [ ] The S69 correction clears a walkover under the S151 locks; the result log has rows with source `walkover`.
- [ ] The "w.o." badge shows in the match row, the match page and the public match page (widget tests, EN and PL).

## Tests to write

- `supabase/tests/walkover.test.sql`
- `test/pages/league/walkover_dialog_test.dart`
- `test/services/supabase/supabase_match_service_test.dart` (extended)

## Open questions

- Small points of a walkover: 25:0 per set (FIVB) is used. Alternative: leave walkovers out of the small-point ratio. Default: 25:0.

## Done when

- [ ] `supabase test db` and `flutter test` green
- [ ] Strings in both ARB files, `flutter gen-l10n` run
- [ ] Acceptance criteria checked; roadmap row and header status updated
- [ ] One PR
