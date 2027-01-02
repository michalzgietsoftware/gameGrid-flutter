import '../../domain/tournament/bracket.dart';
import '../../domain/tournament/bracket_labels.dart';
import '../../l10n/generated/app_localizations.dart';

/// What a node card shows (S153). The page maps its data (S155) to one of these.
enum BracketNodeState { placeholder, bye, scheduled, live, finished, walkover }

/// One team row of a node: a resolved team, or only the placeholder [source] code of the slot.
class BracketSideView {
  const BracketSideView({
    required this.source,
    this.teamName,
    this.logoUrl,
    this.sets,
    this.isWinner = false,
  });

  /// The S148 source code of the slot (`seed:3`, `winner:1:2`, `bye`, ...); labels an empty slot.
  final String source;

  /// The team name once the slot holds a team; null while only the placeholder is known.
  final String? teamName;
  final String? logoUrl;

  /// Sets won; null before the match has a score.
  final int? sets;

  /// The side that won the match (shown in bold with a check mark, never by colour alone).
  final bool isWinner;
}

/// View data of one bracket node: the S148 position, both sides and the match state.
class BracketNodeView {
  const BracketNodeView({
    required this.round,
    required this.position,
    required this.home,
    required this.away,
    required this.state,
    this.kind = NodeKind.main,
    this.matchId,
    this.scheduledAt,
    this.court,
  });

  /// 1 = first round; the third place node carries the round of the final.
  final int round;

  /// 1-based position within the round.
  final int position;
  final NodeKind kind;
  final BracketSideView home;
  final BracketSideView away;
  final BracketNodeState state;

  /// The match of this node; null for placeholders and byes (not tappable).
  final String? matchId;
  final DateTime? scheduledAt;
  final String? court;

  /// True when tapping the card opens a match.
  bool get hasMatch =>
      matchId != null &&
      state != BracketNodeState.placeholder &&
      state != BracketNodeState.bye;
}

/// The l10n title of a round with [placesLeft] places (2 final ... 64); see [roundName].
String bracketRoundTitle(AppLocalizations l, int placesLeft) =>
    switch (roundName(placesLeft)) {
      RoundName.final_ => l.bracketRoundFinal,
      RoundName.semifinal => l.bracketRoundSemifinal,
      RoundName.quarterfinal => l.bracketRoundQuarterfinal,
      RoundName.roundOf16 ||
      RoundName.roundOf32 ||
      RoundName.roundOf64 => l.bracketRoundOf(placesLeft, placesLeft ~/ 2),
      RoundName.thirdPlace => l.bracketThirdPlace,
    };

/// True when [round] / [position] name a main node of a bracket of [size] places.
bool _isMainNode(int size, int round, int position) =>
    round >= 1 &&
    position >= 1 &&
    size >> (round - 1) >= 2 &&
    position <= size >> round;

/// True when the round has one match only (the final), which carries no number in its name.
bool _isSingleRound(int size, int round) => size >> (round - 1) == 2;

/// The title of [round] of a bracket of [size] places; the third place node is its own round.
String bracketColumnTitle(
  AppLocalizations l,
  int size,
  int round, {
  NodeKind kind = NodeKind.main,
}) => kind == NodeKind.thirdPlace
    ? l.bracketThirdPlace
    : bracketRoundTitle(l, size >> (round - 1));

/// The full name of one main match, for example "Quarterfinal 2"; the final has no number.
String bracketMatchName(AppLocalizations l, int size, int round, int position) {
  final title = bracketColumnTitle(l, size, round);
  return _isSingleRound(size, round)
      ? title
      : l.bracketMatchName(title, position);
}

/// The short code of one main match for the cards, for example "QF2" (EN) or "ĆF2" (PL).
String bracketMatchCode(
  AppLocalizations l,
  int size,
  int round,
  int position,
) => l.bracketMatchCode(roundName(size >> (round - 1)).key, position);

/// The English ordinal class of [n] for the ICU `ord` select of the short texts: `one` (1st, 21st),
/// `two` (2nd, 22nd), `few` (3rd, 23rd), else `other` (4th, 11th to 13th); Polish ignores it.
String _ordinalClass(int n) {
  if (n % 100 >= 11 && n % 100 <= 13) return 'other';
  return switch (n % 10) {
    1 => 'one',
    2 => 'two',
    3 => 'few',
    _ => 'other',
  };
}

/// The l10n text of a source [code] (S148 [nodeLabel]); an unknown or out-of-range code is shown
/// as it is. With [short] every placeholder uses its short card form ("Winner QF2", "A1",
/// "Best 3rd #2") so the number or letter fits on a card; otherwise the full name.
String bracketSourceLabel(
  AppLocalizations l,
  int size,
  String code, {
  bool short = false,
}) {
  final PlaceholderLabel label;
  try {
    label = nodeLabel(code);
  } on FormatException {
    return code;
  }
  String match(int round, int position) => short
      ? bracketMatchCode(l, size, round, position)
      : bracketMatchName(l, size, round, position);
  return switch (label) {
    ByeLabel() => l.bracketBye,
    SeedLabel(:final seed) =>
      short ? l.bracketSeedShort(seed) : l.bracketSeed(seed),
    TablePlaceLabel(:final place) =>
      short
          ? l.bracketTablePlaceShort(place, _ordinalClass(place))
          : l.bracketTablePlace(place),
    GroupRankLabel(:final group, :final rank) =>
      short
          ? l.bracketGroupPlaceShort(rank, group)
          : l.bracketGroupPlace(rank, group),
    BestRankLabel(:final rank, :final index) =>
      short
          ? l.bracketBestPlaceShort(rank, _ordinalClass(rank), index)
          : l.bracketBestPlace(rank, index),
    WinnerLabel(:final round, :final position) =>
      _isMainNode(size, round, position)
          ? l.bracketWinnerOf(match(round, position))
          : code,
    LoserLabel(:final round, :final position) =>
      _isMainNode(size, round, position)
          ? l.bracketLoserOf(match(round, position))
          : code,
  };
}

/// The text of one row: the team name, else the placeholder label of its source ([short] as in
/// [bracketSourceLabel]).
String bracketSideLabel(
  AppLocalizations l,
  int size,
  BracketSideView side, {
  bool short = false,
}) => side.teamName ?? bracketSourceLabel(l, size, side.source, short: short);

/// The state word of a node for the screen reader label.
String bracketStateWord(AppLocalizations l, BracketNodeState state) =>
    switch (state) {
      BracketNodeState.placeholder => l.matchPlanned,
      BracketNodeState.bye => l.bracketBye,
      BracketNodeState.scheduled => l.matchPlanned,
      BracketNodeState.live => l.matchStatusLive,
      BracketNodeState.finished => l.matchFinished,
      BracketNodeState.walkover => l.walkoverBadge,
    };

/// The screen reader label of one node: "Quarterfinal 2: Team A 3, Team B 1, finished".
String bracketNodeSemantics(
  AppLocalizations l,
  int size,
  BracketNodeView node,
) {
  String sets(BracketSideView s) => s.sets?.toString() ?? '-';
  return l.bracketNodeSemantics(
    bracketColumnTitle(l, size, node.round, kind: node.kind),
    node.position,
    bracketSideLabel(l, size, node.home),
    sets(node.home),
    bracketSideLabel(l, size, node.away),
    sets(node.away),
    bracketStateWord(l, node.state).toLowerCase(),
  );
}
