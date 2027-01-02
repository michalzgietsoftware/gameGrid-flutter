import 'package:flutter/material.dart';

/// The geometry of a bracket (S153, S145 section 9): one column per round, fixed card size, and
/// the gap doubling per round because every node is centred between its two feeders.
///
/// Pure arithmetic on [size] (2 to 64, a power of two); the widget and its tests share it.
class BracketLayout {
  BracketLayout({required this.size, this.hasThirdPlace = false})
    : assert(size >= 2 && size <= 64 && size & (size - 1) == 0),
      rounds = size.bitLength - 1 {
    // Round 1 stacks the cards; every later round sits between its two feeders.
    _centres = [
      [for (var p = 0; p < size ~/ 2; p++) (p + 0.5) * (cardHeight + rowGap)],
    ];
    for (var r = 2; r <= rounds; r++) {
      final feeders = _centres.last;
      _centres.add([
        for (var p = 0; p < feeders.length ~/ 2; p++)
          (feeders[2 * p] + feeders[2 * p + 1]) / 2,
      ]);
    }
  }

  /// Width of a card.
  static const double cardWidth = 176;

  /// Height of a card: two team rows and the footer line.
  static const double cardHeight = 80;

  /// Height of the footer line of a card (time and court); the two team rows share the rest.
  /// Tall enough for the footer text at [maxTextScale].
  static const double footerHeight = 24;

  /// Largest text scale the cards and the third place caption follow; above it they keep their
  /// size.
  static const double maxTextScale = 1.3;

  /// Horizontal space between two columns; the connector lines run in it.
  static const double columnGap = 32;

  /// Vertical space between two round 1 cards.
  static const double rowGap = 12;

  /// Space between the final and the third place card (holds the card's caption).
  static const double thirdPlaceGap = 48;

  /// Height of the third place caption, bottom-aligned just above the card; within
  /// [thirdPlaceGap].
  static const double thirdPlaceCaptionHeight = 28;

  final int size;

  /// `log2(size)`: the number of columns.
  final int rounds;
  final bool hasThirdPlace;

  late final List<List<double>> _centres;

  /// Left edge of the column of [round] (1-based).
  double columnX(int round) => (round - 1) * (cardWidth + columnGap);

  /// Number of nodes in [round].
  int nodesIn(int round) => size >> round;

  /// The rect of the main node ([round], [position]), both 1-based.
  Rect nodeRect(int round, int position) {
    final cy = _centres[round - 1][position - 1];
    return Rect.fromLTWH(
      columnX(round),
      cy - cardHeight / 2,
      cardWidth,
      cardHeight,
    );
  }

  /// The rect of the third place card under the final; null without third place.
  Rect? get thirdPlaceRect {
    if (!hasThirdPlace) return null;
    final finalRect = nodeRect(rounds, 1);
    return Rect.fromLTWH(
      finalRect.left,
      finalRect.bottom + thirdPlaceGap,
      cardWidth,
      cardHeight,
    );
  }

  /// Total width of the drawing.
  double get width => columnX(rounds) + cardWidth;

  /// Total height of the drawing.
  double get height {
    final first = nodeRect(1, size ~/ 2).bottom;
    final third = thirdPlaceRect?.bottom ?? 0;
    return first > third ? first : third;
  }

  /// The connector of each node that has a next node: from its right edge to the left edge of the
  /// next node, with the bend in the middle of the gap. Each entry holds the four points.
  List<List<Offset>> get connectors {
    final lines = <List<Offset>>[];
    for (var r = 1; r < rounds; r++) {
      for (var p = 1; p <= nodesIn(r); p++) {
        final from = nodeRect(r, p);
        final to = nodeRect(r + 1, (p + 1) ~/ 2);
        final midX = from.right + columnGap / 2;
        lines.add([
          from.centerRight,
          Offset(midX, from.center.dy),
          Offset(midX, to.center.dy),
          to.centerLeft,
        ]);
      }
    }
    return lines;
  }
}

/// Draws the connector lines of a [BracketLayout] (S153).
class BracketConnectorsPainter extends CustomPainter {
  const BracketConnectorsPainter({
    required this.layout,
    required this.color,
    this.strokeWidth = 1.5,
  });

  final BracketLayout layout;
  final Color color;
  final double strokeWidth;

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = strokeWidth;
    for (final line in layout.connectors) {
      final path = Path()..moveTo(line.first.dx, line.first.dy);
      for (final point in line.skip(1)) {
        path.lineTo(point.dx, point.dy);
      }
      canvas.drawPath(path, paint);
    }
  }

  @override
  bool shouldRepaint(BracketConnectorsPainter old) =>
      old.layout.size != layout.size ||
      old.color != color ||
      old.strokeWidth != strokeWidth;
}
