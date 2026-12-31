import 'bracket.dart';

/// Round names of a knockout bracket (S148). The UI maps each value to an l10n string.
enum RoundName {
  final_('final'),
  semifinal('semifinal'),
  quarterfinal('quarterfinal'),
  roundOf16('roundOf16'),
  roundOf32('roundOf32'),
  roundOf64('roundOf64'),
  thirdPlace('thirdPlace');

  const RoundName(this.key);

  /// Stable key, usable as part of an l10n key.
  final String key;
}

/// The name of a round with [placesLeft] places (2 final, 4 semifinal, 8 quarterfinal, 16, 32,
/// 64). The third place match is [RoundName.thirdPlace], chosen by the caller from the node kind.
/// Throws [ArgumentError] for any other number.
RoundName roundName(int placesLeft) => switch (placesLeft) {
  2 => RoundName.final_,
  4 => RoundName.semifinal,
  8 => RoundName.quarterfinal,
  16 => RoundName.roundOf16,
  32 => RoundName.roundOf32,
  64 => RoundName.roundOf64,
  _ => throw ArgumentError.value(
    placesLeft,
    'placesLeft',
    'must be 2, 4, 8, 16, 32 or 64',
  ),
};

/// A parsed source code: what the UI shows for a slot without a team.
sealed class PlaceholderLabel {
  const PlaceholderLabel();

  /// The source code this label was parsed from.
  String get code;
}

/// `winner:<round>:<position>`.
class WinnerLabel extends PlaceholderLabel {
  const WinnerLabel(this.round, this.position);
  final int round;
  final int position;
  @override
  String get code => 'winner:$round:$position';
}

/// `loser:<round>:<position>`.
class LoserLabel extends PlaceholderLabel {
  const LoserLabel(this.round, this.position);
  final int round;
  final int position;
  @override
  String get code => 'loser:$round:$position';
}

/// `group:<A-P>:<rank>`.
class GroupRankLabel extends PlaceholderLabel {
  const GroupRankLabel(this.group, this.rank);
  final String group;
  final int rank;
  @override
  String get code => 'group:$group:$rank';
}

/// `best:<rank>:<index>`: the [index]-th best team of [rank] across the groups.
class BestRankLabel extends PlaceholderLabel {
  const BestRankLabel(this.rank, this.index);
  final int rank;
  final int index;
  @override
  String get code => 'best:$rank:$index';
}

/// `table:<place>`: a place of the league table (playoff).
class TablePlaceLabel extends PlaceholderLabel {
  const TablePlaceLabel(this.place);
  final int place;
  @override
  String get code => 'table:$place';
}

/// `seed:<n>`.
class SeedLabel extends PlaceholderLabel {
  const SeedLabel(this.seed);
  final int seed;
  @override
  String get code => 'seed:$seed';
}

/// `bye`.
class ByeLabel extends PlaceholderLabel {
  const ByeLabel();
  @override
  String get code => byeSource;
}

/// A number of a source code: 1 to 999, no leading zero (no real code goes above 64).
final _number = RegExp(r'^[1-9][0-9]{0,2}$');

/// A group name: A to P (at most 16 groups, S145 T4).
final _groupName = RegExp(r'^[A-P]$');

/// Parses a source [code] into a [PlaceholderLabel]. Throws [FormatException] for an unknown or
/// malformed code (numbers 1 to 999 without leading zeros; groups are A to P).
PlaceholderLabel nodeLabel(String code) {
  final parts = code.split(':');
  int? n(int i) {
    if (i >= parts.length) return null;
    final p = parts[i];
    if (!_number.hasMatch(p)) return null;
    return int.parse(p);
  }

  PlaceholderLabel? parsed;
  switch (parts.first) {
    case 'bye':
      if (parts.length == 1) parsed = const ByeLabel();
    case 'seed':
      if (parts.length == 2 && n(1) != null) parsed = SeedLabel(n(1)!);
    case 'table':
      if (parts.length == 2 && n(1) != null) parsed = TablePlaceLabel(n(1)!);
    case 'winner':
      if (parts.length == 3 && n(1) != null && n(2) != null) {
        parsed = WinnerLabel(n(1)!, n(2)!);
      }
    case 'loser':
      if (parts.length == 3 && n(1) != null && n(2) != null) {
        parsed = LoserLabel(n(1)!, n(2)!);
      }
    case 'best':
      if (parts.length == 3 && n(1) != null && n(2) != null) {
        parsed = BestRankLabel(n(1)!, n(2)!);
      }
    case 'group':
      if (parts.length == 3 && _groupName.hasMatch(parts[1]) && n(2) != null) {
        parsed = GroupRankLabel(parts[1], n(2)!);
      }
  }
  if (parsed == null) {
    throw FormatException('Unknown bracket source code', code);
  }
  return parsed;
}
