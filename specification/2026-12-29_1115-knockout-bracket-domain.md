# S148 Knockout bracket builder (pure Dart)

**Status:** Approved | **Release:** v0.10.0 Teams & managers | **ID:** S148

**Depends on:** `2026-12-29_1100-tournaments-design-record.md`, `2026-12-29_1110-group-ranking-and-qualification-domain.md` (for `SeedEntry` and its source codes)

## TLDR

Pure Dart builder that turns an ordered seed list (2 to 64 entries) into a bracket: size as the next power of two, standard seeding positions, byes for the top seeds, no same-group pair in round 1 and the two best qualifiers of a group in opposite halves (S145 T17), an optional third place node and the links from every node to the next one. The same function builds a preview from placeholder sources before any team is known. Output is a list of nodes that the database stores as is (S150) and the bracket view draws (S153).

## Goal

1. `buildBracket(seeds, {thirdPlace, groupOf})` returns `Bracket(size, rounds, nodes)`.
2. `seedingOrder(size)` returns the standard positions (`order(2) = [1, 2]`, `order(2m) = for s in order(m): [s, 2m + 1 - s]`).
3. Round-1 bye nodes carry no match; their team is already placed in the round-2 node.
4. `roundName(placesLeft)` returns a key for Final, Semifinal, Quarterfinal, Round of 16/32/64.
5. `nodeLabel(source)` parses a source code into a placeholder description for the UI (`winner:2:1`, `group:A:1`, `best:3:1`, `table:5`, `seed:3`, `bye`).

## Non-goals

- No advancement after results (database trigger, S151); the builder only creates the initial state.
- No timetable (S149) and no drawing (S153).

## Legacy behaviour reference

NEW (S145 section 5). The old `SchedulingAlgorithm` stubs have no knockout code.

## Files to create / change

| Path | Action | Purpose |
|---|---|---|
| `lib/domain/tournament/bracket.dart` | create | `Bracket`, `BracketNode`, `BracketSlot`, `NodeKind`, source codes |
| `lib/domain/tournament/bracket_builder.dart` | create | `seedingOrder`, `buildBracket`, same-group swap, byes, third place |
| `lib/domain/tournament/bracket_labels.dart` | create | `roundName`, `nodeLabel` (returns a sealed `PlaceholderLabel`, the UI maps it to l10n) |
| `test/domain/tournament/bracket_builder_test.dart` | create | sizes, byes, links, avoidance |
| `test/domain/tournament/bracket_labels_test.dart` | create | names and labels |

## Service API

None.

## Controller API

None. Domain API:

```dart
enum NodeKind { main, thirdPlace }
enum Slot { home, away }
class BracketNode {
  final int round; final int position; final NodeKind kind;
  final String homeSource; final String awaySource;
  final String? homeTeamId; final String? awayTeamId;
  final (int round, int position, Slot slot)? next;
  final (int round, int position, Slot slot)? loserNext;
  bool get isBye; // one side is 'bye'
}
class Bracket { final int size; final int rounds; final List<BracketNode> nodes; }

List<int> seedingOrder(int size);
Bracket buildBracket(List<SeedEntry> seeds, {bool thirdPlace = true, String? Function(String teamId)? groupOf});
```

## l10n keys

None (S153 maps `PlaceholderLabel` and round names).

## Acceptance criteria

- [ ] `seedingOrder(8)` is `[1, 8, 4, 5, 2, 7, 3, 6]`; `seedingOrder(16)` keeps seeds 1 and 2 in opposite halves.
- [ ] For every `Q` in 2..64: size is the next power of two, `size - Q` byes, all byes against seeds `1 .. size - Q`, every node except the final (and the third place node) has `next`, round count is `log2(size)`.
- [ ] `Q = 2`: one node, the final, no third place node even when `thirdPlace` is true; `Q = 3`: size 4, seed 1 has a bye and is already in the final node.
- [ ] With `thirdPlace`, both semifinals have `loserNext` to the third place node; without it, none.
- [ ] Groups 4, 4, 4, 3 with `q = 2`: no round-1 pair from one group and A1 and A2 (likewise B, C, D) in opposite halves; groups 5, 5, 5 with `q = 2, k = 2`: same rules hold; `q = 3`: the halves rule holds for the two best of each group; a case where avoidance is impossible (one group, playoff) keeps the pairing.
- [ ] Preview from placeholder sources (no team ids) builds the same shape, every slot labelled.
- [ ] `nodeLabel` round-trips every source code; an unknown code throws `FormatException`.

## Tests to write

- `test/domain/tournament/bracket_builder_test.dart`
- `test/domain/tournament/bracket_labels_test.dart`

## Open questions

- None (S145 Q6 decided: halves rule).

## Done when

- [ ] `flutter analyze` clean, `flutter test` green with the tests above
- [ ] Acceptance criteria checked; roadmap row and header status updated
- [ ] One PR
