import 'standing_row.dart';

/// Sorts standings into table order (S38, legacy RULE-SORT).
///
/// Keys, in priority order:
/// 1. `points`, descending;
/// 2. `setRatio`, descending (infinity for no sets lost, 0 for no sets at all);
/// 3. `teamName`, ascending, compared case-insensitively with `toLowerCase().compareTo`.
///
/// The name compare is plain Unicode code-unit order on lowercased text, not the locale-aware
/// `localeCompare` of the legacy app (Q-13). Polish letters with diacritics such as `ł` or `ą`
/// therefore sort after `z`, not next to their base letters.
///
/// Rows that are equal on all three keys keep their input order (the sort is stable). The
/// input list is not mutated; a new list is returned. An empty list gives an empty list.
List<StandingRow> sortStandings(List<StandingRow> rows) {
  // Dart's List.sort is not guaranteed stable, so the original index breaks the remaining ties.
  final indexed = [for (var i = 0; i < rows.length; i++) (i, rows[i])];
  indexed.sort((a, b) {
    final first = a.$2;
    final second = b.$2;
    final byPoints = second.points.compareTo(first.points);
    if (byPoints != 0) return byPoints;
    final byRatio = second.setRatio.compareTo(first.setRatio);
    if (byRatio != 0) return byRatio;
    final byName = first.teamName.toLowerCase().compareTo(
      second.teamName.toLowerCase(),
    );
    if (byName != 0) return byName;
    return a.$1.compareTo(b.$1);
  });
  return [for (final entry in indexed) entry.$2];
}
