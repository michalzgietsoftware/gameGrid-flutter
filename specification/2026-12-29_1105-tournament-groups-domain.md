# S146 Tournament group sizes and draw options (pure Dart)

**Status:** Done | **Release:** v0.10.0 Teams & managers | **ID:** S146

**Depends on:** `2026-12-29_1100-tournaments-design-record.md`

## TLDR

Pure Dart rules for splitting `n` teams into `g` groups (sizes differ by at most one, the first `n mod g` groups get the extra team, 3 to 8 teams per group), the list of valid group counts for a team count, and the checks of the draw options (seeded teams) before the owner starts the draw. The draw itself runs in the database (S151, owner decision 2026-12-29, S145 Q3); the SQL uses the same size rule, kept equal by shared vectors.

## Goal

1. `groupSizes(n, g)` returns the sizes or a refusal reason (S145 section 3).
2. `validGroupCounts(n)` returns every `g` the form may offer.
3. `validateDrawOptions(teamIds, g, seeded)` checks the seeded teams (at most `g`, all in the league) before the draw.
4. Shared vectors `test/contract/group_sizes_vectors.json` for the SQL side (S151).

## Non-goals

- No random draw in the app and no manual grouping (S145 T11, Q3).
- No storage, no UI (S152, S154).
- No ranking (S147).

## Legacy behaviour reference

NEW (S145).

## Files to create / change

| Path | Action | Purpose |
|---|---|---|
| `lib/domain/tournament/group_sizes.dart` | create | `groupSizes`, `validGroupCounts`, `validateDrawOptions`, `groupName(index)` ('A'..'P'), constants `minGroupSize = 3`, `maxGroupSize = 8`, `minTournamentTeams = 4` (reuses `LeagueRules.minTeams`), `maxTournamentTeams = 64` |
| `test/contract/group_sizes_vectors.json` | create | team count, group count, expected sizes or error |
| `lib/domain/CLAUDE.md` | change | new `tournament/` folder |
| `test/domain/tournament/group_sizes_test.dart` | create | table of S145 section 3 and the vectors |

## Service API

None.

## Controller API

None. Domain API:

```dart
sealed class GroupSizesResult {}
final class GroupSizesOk extends GroupSizesResult { final List<int> sizes; }
final class GroupSizesRefused extends GroupSizesResult { final GroupSizeError error; }
enum GroupSizeError { tooFewTeams, tooManyTeams, groupTooSmall, groupTooLarge, noGroups }

GroupSizesResult groupSizes(int teamCount, int groupCount);
List<int> validGroupCounts(int teamCount);

enum DrawOptionsError { tooManySeeded, unknownTeam, invalidGroupCount }
DrawOptionsError? validateDrawOptions(List<String> teamIds, int groupCount, Set<String> seeded);
String groupName(int index);
```

## l10n keys

None.

## Acceptance criteria

- [x] `groupSizes(15, 4)` is `[4, 4, 4, 3]`; `(15, 6)` is refused with `groupTooSmall`; `(17, 4)` is `[5, 4, 4, 4]`; `(64, 8)` is eight 8s; `(65, 8)` `tooManyTeams`; `(3, 1)` `tooFewTeams`; `(20, 2)` `groupTooLarge`.
- [x] `validGroupCounts(9)` is `[2, 3]` (1 group of 9 breaks the maximum of 8) and `validGroupCounts(15)` is `[2, 3, 4, 5]`.
- [x] `validateDrawOptions` refuses more seeded teams than groups and a team outside the league.
- [x] Every case of `group_sizes_vectors.json` passes in Dart.

## Tests to write

- `test/domain/tournament/group_sizes_test.dart`

## Open questions

- More than one pot (pot 2, pot 3) is not supported. Default: one pot of seeded teams.

## Done when

- [x] `flutter analyze` clean, `flutter test` green with the tests above
- [x] Acceptance criteria checked; roadmap row and header status updated
- [ ] One PR

## Backtrack

- S146 fix (owner decision 2026-12-29, S145 Q9): at most 16 groups, named 'A' to 'P'. Added `maxGroups = 16` and the refusal `GroupSizeError.tooManyGroups` (the group count is checked first, after `noGroups`, before the team checks). `validGroupCounts(n)` never returns more than 16 (for example 64 teams: 8 to 16, 48 teams: 6 to 16). `validateDrawOptions` refuses a count above 16 as `invalidGroupCount`.
- Shared vectors: the case 64 teams in 21 groups (valid before) is now `tooManyGroups`; added 64 in 16 (accepted), 64 in 17 and 48 in 17 (refused), 48 in 16 (accepted).
