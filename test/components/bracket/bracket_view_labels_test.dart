import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:game_grid/components/bracket/bracket_node_view.dart';
import 'package:game_grid/components/bracket/bracket_view.dart';
import 'package:game_grid/l10n/generated/app_localizations.dart';
import 'package:game_grid/l10n/generated/app_localizations_en.dart';
import 'package:game_grid/l10n/generated/app_localizations_pl.dart';

import '../../helpers/bundled_fonts.dart';
import 'bracket_test_support.dart';

void main() {
  setUpAll(loadBundledRoboto);

  group('labels', () {
    BracketSideView slot(String source) => BracketSideView(source: source);
    final placeholders = [
      BracketNodeView(
        round: 1,
        position: 1,
        home: slot('winner:1:3'),
        away: slot('loser:2:1'),
        state: BracketNodeState.placeholder,
      ),
      BracketNodeView(
        round: 1,
        position: 2,
        home: slot('group:A:1'),
        away: slot('best:3:1'),
        state: BracketNodeState.placeholder,
      ),
      BracketNodeView(
        round: 1,
        position: 3,
        home: slot('table:5'),
        away: slot('seed:3'),
        state: BracketNodeState.placeholder,
      ),
      BracketNodeView(
        round: 1,
        position: 4,
        home: slot('bye'),
        away: slot('seed:1'),
        state: BracketNodeState.bye,
      ),
    ];

    testWidgets(
      'English short codes of every placeholder kind, full name in a tooltip',
      (tester) async {
        bracketSurface(tester, const Size(1400, 1000));
        await bracketPump(tester, BracketView(size: 8, nodes: placeholders));

        for (final text in [
          'Winner QF3',
          'Loser SF1',
          'A1',
          'Best 3rd #1',
          '5th in table',
          'Seed 3',
          'Bye',
          'Seed 1',
        ]) {
          expect(find.text(text), findsOneWidget, reason: text);
        }
        final tips = tester.widgetList<Tooltip>(find.byType(Tooltip));
        expect(tips.map((t) => t.message).toSet(), {
          'Winner Quarterfinal 3',
          'Loser Semifinal 1',
          '1. group A',
          'Best 3. place #1',
          '5. in table',
          'Seed 3',
          'Bye',
          'Seed 1',
        });
      },
    );

    testWidgets('a team row has no tooltip, a placeholder row has one', (
      tester,
    ) async {
      bracketSurface(tester, const Size(1400, 1000));
      await bracketPump(
        tester,
        BracketView(
          size: 2,
          nodes: [
            BracketNodeView(
              round: 1,
              position: 1,
              home: const BracketSideView(source: 'seed:1', teamName: 'Team A'),
              away: slot('group:B:2'),
              state: BracketNodeState.placeholder,
            ),
          ],
        ),
      );

      final tips = tester.widgetList<Tooltip>(find.byType(Tooltip));
      expect(tips.map((t) => t.message), ['2. group B']);
      expect(find.text('Team A'), findsOneWidget);
      expect(
        find.ancestor(of: find.text('Team A'), matching: find.byType(Tooltip)),
        findsNothing,
      );
    });

    testWidgets(
      'Polish short codes of every placeholder kind, full name in a tooltip, and the round title',
      (tester) async {
        bracketSurface(tester, const Size(1400, 1000));
        await bracketPump(
          tester,
          BracketView(size: 8, nodes: placeholders),
          locale: const Locale('pl'),
        );

        for (final text in [
          'Zwycięzca ĆF3',
          'Przegrany PF1',
          '1. gr. A',
          '3. m. nr 1',
          '5. w tab.',
          'Rozst. 3',
          'Wolny los',
          'Rozst. 1',
          'Ćwierćfinał',
        ]) {
          expect(find.text(text), findsOneWidget, reason: text);
        }
        final tips = tester.widgetList<Tooltip>(find.byType(Tooltip));
        expect(tips.map((t) => t.message).toSet(), {
          'Zwycięzca Ćwierćfinał 3',
          'Przegrany Półfinał 1',
          '1. miejsce grupa A',
          'Najlepsza drużyna z 3. miejsca nr 1',
          '5. w tabeli',
          'Rozstawienie 3',
          'Wolny los',
          'Rozstawienie 1',
        });
      },
    );

    test('short and full Winner/Loser labels, EN and PL', () {
      final en = AppLocalizationsEn();
      final pl = AppLocalizationsPl();
      String label(AppLocalizations l, int size, String code, bool short) =>
          bracketSourceLabel(l, size, code, short: short);

      expect(label(en, 8, 'winner:1:3', true), 'Winner QF3');
      expect(label(en, 8, 'winner:1:3', false), 'Winner Quarterfinal 3');
      expect(label(en, 8, 'loser:2:1', true), 'Loser SF1');
      expect(label(en, 8, 'loser:2:1', false), 'Loser Semifinal 1');
      expect(label(en, 4, 'winner:2:1', true), 'Winner F');
      expect(label(en, 8, 'winner:3:1', true), 'Winner F');
      expect(label(en, 8, 'winner:3:1', false), 'Winner Final');
      expect(label(en, 32, 'winner:2:3', true), 'Winner R16-3');
      expect(label(en, 32, 'winner:1:10', true), 'Winner R32-10');
      expect(label(en, 64, 'loser:1:20', true), 'Loser R64-20');
      expect(label(en, 16, 'winner:1:3', false), 'Winner Round of 16 3');
      expect(label(pl, 8, 'winner:1:3', true), 'Zwycięzca ĆF3');
      expect(label(pl, 8, 'loser:2:1', true), 'Przegrany PF1');
      expect(label(pl, 8, 'winner:3:1', true), 'Zwycięzca F');
      expect(label(pl, 8, 'winner:3:1', false), 'Zwycięzca Finał');
      expect(label(pl, 32, 'winner:2:3', true), 'Zwycięzca 1/8-3');
      expect(label(pl, 32, 'winner:1:10', true), 'Zwycięzca 1/16-10');
      expect(label(pl, 64, 'winner:1:20', true), 'Zwycięzca 1/32-20');
      expect(label(pl, 16, 'winner:1:3', false), 'Zwycięzca 1/8 finału 3');
    });

    test('short and full group, best, table and seed labels, EN and PL', () {
      final en = AppLocalizationsEn();
      final pl = AppLocalizationsPl();
      String label(AppLocalizations l, String code, bool short) =>
          bracketSourceLabel(l, 8, code, short: short);

      expect(label(en, 'group:P:12', true), 'P12');
      expect(label(en, 'group:P:12', false), '12. group P');
      expect(label(en, 'best:3:12', true), 'Best 3rd #12');
      expect(label(en, 'best:3:12', false), 'Best 3. place #12');
      expect(label(en, 'table:12', true), '12th in table');
      // The English ordinal suffix follows the last digit; 11 to 13 are "th".
      for (final (place, suffix) in [
        (1, 'st'),
        (2, 'nd'),
        (3, 'rd'),
        (4, 'th'),
        (11, 'th'),
        (12, 'th'),
        (13, 'th'),
        (21, 'st'),
        (22, 'nd'),
        (23, 'rd'),
        (111, 'th'),
        (999, 'th'),
      ]) {
        expect(label(en, 'table:$place', true), '$place$suffix in table');
        expect(label(en, 'best:$place:1', true), 'Best $place$suffix #1');
      }
      expect(label(en, 'seed:8', true), 'Seed 8');
      expect(label(pl, 'group:P:12', true), '12. gr. P');
      expect(label(pl, 'group:P:12', false), '12. miejsce grupa P');
      expect(label(pl, 'best:3:12', true), '3. m. nr 12');
      expect(
        label(pl, 'best:3:12', false),
        'Najlepsza drużyna z 3. miejsca nr 12',
      );
      expect(label(pl, 'table:12', true), '12. w tab.');
      expect(label(pl, 'table:12', false), '12. w tabeli');
      expect(label(pl, 'seed:8', true), 'Rozst. 8');
      expect(label(pl, 'seed:8', false), 'Rozstawienie 8');
    });

    test('an unknown or out-of-range code is shown as it is, never throws', () {
      final en = AppLocalizationsEn();
      for (final code in [
        'xyz',
        '',
        'winner:4:1',
        'winner:9:1',
        'winner:0:1',
        'winner:1:5',
        'loser:4:1',
        'winner:999:999',
      ]) {
        expect(bracketSourceLabel(en, 8, code), code, reason: code);
        expect(bracketSourceLabel(en, 8, code, short: true), code);
      }
    });

    testWidgets('round titles of a 64 bracket and the walkover badge', (
      tester,
    ) async {
      bracketSurface(tester, const Size(1400, 4000));
      final nodes = [
        for (final n in bracketNodes(64))
          if (!(n.round == 1 && n.position == 32)) n,
        BracketNodeView(
          round: 1,
          position: 32,
          home: const BracketSideView(source: 'seed:1', teamName: 'A'),
          away: const BracketSideView(source: 'seed:2', teamName: 'B'),
          state: BracketNodeState.walkover,
          matchId: 'wo',
        ),
      ];
      await bracketPump(tester, BracketView(size: 64, nodes: nodes));

      expect(find.text('Round of 64'), findsOneWidget);
      expect(find.text('Round of 32'), findsOneWidget);
      expect(find.text('Round of 16'), findsOneWidget);
      expect(find.text('w.o.'), findsOneWidget);
    });

    testWidgets('Polish round of 16 title', (tester) async {
      bracketSurface(tester, const Size(1400, 2000));
      await bracketPump(
        tester,
        BracketView(size: 16, nodes: bracketNodes(16)),
        locale: const Locale('pl'),
      );

      expect(find.text('1/8 finału'), findsOneWidget);
    });
  });

  group('card semantics', () {
    testWidgets('a finished match reads as one label with the winner', (
      tester,
    ) async {
      bracketSurface(tester, const Size(1400, 1000));
      final handle = tester.ensureSemantics();
      await bracketPump(
        tester,
        BracketView(size: 8, nodes: bracketNodes(8, finishedRounds: 1)),
      );

      expect(
        tester.getSemantics(bracketCard(1, 2)).label,
        'Quarterfinal 2: Team 4 3, Team 5 1, finished',
      );
      handle.dispose();
    });
  });
}
