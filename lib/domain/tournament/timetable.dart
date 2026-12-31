import '../schedule/match_pair.dart';
import '../schedule/round_robin.dart';
import 'bracket.dart';
import 'bracket_builder.dart';
import 'qualification.dart';

/// One group match with its slot time and court (S149).
class PlannedMatch {
  const PlannedMatch({
    required this.groupName,
    required this.homeTeamId,
    required this.awayTeamId,
    required this.scheduledAt,
    required this.court,
  });

  final String groupName;
  final String homeTeamId;
  final String awayTeamId;

  /// Slot start, in the time zone of the `firstMatchAt` the plan was built from.
  final DateTime scheduledAt;

  /// Court number, starting at 1.
  final int court;

  @override
  String toString() =>
      'PlannedMatch($groupName $homeTeamId v $awayTeamId $scheduledAt court $court)';
}

/// The planned time and court of one knockout node (S149). Bye nodes get no entry.
class PlannedNode {
  const PlannedNode({
    required this.round,
    required this.position,
    required this.plannedAt,
    required this.court,
    this.kind = NodeKind.main,
  });

  final int round;
  final int position;

  /// Tells the third place node from the final: both are `(rounds, 1)`.
  final NodeKind kind;
  final DateTime plannedAt;
  final int court;

  @override
  String toString() =>
      'PlannedNode(${kind.name} $round:$position $plannedAt court $court)';
}

/// The slots used and the estimated end of a one-day tournament (S149).
class DayEstimate {
  const DayEstimate({
    required this.groupSlots,
    required this.knockoutSlots,
    required this.endsAt,
  });

  final int groupSlots;
  final int knockoutSlots;

  /// End of the last slot, after the stage break when both stages are played.
  final DateTime endsAt;

  @override
  String toString() =>
      'DayEstimate(groupSlots $groupSlots, knockoutSlots $knockoutSlots, endsAt $endsAt)';
}

/// [base] plus [minutes] of elapsed time. The result keeps the local or UTC flag of base, so
/// `toUtc()` gives the UTC-safe value; slots stay exactly [minutes] apart across a DST change.
DateTime _at(DateTime base, int minutes) =>
    base.add(Duration(minutes: minutes));

void _checkCourtsAndSlot(int courts, int slotMinutes) {
  if (courts < 1) throw ArgumentError.value(courts, 'courts', 'must be >= 1');
  if (slotMinutes < 1) {
    throw ArgumentError.value(slotMinutes, 'slotMinutes', 'must be >= 1');
  }
}

typedef _GroupMatch = ({String group, MatchPair pair});

/// Rounds of the S30 single round robin of [teamIds] (the circle method yields
/// `floor(n / 2)` matches per round, byes already left out).
List<List<MatchPair>> _roundsOf(List<String> teamIds) {
  final flat = generateSingleRoundRobin(teamIds);
  final perRound = teamIds.length ~/ 2;
  return [
    for (var i = 0; i < flat.length; i += perRound)
      flat.sublist(i, i + perRound),
  ];
}

/// Greedy slot filling (S145 section 7). The queue holds the matches round by round across the
/// groups. A slot takes up to [courts] matches in queue order, never two with a shared team;
/// pass 1 takes only matches whose teams did not play in the previous slot, pass 2 fills the
/// free courts with the remaining ones (a slot is never left short when a match fits).
List<List<_GroupMatch>> _fillSlots(
  Map<String, List<String>> groups,
  int courts,
) {
  final perGroup = <String, List<List<MatchPair>>>{
    for (final e in groups.entries) e.key: _roundsOf(e.value),
  };
  final maxRounds = perGroup.values.fold<int>(
    0,
    (m, rounds) => rounds.length > m ? rounds.length : m,
  );
  final remaining = <_GroupMatch>[
    for (var r = 0; r < maxRounds; r++)
      for (final e in perGroup.entries)
        if (r < e.value.length)
          for (final pair in e.value[r]) (group: e.key, pair: pair),
  ];

  final slots = <List<_GroupMatch>>[];
  var previous = <String>{};
  while (remaining.isNotEmpty) {
    final slot = <_GroupMatch>[];
    final busy = <String>{};
    for (final avoidBackToBack in [true, false]) {
      for (var i = 0; i < remaining.length && slot.length < courts;) {
        final pair = remaining[i].pair;
        final fits =
            !busy.contains(pair.homeTeamId) &&
            !busy.contains(pair.awayTeamId) &&
            (!avoidBackToBack ||
                (!previous.contains(pair.homeTeamId) &&
                    !previous.contains(pair.awayTeamId)));
        if (fits) {
          busy
            ..add(pair.homeTeamId)
            ..add(pair.awayTeamId);
          slot.add(remaining.removeAt(i));
        } else {
          i++;
        }
      }
    }
    slots.add(slot);
    previous = busy;
  }
  return slots;
}

/// Plans every group match of one day (S149): round robin per group (S30), then greedy slot
/// filling over [courts] courts. Slot `i` starts at [firstMatchAt] + `i * slotMinutes`; courts
/// are numbered from 1. The result is in slot order, then court order. Deterministic: groups are
/// taken in map order.
///
/// A team never plays twice in a slot and avoids two slots in a row when another match can take
/// its place. Times are [firstMatchAt] plus elapsed minutes (local or UTC as given, exactly
/// `slotMinutes` apart even across a DST change), so `scheduledAt.toUtc()` is the UTC instant to store.
///
/// Throws [ArgumentError] for [courts] or [slotMinutes] below 1, and for a group with fewer
/// than two teams or an empty team id (from the round robin).
List<PlannedMatch> planGroupStage(
  Map<String, List<String>> groups, {
  required int courts,
  required DateTime firstMatchAt,
  required int slotMinutes,
}) {
  _checkCourtsAndSlot(courts, slotMinutes);
  final slots = _fillSlots(groups, courts);
  return [
    for (var s = 0; s < slots.length; s++)
      for (var c = 0; c < slots[s].length; c++)
        PlannedMatch(
          groupName: slots[s][c].group,
          homeTeamId: slots[s][c].pair.homeTeamId,
          awayTeamId: slots[s][c].pair.awayTeamId,
          scheduledAt: _at(firstMatchAt, s * slotMinutes),
          court: c + 1,
        ),
  ];
}

/// Slots one knockout round of [matches] needs on [courts] courts: the last round (final plus an
/// optional third place match) takes 1 slot from 2 courts and 2 slots on one court.
int _roundSlots(int matches, int courts) => (matches + courts - 1) ~/ courts;

typedef _NodeCell = ({BracketNode node, int slot, int court});

/// The one knockout slot rule, used by [planKnockout] and [estimateDay]: nodes with their slot
/// index and court, and the number of slots the knockout takes.
({List<_NodeCell> cells, int slots}) _knockoutCells(
  Bracket bracket,
  int courts,
) {
  final cells = <_NodeCell>[];
  var slot = 0;
  for (var round = 1; round <= bracket.rounds; round++) {
    final main = [
      for (final n in bracket.nodes)
        if (n.round == round && n.kind == NodeKind.main && !n.isBye) n,
    ]..sort((a, b) => a.position.compareTo(b.position));
    final third = [
      for (final n in bracket.nodes)
        if (n.round == round && n.kind == NodeKind.thirdPlace) n,
    ];
    // One court: the third place match goes first, the final last.
    final row = courts == 1 ? [...third, ...main] : [...main, ...third];
    for (var i = 0; i < row.length; i++) {
      cells.add((
        node: row[i],
        slot: slot + i ~/ courts,
        court: i % courts + 1,
      ));
    }
    slot += _roundSlots(row.length, courts);
  }
  return (cells: cells, slots: slot);
}

/// Plans the knockout of [bracket] (S149). Round 1 starts at [startAt] (the caller adds the
/// stage break); each later round starts in the first slot after the previous round's last
/// slot. A round holds [courts] matches per slot; bye nodes get no entry. The third place node
/// shares the final's slot when [courts] >= 2 (final on court 1, third place on court 2); on one
/// court the third place match is played first, then the final. The nodes may come in any order.
///
/// Throws [ArgumentError] for [courts] or [slotMinutes] below 1.
List<PlannedNode> planKnockout(
  Bracket bracket, {
  required int courts,
  required DateTime startAt,
  required int slotMinutes,
}) {
  _checkCourtsAndSlot(courts, slotMinutes);
  return [
    for (final c in _knockoutCells(bracket, courts).cells)
      PlannedNode(
        round: c.node.round,
        position: c.node.position,
        kind: c.node.kind,
        plannedAt: _at(startAt, c.slot * slotMinutes),
        court: c.court,
      ),
  ];
}

bool _isPowerOfTwo(int n) => n >= 2 && (n & (n - 1)) == 0;

/// Slots and end time of a one-day tournament from counts only (S149), for the form warning.
///
/// [groupSizes] empty means no group stage; [bracketSize] 0 means no knockout, otherwise it is
/// a power of two from 2 (the S148 bracket size). [qualifiers] is the number of seeds in the
/// bracket (default [bracketSize], no byes); it must be above half of [bracketSize]. The
/// knockout slots are counted on the `buildBracket` of that many placeholder seeds (it owns
/// the bye and third place rules) with the slot rule of [planKnockout]. The
/// group part runs the same greedy fill as [planGroupStage] on synthetic teams. The knockout
/// starts [stageBreakMinutes] after the last group slot.
///
/// Throws [ArgumentError] for [courts] or [slotMinutes] below 1, a [bracketSize] that is not 0
/// or a power of two from 2, [qualifiers] out of range or above 64 (the bracket limit), a
/// negative [stageBreakMinutes], and a group size below 2 (from the round robin).
DayEstimate estimateDay({
  required List<int> groupSizes,
  required int bracketSize,
  required bool thirdPlace,
  required int courts,
  required DateTime firstMatchAt,
  required int slotMinutes,
  required int stageBreakMinutes,
  int? qualifiers,
}) {
  _checkCourtsAndSlot(courts, slotMinutes);
  if (bracketSize != 0 && !_isPowerOfTwo(bracketSize)) {
    throw ArgumentError.value(
      bracketSize,
      'bracketSize',
      'must be 0 or a power of two >= 2',
    );
  }
  final q = qualifiers ?? bracketSize;
  if (bracketSize != 0 && (q > bracketSize || q <= bracketSize ~/ 2)) {
    throw ArgumentError.value(
      qualifiers,
      'qualifiers',
      'must be above bracketSize / 2 and at most bracketSize',
    );
  }
  if (stageBreakMinutes < 0) {
    throw ArgumentError.value(
      stageBreakMinutes,
      'stageBreakMinutes',
      'must be >= 0',
    );
  }
  final groups = <String, List<String>>{
    for (var g = 0; g < groupSizes.length; g++)
      'G$g': [for (var t = 0; t < groupSizes[g]; t++) 'G$g-$t'],
  };
  final groupSlots = _fillSlots(groups, courts).length;

  // Counted on buildBracket of placeholder seeds (see the doc above).
  final knockoutSlots = bracketSize == 0
      ? 0
      : _knockoutCells(
          buildBracket([
            for (var i = 1; i <= q; i++)
              SeedEntry(teamId: '', source: 'seed:$i'),
          ], thirdPlace: thirdPlace),
          courts,
        ).slots;

  final breakMinutes = groupSlots > 0 && knockoutSlots > 0
      ? stageBreakMinutes
      : 0;
  return DayEstimate(
    groupSlots: groupSlots,
    knockoutSlots: knockoutSlots,
    endsAt: _at(
      firstMatchAt,
      (groupSlots + knockoutSlots) * slotMinutes + breakMinutes,
    ),
  );
}
