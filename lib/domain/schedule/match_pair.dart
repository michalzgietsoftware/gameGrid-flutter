/// One scheduled match between two teams, as pairing ids only (no date, no score).
/// Immutable value object; equality is by both ids and home/away order matters.
class MatchPair {
  const MatchPair({required this.homeTeamId, required this.awayTeamId});

  final String homeTeamId;
  final String awayTeamId;

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is MatchPair &&
          other.homeTeamId == homeTeamId &&
          other.awayTeamId == awayTeamId;

  @override
  int get hashCode => Object.hash(homeTeamId, awayTeamId);

  @override
  String toString() => 'MatchPair($homeTeamId vs $awayTeamId)';
}
