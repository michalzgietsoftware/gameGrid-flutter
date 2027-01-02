/// Playoff parity (S157): the SQL ranking and bracket (`playoff_ranking`, `generate_playoff_bracket`) must give the order, the
/// blocking ties and the bracket that the Dart domain gives for every case of `test/contract/playoff_ranking_vectors.json`
/// (`test/domain/tournament/playoff_ranking_vectors_test.dart` checks the Dart side against the same expectations). Runs against
/// the local stack only (tag `integration`, scripts/run_db_tests.sh).
///
/// One league per case: teams named by the case keys, the playoff stage with `auto_generate` off, the regular matches finished
/// one by one (so the automation trigger sees the same state in the end), the owner's tie order through `set_manual_ranks`.
@Tags(['integration'])
library;

import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../test/domain/tournament/playoff_ranking_vectors_test.dart'
    show sortedNodeStrings;
import 'db_test_support.dart';

void main() {
  late DbTestEnv env;
  var setUpDone = false;
  late DbTestUser owner;
  final leagueIds = <String>[];
  late List<Map<String, dynamic>> cases;

  setUpAll(() async {
    final candidates = [
      File('../test/contract/playoff_ranking_vectors.json'),
      File('test/contract/playoff_ranking_vectors.json'),
    ];
    final file = candidates.firstWhere((f) => f.existsSync());
    cases =
        ((jsonDecode(file.readAsStringSync()) as Map<String, dynamic>)['cases']
                as List)
            .cast<Map<String, dynamic>>();
    env = DbTestEnv.load();
    owner = await createUser(env, 'playoff');
    setUpDone = true;
  });

  tearDownAll(() async {
    if (setUpDone) {
      await removeLeagues(owner, leagueIds);
      await deleteProfile(owner);
    }
  });

  test(
    'every vector gives the same order, blocking ties and bracket in SQL',
    () async {
      final failures = <String>[];
      for (final vector in cases) {
        try {
          await _checkCase(owner, vector, leagueIds);
        } on TestFailure catch (e) {
          failures.add('${vector['name']}: ${e.message}');
        }
      }
      expect(failures, isEmpty, reason: failures.join('\n'));
    },
    timeout: const Timeout(Duration(minutes: 10)),
  );
}

Future<void> _checkCase(
  DbTestUser owner,
  Map<String, dynamic> vector,
  List<String> leagueIds,
) async {
  final keys = (vector['teams'] as List).cast<String>();
  final leagueId = await insertLeague(
    owner,
    name: 'S157 ${vector['name']} $runTag',
    isPublic: false,
  );
  leagueIds.add(leagueId);
  final ids = await insertTeams(owner, leagueId, keys);

  // A case whose finished scores are all best of 3 (nobody has 3 sets) runs in a league with the best of 3 rules (S158):
  // the league rules are one object and freeze with the first match, so a case never mixes the formats.
  final allBestOf3 = (vector['matches'] as List)
      .cast<Map<String, dynamic>>()
      .every(
        (m) =>
            (m['score'] as String).split(':').every((n) => int.parse(n) <= 2),
      );
  if (allBestOf3) {
    await owner.client
        .from('leagues')
        .update({
          'match_rules': {'format_version': 1, 'sets_to_win': 2},
        })
        .eq('id', leagueId);
  }
  final idOf = {for (var i = 0; i < keys.length; i++) keys[i]: ids[i]};
  final keyOf = {for (final entry in idOf.entries) entry.value: entry.key};

  await owner.client.rpc(
    'configure_stage',
    params: {
      'p_league_id': leagueId,
      'p_kind': 'knockout',
      'p_settings': {
        'playoff_qualifiers': vector['qualifiers'],
        'third_place_match': vector['third_place'],
        'auto_generate': false,
      },
    },
  );

  for (final raw in (vector['matches'] as List).cast<Map<String, dynamic>>()) {
    final matchId = await insertMatch(
      owner,
      leagueId,
      idOf[raw['home']]!,
      idOf[raw['away']]!,
    );
    final score = (raw['score'] as String).split(':').map(int.parse).toList();
    final sets = raw['sets'] as List?;
    await owner.client
        .from('matches')
        .update({
          'home_score': score[0],
          'away_score': score[1],
          if (sets != null)
            'set_scores': {
              'sets': [
                for (final set in sets.cast<String>())
                  {
                    'home': int.parse(set.split(':')[0]),
                    'away': int.parse(set.split(':')[1]),
                  },
              ],
            },
          'status': 'FINISHED',
        })
        .eq('id', matchId);
  }

  final tieOrder = ((vector['tie_order'] as List?) ?? const []).cast<String>();
  if (tieOrder.isNotEmpty) {
    await owner.client.rpc(
      'set_manual_ranks',
      params: {
        'p_league_id': leagueId,
        'p_scope': 'playoff',
        'p_ranks': [
          for (var i = 0; i < tieOrder.length; i++)
            {'team_id': idOf[tieOrder[i]], 'rank': i + 1},
        ],
      },
    );
  }

  final expected = vector['expected'] as Map<String, dynamic>;
  final rows = (await owner.client.rpc(
    'playoff_ranking',
    params: {'p_league_id': leagueId},
  ) as List).cast<Map<String, dynamic>>();

  final order = <List<String>>[];
  for (final row in rows) {
    if (row['equal_to_previous'] != true) order.add([]);
    order.last.add(keyOf[row['team_id']]!);
  }
  expect(order, expected['order'], reason: 'order');

  final blocking = <List<String>>[];
  var tier = <String>[];
  var tierBlocking = false;
  for (final row in rows) {
    if (row['equal_to_previous'] != true) {
      if (tierBlocking) blocking.add([...tier]..sort());
      tier = [];
      tierBlocking = row['blocking'] == true;
    }
    tier.add(keyOf[row['team_id']]!);
  }
  if (tierBlocking) blocking.add([...tier]..sort());
  blocking.sort((a, b) => a.first.compareTo(b.first));
  expect(blocking, expected['blocking'], reason: 'blocking ties');

  if (expected['bracket'] == null) {
    await expectLater(
      owner.client.rpc(
        'generate_playoff_bracket',
        params: {'p_league_id': leagueId},
      ),
      throwsA(
        isA<PostgrestException>().having(
          (e) => e.message,
          'message',
          contains('playoff_tie_blocks'),
        ),
      ),
    );
    final nodes = await owner.client
        .from('bracket_nodes')
        .select('id, league_stages!inner(league_id)')
        .eq('league_stages.league_id', leagueId);
    expect(nodes, isEmpty, reason: 'a blocked playoff writes no node');
    return;
  }

  final generated = await owner.client.rpc(
    'generate_playoff_bracket',
    params: {'p_league_id': leagueId},
  ) as Map<String, dynamic>;
  final nodeRows =
      (await owner.client
              .from('bracket_nodes')
              .select()
              .eq('stage_id', generated['stage_id'] as String))
          as List;
  final nodes = nodeRows.cast<Map<String, dynamic>>();
  final at = {
    for (final n in nodes) n['id'] as String: '${n['round']}:${n['position']}',
  };
  String side(Map<String, dynamic> n, String which) {
    final team = n['${which}_team_id'] as String?;
    final source = n['${which}_source'] as String;
    return team == null ? source : '$source=${keyOf[team]}';
  }

  String link(Map<String, dynamic> n, String prefix) {
    final target = n['${prefix}node_id'] as String?;
    return target == null ? '-' : '${at[target]}:${n['${prefix}slot']}';
  }

  final actual = sortedNodeStrings([
    for (final n in nodes)
      '${n['kind']} ${n['round']}:${n['position']} ${side(n, 'home')} v ${side(n, 'away')} '
          'next=${link(n, 'next_')} loser=${link(n, 'loser_next_')}',
  ]);
  expect(actual, expected['bracket'], reason: 'bracket');
}
