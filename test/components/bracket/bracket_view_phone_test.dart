import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:game_grid/components/bracket/bracket_connectors_painter.dart';
import 'package:game_grid/components/bracket/bracket_node_view.dart';
import 'package:game_grid/components/bracket/bracket_view.dart';
import 'package:game_grid/domain/tournament/bracket.dart';

import '../../helpers/bundled_fonts.dart';
import '../../helpers/pump_app.dart';
import '../../helpers/test_dependencies.dart';
import 'bracket_test_support.dart';

double _offset(WidgetTester tester) => tester
    .widget<InteractiveViewer>(find.byType(InteractiveViewer))
    .transformationController!
    .value
    .getTranslation()
    .x;

void main() {
  setUpAll(loadBundledRoboto);

  group('phone', () {
    testWidgets('360 dp: no overflow, opens at the first unfinished round', (
      tester,
    ) async {
      bracketSurface(tester, const Size(360, 740));
      await bracketPump(
        tester,
        BracketView(size: 8, nodes: bracketNodes(8, finishedRounds: 1)),
      );

      expect(tester.takeException(), isNull);
      final viewer = tester.widget<InteractiveViewer>(
        find.byType(InteractiveViewer),
      );
      expect(viewer.minScale, 0.5);
      expect(viewer.maxScale, 1.5);
      // Round 2 starts at columnX(2); the whole width 592 leaves room for 232 of scrolling.
      expect(
        viewer.transformationController!.value.getTranslation().x,
        -BracketLayout(size: 8).columnX(2),
      );
    });

    testWidgets('the offset stops where the tree ends', (tester) async {
      bracketSurface(tester, const Size(360, 740));
      await bracketPump(
        tester,
        BracketView(
          size: 16,
          nodes: [
            for (final n in bracketNodes(16, finishedRounds: 3))
              if (n.round >= 4) n,
          ],
        ),
      );

      final layout = BracketLayout(size: 16);
      final viewer = tester.widget<InteractiveViewer>(
        find.byType(InteractiveViewer),
      );
      expect(
        viewer.transformationController!.value.getTranslation().x,
        -(layout.width - 360),
      );
    });

    testWidgets('nothing finished: opens at round 1; titles follow the pan', (
      tester,
    ) async {
      bracketSurface(tester, const Size(360, 740));
      await bracketPump(tester, BracketView(size: 8, nodes: bracketNodes(8)));

      final viewer = tester.widget<InteractiveViewer>(
        find.byType(InteractiveViewer),
      );
      expect(viewer.transformationController!.value.getTranslation().x, 0);
      expect(tester.getTopLeft(find.text('Quarterfinal')).dx, lessThan(40));

      viewer.transformationController!.value = Matrix4.translationValues(
        -208,
        0,
        0,
      );
      await tester.pump();
      expect(tester.getTopLeft(find.text('Semifinal')).dx, lessThan(40));
    });

    testWidgets('only the third place match open: opens at the final column', (
      tester,
    ) async {
      bracketSurface(tester, const Size(360, 740));
      await bracketPump(
        tester,
        BracketView(
          size: 8,
          nodes: [
            customNode(state: BracketNodeState.finished, matchId: 'a'),
            customNode(
              round: 3,
              kind: NodeKind.thirdPlace,
              matchId: 'b',
              scheduledAt: DateTime(2027, 6, 5, 10),
            ),
          ],
        ),
      );

      // columnX(3) = 416 is past the end of the tree: the offset clamps at 592 - 360.
      expect(_offset(tester), -(BracketLayout(size: 8).width - 360));
    });

    testWidgets('a live match keeps its round open', (tester) async {
      bracketSurface(tester, const Size(360, 740));
      await bracketPump(
        tester,
        BracketView(
          size: 8,
          nodes: [
            customNode(state: BracketNodeState.finished, matchId: 'a'),
            customNode(round: 2, state: BracketNodeState.live, matchId: 'b'),
          ],
        ),
      );

      expect(_offset(tester), -BracketLayout(size: 8).columnX(2));
    });

    testWidgets(
      'zoomed to 0.5x the titles follow the columns, same text size',
      (tester) async {
        bracketSurface(tester, const Size(360, 740));
        await bracketPump(tester, BracketView(size: 8, nodes: bracketNodes(8)));
        final viewer = tester.widget<InteractiveViewer>(
          find.byType(InteractiveViewer),
        );
        final before = tester.getSize(find.text('Semifinal'));
        viewer.transformationController!.value = Matrix4.diagonal3Values(
          0.5,
          0.5,
          0.5,
        )..setTranslationRaw(-20, 0, 0);
        await tester.pump();

        final layout = BracketLayout(size: 8);
        final gap =
            tester.getTopLeft(find.text('Semifinal')).dx -
            tester.getTopLeft(find.text('Quarterfinal')).dx;
        expect(
          gap,
          closeTo((layout.columnX(2) - layout.columnX(1)) * 0.5, 0.01),
        );
        expect(tester.getSize(find.text('Semifinal')), before);
        final header = find
            .ancestor(
              of: find.text('Semifinal'),
              matching: find.byWidgetPredicate(
                (w) => w is Semantics && w.properties.header == true,
              ),
            )
            .first;
        expect(tester.getSize(header).width, BracketLayout.cardWidth * 0.5);
      },
    );

    testWidgets('64 teams in an unbounded parent do not overflow', (
      tester,
    ) async {
      bracketSurface(tester, const Size(360, 740));
      await pumpApp(
        tester,
        Scaffold(
          body: SingleChildScrollView(
            child: BracketView(size: 64, nodes: bracketNodes(64)),
          ),
        ),
        deps: testAppDependencies(),
      );
      await tester.pumpAndSettle();

      expect(tester.takeException(), isNull);
    });
  });
}
