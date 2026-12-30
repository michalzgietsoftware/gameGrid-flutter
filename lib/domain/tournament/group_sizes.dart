import '../league_rules.dart';

/// Smallest group of a tournament (S145 section 3): a round robin needs at least three teams.
const int minGroupSize = 3;

/// Largest group of a tournament (S145 section 3).
const int maxGroupSize = 8;

/// Fewest teams in a tournament: the S132 start constant, shared with leagues.
const int minTournamentTeams = LeagueRules.minTeams;

/// Most teams in a tournament (S145 T4).
const int maxTournamentTeams = 64;

/// Most groups of a tournament: named 'A' to 'P' (owner decision 2026-12-29, S145 Q9).
const int maxGroups = 16;

/// Why [groupSizes] refuses a team count and group count.
enum GroupSizeError {
  tooFewTeams,
  tooManyTeams,
  groupTooSmall,
  groupTooLarge,
  noGroups,
  tooManyGroups,
}

/// The outcome of [groupSizes]: the group sizes, or the reason for refusing.
sealed class GroupSizesResult {
  const GroupSizesResult();
}

/// The group sizes, in group order: the first `teams mod groups` groups have one team more.
final class GroupSizesOk extends GroupSizesResult {
  const GroupSizesOk(this.sizes);

  final List<int> sizes;
}

/// The split is refused; [error] says which rule breaks.
final class GroupSizesRefused extends GroupSizesResult {
  const GroupSizesRefused(this.error);

  final GroupSizeError error;
}

/// Why [validateDrawOptions] refuses the draw options.
enum DrawOptionsError { tooManySeeded, unknownTeam, invalidGroupCount }

const String _groupLetters = 'ABCDEFGHIJKLMNOP';

/// Splits [teamCount] teams into [groupCount] groups (S145 section 3).
///
/// The sizes differ by at most one and the first `teamCount mod groupCount` groups get the extra
/// team. Checks run in this order: no groups ([GroupSizeError.noGroups]), more than [maxGroups]
/// groups ([GroupSizeError.tooManyGroups], the group count is checked before the team count),
/// too few teams, too many teams, a group below [minGroupSize], a group above [maxGroupSize].
GroupSizesResult groupSizes(int teamCount, int groupCount) {
  if (groupCount < 1) {
    return const GroupSizesRefused(GroupSizeError.noGroups);
  }
  if (groupCount > maxGroups) {
    return const GroupSizesRefused(GroupSizeError.tooManyGroups);
  }
  if (teamCount < minTournamentTeams) {
    return const GroupSizesRefused(GroupSizeError.tooFewTeams);
  }
  if (teamCount > maxTournamentTeams) {
    return const GroupSizesRefused(GroupSizeError.tooManyTeams);
  }
  final base = teamCount ~/ groupCount;
  final extra = teamCount % groupCount;
  if (base < minGroupSize) {
    return const GroupSizesRefused(GroupSizeError.groupTooSmall);
  }
  final largest = extra > 0 ? base + 1 : base;
  if (largest > maxGroupSize) {
    return const GroupSizesRefused(GroupSizeError.groupTooLarge);
  }
  return GroupSizesOk(
    List<int>.unmodifiable(
      List<int>.generate(groupCount, (i) => i < extra ? base + 1 : base),
    ),
  );
}

/// Every group count the form may offer for [teamCount] teams, ascending (never above [maxGroups]).
List<int> validGroupCounts(int teamCount) {
  final counts = <int>[];
  final most = teamCount < maxGroups ? teamCount : maxGroups;
  for (var groups = 1; groups <= most; groups++) {
    if (groupSizes(teamCount, groups) is GroupSizesOk) {
      counts.add(groups);
    }
  }
  return List<int>.unmodifiable(counts);
}

/// Checks the draw options before the owner starts the draw (S145 T11).
///
/// Returns null when valid. Checks run in this order: the group count must split the teams
/// ([invalidGroupCount], which includes a count above [maxGroups]), there are no more seeded teams
/// than groups ([tooManySeeded]), and every seeded team is in [teamIds] ([unknownTeam]).
DrawOptionsError? validateDrawOptions(
  List<String> teamIds,
  int groupCount,
  Set<String> seeded,
) {
  if (groupSizes(teamIds.length, groupCount) is GroupSizesRefused) {
    return DrawOptionsError.invalidGroupCount;
  }
  if (seeded.length > groupCount) {
    return DrawOptionsError.tooManySeeded;
  }
  final teams = teamIds.toSet();
  if (seeded.any((id) => !teams.contains(id))) {
    return DrawOptionsError.unknownTeam;
  }
  return null;
}

/// The letter of a group by its zero-based [index]: 0 is 'A', 15 is 'P'.
///
/// Throws a [RangeError] outside 0 to 15 (the design names groups 'A' to 'P').
String groupName(int index) {
  RangeError.checkValueInInterval(index, 0, _groupLetters.length - 1, 'index');
  return _groupLetters[index];
}
