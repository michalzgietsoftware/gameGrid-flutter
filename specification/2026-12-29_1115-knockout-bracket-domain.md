# S148 Knockout bracket builder (pure Dart)

**Status:** Done | **Release:** v0.10.0 Teams & managers | **ID:** S148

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

- [x] `seedingOrder(8)` is `[1, 8, 4, 5, 2, 7, 3, 6]`; `seedingOrder(16)` keeps seeds 1 and 2 in opposite halves.
- [x] For every `Q` in 2..64: size is the next power of two, `size - Q` byes, all byes against seeds `1 .. size - Q`, every node except the final (and the third place node) has `next`, round count is `log2(size)`.
- [x] `Q = 2`: one node, the final, no third place node even when `thirdPlace` is true; `Q = 3`: size 4, seed 1 has a bye and is already in the final node.
- [x] With `thirdPlace`, both semifinals have `loserNext` to the third place node; without it, none.
- [x] Groups 4, 4, 4, 3 with `q = 2`: no round-1 pair from one group and A1 and A2 (likewise B, C, D) in opposite halves; groups 5, 5, 5 with `q = 2, k = 2`: same rules hold; `q = 3`: the halves rule holds for the two best of each group; a case where avoidance is impossible (one group, playoff) keeps the pairing.
- [x] Preview from placeholder sources (no team ids) builds the same shape, every slot labelled.
- [x] `nodeLabel` round-trips every source code; an unknown code throws `FormatException`.

## Tests to write

- `test/domain/tournament/bracket_builder_test.dart`
- `test/domain/tournament/bracket_labels_test.dart`

## Open questions

- None (S145 Q6 decided: halves rule).

## Done when

- [x] `flutter analyze` clean, `flutter test` green with the tests above
- [x] Acceptance criteria checked; roadmap row and header status updated
- [ ] One PR

## Backtrack

- Deviation from S145 T10 as first written ("at least 4 places"): the third place node is built only from 4 seeds, not for Q = 3 (size 4), because the semifinal with a bye has no loser to send there (owner decision 2026-12-30, D1; S145 T10 corrected). S157 must not create a third place node for N = 3 either, so the SQL side does not drift. Q = 2 behaves as specified.
- The Domain API name `Slot` is used (the Files table said `BracketSlot`). Added `byeSource`, the `BracketLink` typedef and the `RoundName` enum (the round name key of `roundName`); `roundName` throws `ArgumentError` for any other place count (owner decision 2026-12-30, D2/D3).
- A seed with an empty team id is a preview placeholder: its team ids stay null; its group comes from `groupOf` or from a `group:A:1` source (owner decision 2026-12-30, D3).
- `nodeLabel` accepts numbers 1 to 999 only (no real code goes above 64; larger numbers would not round-trip on the web).
- Same-group avoidance (S145 section 5, T17) is a deterministic search instead of single swaps (owner decision 2026-12-30, D4). Seeds 1 and 2 never move, so they can meet only in the final. Another seed may only take the plain position of a seed of its own class (same rank tier and same bye status), so the byes stay against seeds 1 .. size - Q (T7 wins over T17). The seeds are placed best first; each tries its plain position, then the positions of the nearest lower seeds of its class, then of the nearest higher ones, so of a clash the lower seed moves. Pass 1 accepts only clash-free seedings (20000 placements at most); only when it finds none, pass 2 keeps the seeding with the fewest clashes (a halves clash outweighs every pair clash; 5000 placements at most). Tests pin pass 2 (16 groups, q = 2, one best third-placed team from the last group: the plain seeding has 16 halves clashes and 1 pair, the built bracket keeps only the pair) and the weight (a synthetic 8-seed list whose plain seeding breaks the halves rule ends with 3 pairs and no halves clash).
- What remains: a clash stays only where no seeding within those moves avoids it, as the byes stay on the top seeds and seeds 1 and 2 stay in place (owner decision 2026-12-30). Examples: g = 2, q = 1, k = 1 with the best next team B2 (A1 has the bye) forces B1 v B2; g = 4, q = 2, k = 1 with the best third-placed team from group D forces D2 v D3 (D2 is the one runner-up without a bye); g = 3, q = 1, k = 1 forces A1 v A2 (A2 is the only tier 2 seed and A1 stays). The test `every group option ...` in `test/domain/tournament/bracket_avoidance_test.dart` builds every case over g = 2..16, q = 1..4, k < g, Q <= 64, with the best next teams from the first and from the last groups, and proves that no build keeps an avoidable clash: for every build that keeps a clash an independent count oracle shows that no clash-free seeding exists. The counts (1020 builds, 79 of them with a forced clash, every other one clash-free) come from the probes of 2026-12-30 recorded in the task record's iteration note, not from the test. The guarantee "no avoidable clash" is proven, within the step limits, for seed lists shaped like the output of `qualifiers()` and `playoffQualifiers()` (one team per group per tier, the best next teams from distinct groups); for other lists `buildBracket` accepts (several teams of one group in one tier) pass 1 can hit its step limit although a clash-free seeding exists, and the bracket then keeps the fewest clashes pass 2 finds.
- Preview with best next teams (k > 0): a `best:` placeholder has no group in the preview, so the preview keeps the size, the rounds and the links of the real bracket, but the node a `best:` seed lands in, and the node of a seed it displaces, can differ from the bracket built once the groups are known (for example g = 4, q = 1, k = 2 swaps `best:2:1` and `best:2:2` between two round-1 nodes). S153 and S155 show the preview as the shape of the path, not as the final pairings.
- Build time for S155: a clash-free build takes under 5 ms, but a forced case runs pass 1 to its step limit and then pass 2. Measured on 2026-12-30 (16 groups, one best next team from the last group): q = 3 about 250 to 500 ms on the Dart VM and 280 to 690 ms with dart2js -O2 on node; q = 2 about 130 to 185 ms on the VM and 230 to 460 ms with dart2js. `buildBracket` is synchronous, so S155 must treat about 0.7 s as the bound of one build on the web (for example build the preview in a `compute` isolate, debounce it, or lower the step limits).
- Extra test file `test/domain/tournament/bracket_avoidance_test.dart` (not in the Files table): the same-group avoidance cases and the oracle moved out of `bracket_builder_test.dart`, which would otherwise exceed the ~400 line limit (split by scenario group, test/CLAUDE.md).
