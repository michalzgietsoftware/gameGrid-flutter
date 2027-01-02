import 'dart:ui' show SemanticsAction;

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:game_grid/components/bracket/bracket_node_card.dart';
import 'package:game_grid/components/bracket/bracket_node_view.dart';
import 'package:game_grid/components/bracket/bracket_view.dart';
import 'package:game_grid/domain/tournament/bracket.dart';

import '../../helpers/bundled_fonts.dart';
import 'bracket_test_support.dart';

/// The cards of the bracket view (S153): state texts, winner marks, taps and semantics labels.
void main() {
  setUpAll(loadBundledRoboto);

  final at = DateTime(2027, 6, 5, 10, 30);

  Future<void> pumpOne(
    WidgetTester tester,
    List<BracketNodeView> nodes, {
    int size = 8,
    void Function(String)? onOpenMatch,
  }) async {
    bracketSurface(tester, const Size(1400, 1000));
    await bracketPump(
      tester,
      BracketView(size: size, nodes: nodes, onOpenMatch: onOpenMatch),
    );
  }

  group('card content', () {
    testWidgets('the winner row is bold with a check, the other is not', (
      tester,
    ) async {
      await pumpOne(tester, bracketNodes(8, finishedRounds: 1));

      final card = bracketCard(1, 1);
      expect(
        find.descendant(of: card, matching: find.byIcon(Icons.check)),
        findsOneWidget,
      );
      Text row(String name) => tester.widget<Text>(
        find.descendant(of: card, matching: find.text(name)),
      );
      expect(row('Team 1').style?.fontWeight, FontWeight.w700);
      expect(row('Team 8').style?.fontWeight, FontWeight.w400);
    });

    testWidgets('a scheduled card shows time and court', (tester) async {
      await pumpOne(tester, [
        customNode(scheduledAt: at, court: '2'),
        for (final n in bracketNodes(8))
          if (!(n.round == 1 && n.position == 1)) n,
      ]);

      final card = bracketCard(1, 1);
      expect(
        find.descendant(of: card, matching: find.text('10:30 · Court 2')),
        findsOneWidget,
      );
    });

    testWidgets('a live card says Live in bold, with the court', (
      tester,
    ) async {
      await pumpOne(tester, [
        customNode(state: BracketNodeState.live, court: '3'),
      ], size: 2);

      final footer = find.descendant(
        of: bracketCard(1, 1),
        matching: find.text('Live · Court 3'),
      );
      expect(footer, findsOneWidget);
      expect(tester.widget<Text>(footer).style?.fontWeight, FontWeight.w700);
    });

    testWidgets('a bye card shows Bye, no time and no court', (tester) async {
      await pumpOne(tester, [
        customNode(
          state: BracketNodeState.bye,
          away: 'bye',
          teams: false,
          matchId: null,
          scheduledAt: at,
          court: '4',
        ),
      ], size: 2);

      final card = bracketCard(1, 1);
      expect(find.descendant(of: card, matching: find.text('Bye')), findsOne);
      expect(
        find.descendant(of: card, matching: find.textContaining(':')),
        findsNothing,
      );
      expect(
        find.descendant(of: card, matching: find.textContaining('Court')),
        findsNothing,
      );
    });
  });

  group('taps', () {
    testWidgets('a placeholder and a bye with a match id are not tappable', (
      tester,
    ) async {
      final opened = <String>[];
      final handle = tester.ensureSemantics();
      await pumpOne(
        tester,
        [
          customNode(
            state: BracketNodeState.placeholder,
            teams: false,
            matchId: 'ph',
          ),
          customNode(
            position: 2,
            state: BracketNodeState.bye,
            teams: false,
            matchId: 'bye',
          ),
        ],
        size: 4,
        onOpenMatch: opened.add,
      );

      for (final p in [1, 2]) {
        await tester.tap(bracketCard(1, p));
        final data = tester.getSemantics(bracketCard(1, p)).getSemanticsData();
        expect(data.hasAction(SemanticsAction.tap), isFalse);
        expect(data.flagsCollection.isButton, isFalse);
      }
      expect(opened, isEmpty);
      handle.dispose();
    });

    testWidgets('a node with a match but no onOpenMatch is no button', (
      tester,
    ) async {
      final handle = tester.ensureSemantics();
      await pumpOne(tester, [customNode()], size: 2);

      await tester.tap(bracketCard(1, 1));
      expect(tester.takeException(), isNull);
      final data = tester.getSemantics(bracketCard(1, 1)).getSemanticsData();
      expect(data.hasAction(SemanticsAction.tap), isFalse);
      expect(data.flagsCollection.isButton, isFalse);
      handle.dispose();
    });
  });

  group('layout guards', () {
    testWidgets('an out-of-range position draws no card and does not throw', (
      tester,
    ) async {
      await pumpOne(tester, [
        customNode(),
        customNode(position: 5),
        customNode(round: 4),
        customNode(round: 0),
      ]);

      expect(tester.takeException(), isNull);
      expect(find.byType(BracketNodeCard), findsOneWidget);
    });

    testWidgets('a source code of an unknown round is shown as it is', (
      tester,
    ) async {
      await pumpOne(tester, [
        customNode(
          state: BracketNodeState.placeholder,
          teams: false,
          home: 'winner:4:1',
          away: 'xyz',
          matchId: null,
        ),
      ]);

      expect(tester.takeException(), isNull);
      expect(find.text('winner:4:1'), findsOneWidget);
      expect(find.text('xyz'), findsOneWidget);
    });

    testWidgets('the card follows the text scale only up to 1.3', (
      tester,
    ) async {
      tester.platformDispatcher.textScaleFactorTestValue = 2.0;
      addTearDown(tester.platformDispatcher.clearAllTestValues);
      await pumpOne(tester, bracketNodes(8));

      final element = tester.element(
        find.descendant(of: bracketCard(1, 1), matching: find.text('Team 1')),
      );
      expect(MediaQuery.textScalerOf(element).scale(10), closeTo(13, 0.001));
      expect(tester.takeException(), isNull);
    });

    testWidgets('the third place caption stays above its card at scale 2', (
      tester,
    ) async {
      tester.platformDispatcher.textScaleFactorTestValue = 2.0;
      addTearDown(tester.platformDispatcher.clearAllTestValues);
      await pumpOne(tester, bracketNodes(8));

      final caption = tester.getRect(find.text('Third place match'));
      final card = tester.getRect(
        find.byWidgetPredicate(
          (w) => w is BracketNodeCard && w.node.kind == NodeKind.thirdPlace,
        ),
      );
      expect(caption.bottom, lessThanOrEqualTo(card.top));
    });
  });

  group('semantics', () {
    testWidgets('one label per state, the third place card named', (
      tester,
    ) async {
      final handle = tester.ensureSemantics();
      await pumpOne(tester, [
        customNode(state: BracketNodeState.live),
        customNode(position: 2, state: BracketNodeState.walkover),
        customNode(
          position: 3,
          state: BracketNodeState.bye,
          away: 'bye',
          teams: false,
        ),
        customNode(
          position: 4,
          state: BracketNodeState.finished,
          homeSets: 3,
          awaySets: 1,
        ),
        customNode(
          round: 3,
          kind: NodeKind.thirdPlace,
          state: BracketNodeState.placeholder,
          teams: false,
          home: 'loser:2:1',
          away: 'loser:2:2',
          matchId: null,
        ),
      ]);

      String label(Finder f) => tester.getSemantics(f).label;
      expect(label(bracketCard(1, 1)), 'Quarterfinal 1: Home -, Away -, live');
      expect(label(bracketCard(1, 2)), 'Quarterfinal 2: Home -, Away -, w.o.');
      expect(label(bracketCard(1, 3)), 'Quarterfinal 3: Seed 1 -, Bye -, bye');
      expect(
        label(bracketCard(1, 4)),
        'Quarterfinal 4: Home 3, Away 1, finished',
      );
      expect(
        label(
          find.byWidgetPredicate(
            (w) => w is BracketNodeCard && w.node.kind == NodeKind.thirdPlace,
          ),
        ),
        'Third place match 1: Loser Semifinal 1 -, Loser Semifinal 2 -, planned',
      );
      handle.dispose();
    });
  });
}
