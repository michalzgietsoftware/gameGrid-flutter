import 'dart:ui' show SemanticsAction;

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:game_grid/components/bracket/bracket_node_card.dart';
import 'package:game_grid/components/bracket/bracket_node_view.dart';
import 'package:game_grid/components/bracket/bracket_view.dart';
import 'package:game_grid/domain/tournament/bracket.dart';

import '../../helpers/bundled_fonts.dart';
import 'bracket_test_support.dart';

void _wide(WidgetTester tester) =>
    bracketSurface(tester, const Size(1400, 900));

void main() {
  setUpAll(loadBundledRoboto);

  group('layout', () {
    for (final size in [2, 4, 8, 16, 32, 64]) {
      testWidgets('size $size: log2(size) columns, nodes centred on feeders', (
        tester,
      ) async {
        bracketSurface(tester, const Size(1400, 4000));
        await bracketPump(
          tester,
          BracketView(size: size, nodes: bracketNodes(size)),
        );

        var rounds = 0;
        while (1 << rounds < size) {
          rounds++;
        }
        final cards = tester.widgetList<BracketNodeCard>(
          find.byType(BracketNodeCard),
        );
        // size - 1 main nodes, plus the third place node buildBracket adds from 4 seeds.
        final thirdPlace = size >= 4 ? 1 : 0;
        expect(cards.length, size - 1 + thirdPlace);
        final columns = {
          for (final c in cards.where((c) => c.node.kind == NodeKind.main))
            tester.getTopLeft(find.byWidget(c)).dx.round(),
        };
        expect(columns.length, rounds);
        for (var r = 2; r <= rounds; r++) {
          for (var p = 1; p <= size >> r; p++) {
            final node = tester.getCenter(bracketCard(r, p)).dy;
            final a = tester.getCenter(bracketCard(r - 1, 2 * p - 1)).dy;
            final b = tester.getCenter(bracketCard(r - 1, 2 * p)).dy;
            expect(node, closeTo((a + b) / 2, 0.001));
          }
        }
      });
    }

    testWidgets('round titles and the third place match are shown', (
      tester,
    ) async {
      bracketSurface(tester, const Size(1400, 1000));
      await bracketPump(tester, BracketView(size: 8, nodes: bracketNodes(8)));

      expect(find.text('Quarterfinal'), findsOneWidget);
      expect(find.text('Semifinal'), findsOneWidget);
      expect(find.text('Final'), findsOneWidget);
      // The caption above the third place card, and the card of the node itself.
      expect(find.text('Third place match'), findsOneWidget);
      expect(
        find.byWidgetPredicate(
          (w) => w is BracketNodeCard && w.node.kind == NodeKind.thirdPlace,
        ),
        findsOneWidget,
      );
    });

    testWidgets('wide surfaces do not use the zoom viewer', (tester) async {
      bracketSurface(tester, const Size(1400, 1000));
      await bracketPump(tester, BracketView(size: 8, nodes: bracketNodes(8)));

      expect(find.byType(InteractiveViewer), findsNothing);
    });

    for (final size in [32, 64]) {
      testWidgets(
        '1400x900 body, size $size: no overflow, round 1 end reachable',
        (tester) async {
          _wide(tester);
          await bracketPump(
            tester,
            BracketView(size: size, nodes: bracketNodes(size)),
          );

          expect(tester.takeException(), isNull);
          final last = bracketCard(1, size ~/ 2);
          await tester.ensureVisible(last);
          await tester.pumpAndSettle();
          expect(tester.takeException(), isNull);
          final rect = tester.getRect(last);
          expect(rect.bottom, lessThanOrEqualTo(900));
          expect(rect.top, greaterThanOrEqualTo(0));
        },
      );
    }
  });

  group('byes', () {
    testWidgets('5 teams: three bye cards, no time, seeds already in round 2', (
      tester,
    ) async {
      bracketSurface(tester, const Size(1400, 1000));
      final nodes = bracketNodes(5);
      await bracketPump(tester, BracketView(size: 8, nodes: nodes));

      final byes = nodes.where((n) => n.state == BracketNodeState.bye);
      expect(byes.length, 3);
      for (final n in byes) {
        final card = bracketCard(n.round, n.position);
        expect(
          find.descendant(of: card, matching: find.text('Bye')),
          findsOneWidget,
        );
        expect(
          find.descendant(of: card, matching: find.textContaining(':')),
          findsNothing,
        );
      }
      final round2 = nodes.where((n) => n.round == 2);
      final facing = [
        for (final n in round2) ...[
          if (n.home.teamName != null) (n, n.home.teamName!),
          if (n.away.teamName != null) (n, n.away.teamName!),
        ],
      ];
      expect(facing.map((e) => e.$2).toSet(), {'Team 1', 'Team 2', 'Team 3'});
      for (final (n, name) in facing) {
        expect(
          find.descendant(
            of: bracketCard(n.round, n.position),
            matching: find.text(name),
          ),
          findsOneWidget,
        );
      }
    });
  });

  group('taps', () {
    testWidgets(
      'a node with a match calls onOpenMatch, a placeholder does not',
      (tester) async {
        bracketSurface(tester, const Size(1400, 1000));
        final opened = <String>[];
        await bracketPump(
          tester,
          BracketView(size: 8, nodes: bracketNodes(8), onOpenMatch: opened.add),
        );

        await tester.tap(bracketCard(1, 2));
        expect(opened, ['m-1-2']);

        await tester.tap(bracketCard(2, 1));
        await tester.tap(bracketCard(3, 1));
        expect(opened, ['m-1-2']);
      },
    );

    testWidgets(
      'only a node with a match has a tap action and reads as a planned label',
      (tester) async {
        bracketSurface(tester, const Size(1400, 1000));
        final handle = tester.ensureSemantics();
        await bracketPump(
          tester,
          BracketView(size: 8, nodes: bracketNodes(8), onOpenMatch: (_) {}),
        );

        expect(
          tester.getSemantics(bracketCard(1, 1)),
          matchesSemantics(
            hasTapAction: true,
            isButton: true,
            hasEnabledState: false,
            label: 'Quarterfinal 1: Team 1 -, Team 8 -, planned',
          ),
        );
        expect(
          tester
              .getSemantics(bracketCard(2, 1))
              .getSemanticsData()
              .hasAction(SemanticsAction.tap),
          isFalse,
        );
        handle.dispose();
      },
    );
  });
}
