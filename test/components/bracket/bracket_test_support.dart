import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:game_grid/components/bracket/bracket_node_card.dart';
import 'package:game_grid/components/bracket/bracket_node_view.dart';
import 'package:game_grid/domain/tournament/bracket.dart';
import 'package:game_grid/domain/tournament/bracket_builder.dart';
import 'package:game_grid/domain/tournament/qualification.dart';

import '../../helpers/pump_app.dart';
import '../../helpers/test_dependencies.dart';

/// The bracket of [count] seeds as view data. [finishedRounds] rounds from round 1 are finished
/// (the odd positions only when the node has both teams); other nodes with two teams are
/// scheduled, the rest placeholders.
List<BracketNodeView> bracketNodes(int count, {int finishedRounds = 0}) {
  final bracket = buildBracket([
    for (var i = 1; i <= count; i++)
      SeedEntry(teamId: 'Team $i', source: 'seed:$i'),
  ]);
  return [for (final n in bracket.nodes) _bracketView(n, finishedRounds)];
}

BracketNodeView _bracketView(BracketNode n, int finishedRounds) {
  final id = 'm-${n.round}-${n.position}';
  if (n.isBye) {
    return BracketNodeView(
      round: n.round,
      position: n.position,
      home: BracketSideView(source: n.homeSource, teamName: n.homeTeamId),
      away: BracketSideView(source: n.awaySource, teamName: n.awayTeamId),
      state: BracketNodeState.bye,
    );
  }
  final ready = n.homeTeamId != null && n.awayTeamId != null;
  final done = ready && n.round <= finishedRounds;
  return BracketNodeView(
    round: n.round,
    position: n.position,
    kind: n.kind,
    home: BracketSideView(
      source: n.homeSource,
      teamName: n.homeTeamId,
      sets: done ? 3 : null,
      isWinner: done,
    ),
    away: BracketSideView(
      source: n.awaySource,
      teamName: n.awayTeamId,
      sets: done ? 1 : null,
    ),
    state: !ready
        ? BracketNodeState.placeholder
        : done
        ? BracketNodeState.finished
        : BracketNodeState.scheduled,
    matchId: ready ? id : null,
    scheduledAt: ready ? DateTime(2027, 6, 5, 10, 30) : null,
    court: ready ? '2' : null,
  );
}

void bracketSurface(WidgetTester tester, Size size) {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
}

Future<void> bracketPump(
  WidgetTester tester,
  Widget child, {
  Locale locale = const Locale('en'),
}) async {
  await pumpApp(
    tester,
    Scaffold(body: child),
    deps: testAppDependencies(),
    locale: locale,
  );
  await tester.pumpAndSettle();
}

Finder bracketCard(int round, int position) => find.byWidgetPredicate(
  (w) =>
      w is BracketNodeCard &&
      w.node.kind == NodeKind.main &&
      w.node.round == round &&
      w.node.position == position,
);

/// One hand-made node (default: the first node of round 1, seeds 1 and 2, with a match).
BracketNodeView customNode({
  int round = 1,
  int position = 1,
  NodeKind kind = NodeKind.main,
  BracketNodeState state = BracketNodeState.scheduled,
  String home = 'seed:1',
  String away = 'seed:2',
  bool teams = true,
  String? matchId = 'id-x',
  DateTime? scheduledAt,
  String? court,
  int? homeSets,
  int? awaySets,
}) => BracketNodeView(
  round: round,
  position: position,
  kind: kind,
  home: BracketSideView(
    source: home,
    teamName: teams ? 'Home' : null,
    sets: homeSets,
    isWinner: homeSets != null && awaySets != null && homeSets > awaySets,
  ),
  away: BracketSideView(
    source: away,
    teamName: teams ? 'Away' : null,
    sets: awaySets,
  ),
  state: state,
  matchId: matchId,
  scheduledAt: scheduledAt,
  court: court,
);
