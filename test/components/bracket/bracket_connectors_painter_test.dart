import 'dart:ui';

import 'package:flutter_test/flutter_test.dart';
import 'package:game_grid/components/bracket/bracket_connectors_painter.dart';

/// Golden-free geometry of the bracket (S153): columns, centring between feeders, connectors.
void main() {
  const sizes = [2, 4, 8, 16, 32, 64];

  for (final size in sizes) {
    test(
      'size $size: log2 columns, every node centred between its feeders',
      () {
        final layout = BracketLayout(size: size);
        var columns = 0;
        while (1 << columns < size) {
          columns++;
        }
        expect(layout.rounds, columns);
        expect(
          {for (var r = 1; r <= layout.rounds; r++) layout.columnX(r)}.length,
          columns,
        );
        for (var r = 2; r <= layout.rounds; r++) {
          for (var p = 1; p <= layout.nodesIn(r); p++) {
            final node = layout.nodeRect(r, p);
            final a = layout.nodeRect(r - 1, 2 * p - 1);
            final b = layout.nodeRect(r - 1, 2 * p);
            expect(node.center.dy, (a.center.dy + b.center.dy) / 2);
            expect(node.left, a.right + BracketLayout.columnGap);
          }
        }
      },
    );
  }

  test(
    'round 1 cards are stacked without overlap, the gap doubles per round',
    () {
      final layout = BracketLayout(size: 16);
      for (var p = 1; p < layout.nodesIn(1); p++) {
        final upper = layout.nodeRect(1, p);
        final lower = layout.nodeRect(1, p + 1);
        expect(lower.top - upper.bottom, BracketLayout.rowGap);
      }
      final gap1 = layout.nodeRect(1, 2).top - layout.nodeRect(1, 1).bottom;
      final gap2 = layout.nodeRect(2, 2).top - layout.nodeRect(2, 1).bottom;
      expect(gap2, gap1 * 2 + BracketLayout.cardHeight);
    },
  );

  test('connectors: one per node with a next node, edge to edge', () {
    final layout = BracketLayout(size: 8);
    final lines = layout.connectors;
    expect(lines.length, 6);
    final first = lines.first;
    expect(first.first, layout.nodeRect(1, 1).centerRight);
    expect(first.last, layout.nodeRect(2, 1).centerLeft);
    expect(first[1].dx, first[2].dx);
    expect(first[1].dy, first.first.dy);
    expect(first[2].dy, first.last.dy);
    expect(BracketLayout(size: 2).connectors, isEmpty);
    // Every line leaves a node and ends at the left edge of the node of the next round.
    var i = 0;
    for (var r = 1; r < layout.rounds; r++) {
      for (var p = 1; p <= layout.nodesIn(r); p++) {
        expect(lines[i].first, layout.nodeRect(r, p).centerRight);
        expect(lines[i].last, layout.nodeRect(r + 1, (p + 1) ~/ 2).centerLeft);
        i++;
      }
    }
  });

  test('the first card starts at the top of the drawing', () {
    expect(BracketLayout(size: 8).nodeRect(1, 1).top, BracketLayout.rowGap / 2);
  });

  test('the third place rect sits under the final', () {
    final layout = BracketLayout(size: 8, hasThirdPlace: true);
    final final_ = layout.nodeRect(3, 1);
    final third = layout.thirdPlaceRect!;
    expect(third.left, final_.left);
    expect(third.top, final_.bottom + BracketLayout.thirdPlaceGap);
    expect(layout.height, greaterThanOrEqualTo(third.bottom));
    expect(layout.width, final_.right);
    expect(BracketLayout(size: 8).thirdPlaceRect, isNull);
  });

  test('the painter draws without error and repaints on a change', () {
    final layout = BracketLayout(size: 8);
    final painter = BracketConnectorsPainter(
      layout: layout,
      color: const Color(0xFF000000),
    );
    final canvas = Canvas(PictureRecorder());
    painter.paint(canvas, Size(layout.width, layout.height));
    expect(
      painter.shouldRepaint(
        BracketConnectorsPainter(
          layout: layout,
          color: const Color(0xFF000000),
        ),
      ),
      isFalse,
    );
    expect(
      painter.shouldRepaint(
        BracketConnectorsPainter(
          layout: BracketLayout(size: 16),
          color: const Color(0xFF000000),
        ),
      ),
      isTrue,
    );
    expect(
      painter.shouldRepaint(
        BracketConnectorsPainter(
          layout: layout,
          color: const Color(0xFFFFFFFF),
        ),
      ),
      isTrue,
    );
    expect(
      painter.shouldRepaint(
        BracketConnectorsPainter(
          layout: layout,
          color: const Color(0xFF000000),
          strokeWidth: 3,
        ),
      ),
      isTrue,
    );
  });
}
