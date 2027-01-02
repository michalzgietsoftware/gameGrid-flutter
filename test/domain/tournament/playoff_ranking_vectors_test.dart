import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:game_grid/domain/standings/compute_standings.dart';
import 'package:game_grid/domain/tournament/bracket.dart';
import 'package:game_grid/domain/tournament/bracket_builder.dart';
import 'package:game_grid/domain/tournament/group_ranking.dart';
import 'package:game_grid/domain/tournament/qualification.dart';
import 'package:game_grid/models/match.dart';
import 'package:game_grid/models/set_scores.dart';
import 'package:game_grid/models/team.dart';

/// The shared vectors of S157 (`test/contract/playoff_ranking_vectors.json`): the Dart domain (S147 `rankGroup` and
/// `playoffQualifiers`, S148 `buildBracket`) must give the order, the blocking ties and the bracket the file says.
/// `integration_test_db/playoff_parity_test.dart` checks the SQL (`playoff_ranking`, `generate_playoff_bracket`)
/// against the same file on the local stack.
const vectorsPath = 'test/contract/playoff_ranking_vectors.json';

/// The outcome of one vector case as plain JSON values:
/// `order` (tiers of tied teams, best first, each tier by lower-cased name), `blocking` (the tied
/// teams of every blocking tie, sorted) and `bracket` (one string per node, null while a tie blocks).
Map<String, Object?> computeOutcome(Map<String, dynamic> vector) {
  final teamKeys = (vector['teams'] as List).cast<String>();
  final teams = [
    for (final key in teamKeys) Team(id: key, leagueId: 'league', name: key),
  ];
  final matches = <Match>[];
  for (final raw in (vector['matches'] as List).cast<Map<String, dynamic>>()) {
    final score = (raw['score'] as String).split(':').map(int.parse).toList();
    final sets = raw['sets'] as List?;
    matches.add(
      Match(
        id: 'm${matches.length}',
        scheduledAt: DateTime.utc(2027, 1, 1),
        status: MatchStatus.finished,
        homeTeam: MatchTeam(
          id: raw['home'] as String,
          name: raw['home'] as String,
        ),
        awayTeam: MatchTeam(
          id: raw['away'] as String,
          name: raw['away'] as String,
        ),
        homeScore: score[0],
        awayScore: score[1],
        setScores: sets == null
            ? null
            : SetScores(
                sets: [
                  for (final set in sets.cast<String>())
                    SetScore(
                      home: int.parse(set.split(':')[0]),
                      away: int.parse(set.split(':')[1]),
                    ),
                ],
              ),
      ),
    );
  }
  final tieOrder = ((vector['tie_order'] as List?) ?? const []).cast<String>();
  final ranked = rankGroup(
    computeStandings(teams, matches),
    matches,
    manualRanks: {for (var i = 0; i < tieOrder.length; i++) tieOrder[i]: i + 1},
  );

  final order = <List<String>>[];
  for (final row in ranked) {
    if (!row.equalToPrevious) order.add([]);
    order.last.add(row.row.teamId);
  }
  final result = playoffQualifiers(ranked, vector['qualifiers'] as int);
  final blocking = [
    for (final tie in result.blockingTies) ([...tie]..sort()),
  ]..sort((a, b) => a.first.compareTo(b.first));
  List<String>? bracket;
  if (blocking.isEmpty) {
    final built = buildBracket(
      result.seeds,
      thirdPlace: vector['third_place'] as bool,
    );
    bracket = sortedNodeStrings([
      for (final node in built.nodes) nodeString(node),
    ]);
  }
  return {'order': order, 'blocking': blocking, 'bracket': bracket};
}

/// `main 1:2 table:4=D v table:5=E next=2:1:away loser=2:1:home`, the form both sides compare.
String nodeString(BracketNode node) {
  String side(String source, String? team) =>
      team == null ? source : '$source=$team';
  String link(BracketLink? link) =>
      link == null ? '-' : '${link.$1}:${link.$2}:${link.$3.name}';
  final kind = node.kind == NodeKind.main ? 'main' : 'third_place';
  return '$kind ${node.round}:${node.position} '
      '${side(node.homeSource, node.homeTeamId)} v '
      '${side(node.awaySource, node.awayTeamId)} '
      'next=${link(node.next)} loser=${link(node.loserNext)}';
}

/// Main nodes by round and position, then the third place node (the order the SQL test uses too).
List<String> sortedNodeStrings(List<String> nodes) {
  int key(String node) {
    final parts = node.split(' ');
    final at = parts[1].split(':');
    return (parts[0] == 'main' ? 0 : 1000000) +
        int.parse(at[0]) * 1000 +
        int.parse(at[1]);
  }

  return [...nodes]..sort((a, b) => key(a).compareTo(key(b)));
}

void main() {
  final file =
      jsonDecode(File(vectorsPath).readAsStringSync()) as Map<String, dynamic>;
  final cases = (file['cases'] as List).cast<Map<String, dynamic>>();

  test('the vector file has cases with unique names', () {
    expect(cases.length, greaterThanOrEqualTo(40));
    expect({for (final c in cases) c['name']}.length, cases.length);
  });

  test('the vectors cover blocking ties, manual orders, byes and the third place node', () {
    final expected = [
      for (final c in cases) c['expected'] as Map<String, dynamic>,
    ];
    expect(expected.any((e) => (e['blocking'] as List).isNotEmpty), isTrue);
    expect(expected.any((e) => (e['blocking'] as List).isEmpty), isTrue);
    expect(cases.any((c) => c.containsKey('tie_order')), isTrue);
    expect(
      expected.any(
        (e) =>
            e['bracket'] != null &&
            (e['bracket'] as List).any(
              (n) => (n as String).contains(' v bye '),
            ),
      ),
      isTrue,
    );
    expect(
      expected.any(
        (e) =>
            e['bracket'] != null &&
            (e['bracket'] as List).any(
              (n) => (n as String).startsWith('third_place'),
            ),
      ),
      isTrue,
    );
  });

  for (final vector in cases) {
    test('${vector['name']}: order, blocking ties and bracket', () {
      final outcome = computeOutcome(vector);
      final expected = vector['expected'] as Map<String, dynamic>;
      expect(outcome['order'], expected['order'], reason: 'order');
      expect(
        outcome['blocking'],
        expected['blocking'],
        reason: 'blocking ties',
      );
      expect(outcome['bracket'], expected['bracket'], reason: 'bracket');
    });
  }
}
