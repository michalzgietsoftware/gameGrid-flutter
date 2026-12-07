/// One set of a match: points of the home and the away team (0-99, enforced by the database).
class SetScore {
  const SetScore({required this.home, required this.away});

  factory SetScore.fromJson(Map<String, dynamic> json) =>
      SetScore(home: json['home'] as int, away: json['away'] as int);

  final int home;
  final int away;

  Map<String, dynamic> toJson() => {'home': home, 'away': away};

  @override
  bool operator ==(Object other) =>
      other is SetScore && other.home == home && other.away == away;

  @override
  int get hashCode => Object.hash(home, away);

  @override
  String toString() => 'SetScore($home:$away)';
}

/// Set-by-set scores of a match (`matches.set_scores`, format `{"sets": [{"home", "away"}, ...]}`).
///
/// A missing `sets` key reads as no sets. A null `set_scores` column is modelled by the match
/// (`Match.setScores` is null), not by this class.
class SetScores {
  const SetScores({required this.sets});

  factory SetScores.fromJson(Map<String, dynamic> json) => SetScores(
    sets: [
      for (final set in (json['sets'] as List<dynamic>?) ?? const <dynamic>[])
        SetScore.fromJson(set as Map<String, dynamic>),
    ],
  );

  /// The sets in play order.
  final List<SetScore> sets;

  Map<String, dynamic> toJson() => {
    'sets': [for (final set in sets) set.toJson()],
  };

  @override
  bool operator ==(Object other) =>
      other is SetScores && _listEquals(other.sets, sets);

  @override
  int get hashCode => Object.hashAll(sets);

  @override
  String toString() => 'SetScores($sets)';
}

bool _listEquals(List<SetScore> a, List<SetScore> b) {
  if (a.length != b.length) return false;
  for (var i = 0; i < a.length; i++) {
    if (a[i] != b[i]) return false;
  }
  return true;
}
