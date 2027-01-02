import '../../models/match.dart';
import '../../models/team.dart';
import '../scoring/match_points.dart';
import '../standings/compute_standings.dart';
import '../standings/standing_row.dart';

/// One team's place in a ranked group or table (S147).
///
/// [rank] is the 1-based position in the ranked list. Teams that stay tied after every rule keep
/// consecutive ranks; every one of them after the first has [equalToPrevious] set, so the table
/// can show an "equal" mark. [groupMatches] carries the matches the ranking was computed from,
/// so the cross-group comparison (`qualifiers`) can recompute totals without some of them.
class RankedRow {
  const RankedRow({
    required this.row,
    required this.rank,
    this.equalToPrevious = false,
    this.groupMatches = const [],
  });

  final StandingRow row;
  final int rank;
  final bool equalToPrevious;
  final List<Match> groupMatches;

  @override
  String toString() =>
      'RankedRow(#$rank ${row.teamName}${equalToPrevious ? ', equal' : ''})';
}

/// Ranks the teams of one tournament group, or a league table for a playoff (S147, S145 T8).
///
/// Keys in order: points, wins, set ratio, small-point ratio, head-to-head among exactly the tied
/// teams (a mini table on the same keys), then [manualRanks] (team id to the owner's order).
/// The small-point ratio is used only when every compared team has set scores in all its counted
/// matches; otherwise the key is skipped. A tie is resolved by [manualRanks] only when every
/// team of the tie has an entry; equal entries stay tied.
///
/// Teams that stay tied are listed in name order (case-insensitive, then id) and marked
/// `equalToPrevious`. [rows] are the totals of [groupMatches] (see `computeStandings`); only
/// FINISHED matches with a legal final score between two teams of [rows] are used for the mini
/// tables. Walkovers (S160) are not modelled yet: a walkover match is expected to arrive as a
/// 3:0 (or 2:0) match with 25:0 sets. The inputs are not mutated.
List<RankedRow> rankGroup(
  List<StandingRow> rows,
  List<Match> groupMatches, {
  Map<String, int> manualRanks = const {},
}) {
  final ids = {for (final row in rows) row.teamId};
  final counted = [
    for (final match in groupMatches)
      if (_isCounted(match, ids)) match,
  ];
  var classes = splitByTotals([rows]);
  final resolved = <List<StandingRow>>[];
  for (final tied in classes) {
    if (tied.length == 1) {
      resolved.add(tied);
    } else {
      resolved.addAll(_headToHead(tied, counted, manualRanks));
    }
  }
  classes = resolved;

  final ranked = <RankedRow>[];
  for (final tied in classes) {
    for (var i = 0; i < tied.length; i++) {
      ranked.add(
        RankedRow(
          row: tied[i],
          rank: ranked.length + 1,
          equalToPrevious: i > 0,
          groupMatches: groupMatches,
        ),
      );
    }
  }
  return ranked;
}

/// Splits every class of [classes] into ordered sub-classes by the total keys: points, wins and
/// set ratio (all descending), then the small-point ratio when every team of the class has all
/// its set scores. Teams equal on every key stay in one class. Used inside a group (before
/// head-to-head) and across groups (`qualifiers`). Each class is returned in name order.
List<List<StandingRow>> splitByTotals(List<List<StandingRow>> classes) {
  var current = classes;
  current = _refine(current, (row) => row.points);
  current = _refine(current, (row) => row.wins);
  current = _refine(current, (row) => row.setRatio);
  final out = <List<StandingRow>>[];
  for (final tied in current) {
    if (tied.length > 1 && tied.every((row) => row.hasAllSetScores)) {
      out.addAll(_refine([tied], (row) => row.smallPointRatio));
    } else {
      out.add(tied);
    }
  }
  return [for (final tied in out) _byName(tied)];
}

/// Splits one tied class by [manualRanks] (lower first). Applied only when every team of the
/// class has an entry; otherwise the class is returned unchanged.
List<List<StandingRow>> applyManualRanks(
  List<StandingRow> tied,
  Map<String, int> manualRanks,
) {
  if (tied.length < 2 ||
      !tied.every((row) => manualRanks.containsKey(row.teamId))) {
    return [tied];
  }
  return [
    for (final tier in _refine([tied], (row) => -manualRanks[row.teamId]!))
      tier,
  ];
}

bool _isCounted(Match match, Set<String> ids) {
  final home = match.homeScore;
  final away = match.awayScore;
  return match.status == MatchStatus.finished &&
      home != null &&
      away != null &&
      isCountedFinalScore(home, away) &&
      ids.contains(match.homeTeam.id) &&
      ids.contains(match.awayTeam.id);
}

/// Resolves a class that is tied on the total keys by the mini table of its mutual matches.
/// A sub-class that is smaller than [tied] is resolved again among its own teams; a tie that
/// the mini table cannot split goes to [manualRanks].
List<List<StandingRow>> _headToHead(
  List<StandingRow> tied,
  List<Match> counted,
  Map<String, int> manualRanks,
) {
  final ids = {for (final row in tied) row.teamId};
  final mutual = [
    for (final match in counted)
      if (ids.contains(match.homeTeam.id) && ids.contains(match.awayTeam.id))
        match,
  ];
  final mini = computeStandings([
    for (final row in tied)
      Team(id: row.teamId, leagueId: '', name: row.teamName),
  ], mutual);
  final byId = {for (final row in tied) row.teamId: row};
  final parts = splitByTotals([mini]);
  if (parts.length == 1) return applyManualRanks(tied, manualRanks);
  final out = <List<StandingRow>>[];
  for (final part in parts) {
    final members = [for (final row in part) byId[row.teamId]!];
    if (members.length == 1) {
      out.add(members);
    } else {
      out.addAll(_headToHead(members, counted, manualRanks));
    }
  }
  return out;
}

/// Splits each class by a descending numeric key, keeping the class order.
List<List<StandingRow>> _refine(
  List<List<StandingRow>> classes,
  num Function(StandingRow row) key,
) {
  final out = <List<StandingRow>>[];
  for (final tied in classes) {
    if (tied.length < 2) {
      out.add(tied);
      continue;
    }
    final sorted = [...tied]..sort((a, b) => key(b).compareTo(key(a)));
    var current = <StandingRow>[sorted.first];
    for (final row in sorted.skip(1)) {
      if (key(row) == key(current.first)) {
        current.add(row);
      } else {
        out.add(current);
        current = [row];
      }
    }
    out.add(current);
  }
  return out;
}

List<StandingRow> _byName(List<StandingRow> tied) {
  if (tied.length < 2) return tied;
  return [...tied]..sort((a, b) {
    final byName = a.teamName.toLowerCase().compareTo(b.teamName.toLowerCase());
    return byName != 0 ? byName : a.teamId.compareTo(b.teamId);
  });
}
