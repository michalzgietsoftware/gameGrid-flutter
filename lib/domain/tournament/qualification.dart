import '../../models/match.dart';
import '../../models/team.dart';
import '../standings/compute_standings.dart';
import '../standings/standing_row.dart';
import 'group_ranking.dart';

/// One place of the seed list (S147). [source] is the placeholder code of S145 section 5:
/// `group:A:1` (rank 1 of group A), `best:3:1` (best rank-3 team, first) or `table:5` (playoff).
class SeedEntry {
  const SeedEntry({required this.teamId, required this.source});

  final String teamId;
  final String source;

  @override
  bool operator ==(Object other) =>
      other is SeedEntry && other.teamId == teamId && other.source == source;

  @override
  int get hashCode => Object.hash(teamId, source);

  @override
  String toString() => 'SeedEntry($teamId, $source)';
}

/// The seed list in seed order, and the ties the owner must decide before a bracket is built.
/// Each blocking tie is the set of team ids that are tied.
class QualificationResult {
  const QualificationResult({required this.seeds, required this.blockingTies});

  final List<SeedEntry> seeds;
  final List<Set<String>> blockingTies;
}

/// One valid way to qualify teams from groups (S145 section 4).
class QualificationOption {
  const QualificationOption({
    required this.perGroup,
    required this.bestNext,
    required this.qualified,
    required this.bracketSize,
    required this.byes,
  });

  final int perGroup;
  final int bestNext;
  final int qualified;
  final int bracketSize;
  final int byes;

  /// The recommended combinations: the bracket is full.
  bool get noBye => byes == 0;

  @override
  bool operator ==(Object other) =>
      other is QualificationOption &&
      other.perGroup == perGroup &&
      other.bestNext == bestNext &&
      other.qualified == qualified &&
      other.bracketSize == bracketSize &&
      other.byes == byes;

  @override
  int get hashCode =>
      Object.hash(perGroup, bestNext, qualified, bracketSize, byes);

  @override
  String toString() =>
      'QualificationOption($perGroup, $bestNext, $qualified, $bracketSize, $byes)';
}

/// Every valid `(q, k)` for groups of the given sizes: `1 <= q <= smallest size - 1`,
/// `0 <= k <= groups - 1`, `Q = groups * q + k >= 2`; the bracket is the next power of two of `Q`.
List<QualificationOption> qualificationOptions(List<int> groupSizes) {
  if (groupSizes.isEmpty) return const [];
  final groups = groupSizes.length;
  final smallest = groupSizes.reduce((a, b) => a < b ? a : b);
  final out = <QualificationOption>[];
  for (var q = 1; q <= smallest - 1; q++) {
    for (var k = 0; k <= groups - 1; k++) {
      final total = groups * q + k;
      if (total < 2) continue;
      var bracket = 2;
      while (bracket < total) {
        bracket *= 2;
      }
      out.add(
        QualificationOption(
          perGroup: q,
          bestNext: k,
          qualified: total,
          bracketSize: bracket,
          byes: bracket - total,
        ),
      );
    }
  }
  return out;
}

/// The seed list of a groups stage (S147, S145 section 4): every rank-1 team, then rank 2, ...
/// up to [perGroup], then the [bestNext] best teams of rank `perGroup + 1`.
///
/// Inside a rank the teams are ordered by the cross-group rule (FIVB, S145 T9): in groups bigger
/// than the smallest group, results against the teams placed below the smallest size are
/// dropped, then points, wins, set ratio and small-point ratio of the totals decide, then
/// [crossRanks]. Groups must be ranked with `rankGroup` and carry their matches.
///
/// A tie is blocking when the order it leaves open decides qualification or a seed: inside a
/// group (equal rows) when a member qualifies, or when the tie starts at rank `perGroup + 1`
/// and one of its teams could take or share a best-next place (a tie that decides nothing does
/// not block, S145 section 4); across groups when the tied teams share a rank and at least one
/// of them gets a seed. A tie between teams that are all eliminated is not blocking. A tie
/// that straddles the smallest group size in a bigger group blocks only when the choice of
/// which tied teams stay inside that size changes the seeds or the open cross-group ties.
///
/// [crossRanks] is the owner's order for cross-group ties only (team id to order, lower
/// first, every tied team needs an entry). It is separate from the in-group `manualRanks` given
/// to `rankGroup`: in-group values never settle a cross-group tie. A blocking tie whose teams
/// are all in one group is settled by `manualRanks`; one with teams of several groups by
/// [crossRanks]. The list of blocking ties can change after a tie dialog: while an in-group
/// tie is open, the cross-group checks use its name-order stand-in (the team `rankGroup` lists
/// first), so call `qualifiers` again after each dialog until the list is empty.
QualificationResult qualifiers(
  Map<String, List<RankedRow>> groupsByName, {
  required int perGroup,
  required int bestNext,
  Map<String, int> crossRanks = const {},
}) {
  final names = groupsByName.keys.toList()..sort();
  if (names.isEmpty) {
    throw ArgumentError('At least one group is needed');
  }
  final smallest = groupsByName.values
      .map((rows) => rows.length)
      .reduce((a, b) => a < b ? a : b);
  if (perGroup < 1 ||
      perGroup > smallest - 1 ||
      bestNext < 0 ||
      bestNext >= names.length ||
      names.length * perGroup + bestNext < 2) {
    throw ArgumentError('Invalid qualification counts');
  }
  for (final rows in groupsByName.values) {
    if (rows.length > smallest &&
        rows.any((r) => r.row.played > 0) &&
        rows.first.groupMatches.isEmpty) {
      throw ArgumentError(
        'Groups bigger than the smallest one need their matches in the ranked rows',
      );
    }
  }

  final comparable = <String, StandingRow>{
    for (final name in names) ..._comparableRows(groupsByName[name]!, smallest),
  };

  final blocking = <Set<String>>[];
  for (final name in names) {
    blocking.addAll(
      _groupTies(
        groupsByName[name]!,
        perGroup: perGroup,
        bestNext: bestNext,
        smallest: smallest,
        contends: (tie) => _tieContends(
          name,
          groupsByName,
          tie,
          comparable: comparable,
          perGroup: perGroup,
          bestNext: bestNext,
          smallest: smallest,
          crossRanks: crossRanks,
        ),
        trimDecides: (tie) => _trimChangesOutcome(
          name,
          groupsByName,
          tie,
          comparable: comparable,
          perGroup: perGroup,
          bestNext: bestNext,
          smallest: smallest,
          crossRanks: crossRanks,
        ),
      ),
    );
  }

  final selection = _select(
    groupsByName,
    comparable,
    perGroup: perGroup,
    bestNext: bestNext,
    crossRanks: crossRanks,
  );
  blocking.addAll(selection.ties);
  return QualificationResult(seeds: selection.seeds, blockingTies: blocking);
}

/// The seed list of [groupsByName] compared on [comparable] rows, and the cross-group ties
/// that leave a seed or a best-next place open (a tied class that reaches a seed).
({List<SeedEntry> seeds, List<Set<String>> ties}) _select(
  Map<String, List<RankedRow>> groupsByName,
  Map<String, StandingRow> comparable, {
  required int perGroup,
  required int bestNext,
  required Map<String, int> crossRanks,
}) {
  final names = groupsByName.keys.toList()..sort();
  final needed = perGroup + (bestNext > 0 ? 1 : 0);
  final seeds = <SeedEntry>[];
  final ties = <Set<String>>[];
  for (var rank = 1; rank <= needed; rank++) {
    final isBest = rank > perGroup;
    final limit = isBest ? bestNext : names.length;
    final groupOf = <String, String>{};
    final entries = <StandingRow>[];
    for (final name in names) {
      final ranked = groupsByName[name]![rank - 1];
      groupOf[ranked.row.teamId] = name;
      entries.add(comparable[ranked.row.teamId]!);
    }
    final classes = [
      for (final tied in splitByTotals([entries]))
        ...applyManualRanks(tied, crossRanks),
    ];
    var index = 0;
    for (final tied in classes) {
      if (tied.length > 1 && index < limit) {
        ties.add({for (final row in tied) row.teamId});
      }
      for (final row in tied) {
        if (index < limit) {
          seeds.add(
            SeedEntry(
              teamId: row.teamId,
              source: isBest
                  ? 'best:$rank:${index + 1}'
                  : 'group:${groupOf[row.teamId]}:$rank',
            ),
          );
        }
        index++;
      }
    }
  }
  return (seeds: seeds, ties: ties);
}

/// The top [count] of a league table for a playoff (S147); [table] is ranked by `rankGroup`.
/// A tie that includes at least one of the top [count] places is blocking.
QualificationResult playoffQualifiers(List<RankedRow> table, int count) {
  if (count < 2 || count > table.length) {
    throw ArgumentError('count must be between 2 and the number of teams');
  }
  final seeds = [
    for (var i = 0; i < count; i++)
      SeedEntry(teamId: table[i].row.teamId, source: 'table:${i + 1}'),
  ];
  final blocking = <Set<String>>[];
  for (final tie in _tieClasses(table)) {
    if (tie.length > 1 && tie.first < count) {
      blocking.add({for (final i in tie) table[i].row.teamId});
    }
  }
  return QualificationResult(seeds: seeds, blockingTies: blocking);
}

/// Indices of [rows] grouped into runs of equal rows (`equalToPrevious`).
List<List<int>> _tieClasses(List<RankedRow> rows) {
  final out = <List<int>>[];
  for (var i = 0; i < rows.length; i++) {
    if (i > 0 && rows[i].equalToPrevious) {
      out.last.add(i);
    } else {
      out.add([i]);
    }
  }
  return out;
}

/// Ties inside one group that decide qualification or a seed (or the FIVB trimming).
List<Set<String>> _groupTies(
  List<RankedRow> rows, {
  required int perGroup,
  required int bestNext,
  required int smallest,
  required bool Function(List<int> tie) contends,
  required bool Function(List<int> tie) trimDecides,
}) {
  return [
    for (final tie in _tieClasses(rows))
      // A tie straddling the smallest group size decides which results the cross-group
      // comparison drops; in a bigger group it blocks only when that choice changes the
      // outcome (the seeds or the open cross-group ties).
      if (tie.length > 1 &&
          (tie.first < perGroup ||
              (tie.first == perGroup && bestNext > 0 && contends(tie)) ||
              (rows.length > smallest &&
                  tie.first < smallest &&
                  tie.last >= smallest &&
                  trimDecides(tie))))
        {for (final i in tie) rows[i].row.teamId},
  ];
}

/// True when a team of [tie] (starting at rank `perGroup + 1` of group [name]) could take or
/// share a best-next place: its comparable row, with the results the trimming would drop for
/// that choice, reaches the [bestNext]-th place of the rank `perGroup + 1` pool.
bool _tieContends(
  String name,
  Map<String, List<RankedRow>> groupsByName,
  List<int> tie, {
  required Map<String, StandingRow> comparable,
  required int perGroup,
  required int bestNext,
  required int smallest,
  required Map<String, int> crossRanks,
}) {
  final rows = groupsByName[name]!;
  final others = [
    for (final entry in groupsByName.entries)
      if (entry.key != name) comparable[entry.value[perGroup].row.teamId]!,
  ];
  final candidates = <StandingRow>[];
  if (rows.length > smallest &&
      tie.last >= smallest &&
      rows.first.groupMatches.isNotEmpty) {
    final fixed = rows.take(tie.first).toList();
    for (final combo in _combinations(tie, smallest - tie.first)) {
      final kept = [...fixed, for (final i in combo) rows[i]];
      final trimmed = _comparableRows(
        kept,
        kept.length,
        matches: rows.first.groupMatches,
      );
      candidates.addAll([for (final i in combo) trimmed[rows[i].row.teamId]!]);
    }
  } else {
    candidates.addAll([for (final i in tie) comparable[rows[i].row.teamId]!]);
  }
  for (final candidate in candidates) {
    final classes = [
      for (final tied in splitByTotals([
        [...others, candidate],
      ]))
        ...applyManualRanks(tied, crossRanks),
    ];
    var start = 0;
    for (final tied in classes) {
      if (tied.contains(candidate)) {
        if (start < bestNext) return true;
        break;
      }
      start += tied.length;
    }
  }
  return false;
}

/// True when the choice of which members of [tie] (a tie of group [name] that straddles the
/// smallest group size) stay inside the first [smallest] places changes the outcome: for each
/// choice, the kept members are placed first, the group's trimmed rows replace its comparable
/// rows, and the same seed selection runs (rank classes, [crossRanks], the best-next pool).
/// The tie blocks when the seeds or the open cross-group ties differ between choices; when they
/// are the same for every choice, any later cross-group order gives the same bracket.
bool _trimChangesOutcome(
  String name,
  Map<String, List<RankedRow>> groupsByName,
  List<int> tie, {
  required Map<String, StandingRow> comparable,
  required int perGroup,
  required int bestNext,
  required int smallest,
  required Map<String, int> crossRanks,
}) {
  final rows = groupsByName[name]!;
  final fixed = rows.take(tie.first).toList();
  ({List<SeedEntry> seeds, List<Set<String>> ties})? reference;
  for (final combo in _combinations(tie, smallest - tie.first)) {
    final kept = [...fixed, for (final i in combo) rows[i]];
    final keptIds = {for (final ranked in kept) ranked.row.teamId};
    final reordered = [
      ...kept,
      for (final ranked in rows)
        if (!keptIds.contains(ranked.row.teamId)) ranked,
    ];
    final trimmed = _comparableRows(
      kept,
      kept.length,
      matches: rows.first.groupMatches,
    );
    final current = _select(
      {...groupsByName, name: reordered},
      {...comparable, ...trimmed},
      perGroup: perGroup,
      bestNext: bestNext,
      crossRanks: crossRanks,
    );
    if (reference == null) {
      reference = current;
    } else if (!_sameSeeds(reference.seeds, current.seeds) ||
        !_sameTies(reference.ties, current.ties)) {
      return true;
    }
  }
  return false;
}

bool _sameSeeds(List<SeedEntry> a, List<SeedEntry> b) {
  if (a.length != b.length) return false;
  for (var i = 0; i < a.length; i++) {
    if (a[i] != b[i]) return false;
  }
  return true;
}

bool _sameTies(List<Set<String>> a, List<Set<String>> b) {
  if (a.length != b.length) return false;
  for (var i = 0; i < a.length; i++) {
    if (a[i].length != b[i].length || !a[i].containsAll(b[i])) return false;
  }
  return true;
}

/// All [size]-element subsets of [items], in order.
Iterable<List<int>> _combinations(
  List<int> items,
  int size, [
  int from = 0,
]) sync* {
  if (size == 0) {
    yield const [];
    return;
  }
  for (var i = from; i <= items.length - size; i++) {
    for (final rest in _combinations(items, size - 1, i + 1)) {
      yield [items[i], ...rest];
    }
  }
}

/// The rows to compare across groups: for the first [smallest] teams of a bigger group, the
/// totals without the matches against the teams placed below [smallest].
Map<String, StandingRow> _comparableRows(
  List<RankedRow> rows,
  int smallest, {
  List<Match>? matches,
}) {
  final source = matches ?? rows.first.groupMatches;
  if ((matches == null && rows.length <= smallest) || source.isEmpty) {
    return {for (final ranked in rows) ranked.row.teamId: ranked.row};
  }
  final kept = rows.take(smallest).toList();
  final ids = {for (final ranked in kept) ranked.row.teamId};
  final inside = [
    for (final match in source)
      if (ids.contains(match.homeTeam.id) && ids.contains(match.awayTeam.id))
        match,
  ];
  final trimmed = computeStandings([
    for (final ranked in kept)
      Team(id: ranked.row.teamId, leagueId: '', name: ranked.row.teamName),
  ], inside);
  return {for (final row in trimmed) row.teamId: row};
}
