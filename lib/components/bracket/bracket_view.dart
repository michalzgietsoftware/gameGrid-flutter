import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../design/tokens.dart';
import '../../domain/tournament/bracket.dart';
import '../../l10n/generated/app_localizations.dart';
import '../breakpoints.dart';
import 'bracket_connectors_painter.dart';
import 'bracket_node_card.dart';
import 'bracket_node_view.dart';

/// Height of the round titles row.
const double _titleHeight = 40;

/// Viewport height of the phone viewer when the parent gives no bounded height.
const double _unboundedPhoneHeight = 520;

/// A knockout bracket of [size] places (2 to 64) drawn from [nodes] (S153, S145 section 9):
/// one column per round with its title, a card per node, connector lines, and the third place
/// match under the final. Pure presentation: the page passes the view data.
///
/// Wide surfaces show the whole tree (scrolling horizontally, and vertically in a bounded
/// height, when it does not fit). Phones (below the wide breakpoint) pan and pinch-zoom the
/// tree (0.5x to 1.5x), opening at the first round with an unfinished match; the round titles
/// follow the columns at a constant size.
class BracketView extends StatefulWidget {
  const BracketView({
    super.key,
    required this.nodes,
    required this.size,
    this.onOpenMatch,
  }) : assert(size >= 2 && size <= 64 && size & (size - 1) == 0);

  final List<BracketNodeView> nodes;

  /// Places of the bracket: a power of two from 2 to 64.
  final int size;

  /// Called with the match id when a node with a match is tapped.
  final void Function(String matchId)? onOpenMatch;

  @override
  State<BracketView> createState() => _BracketViewState();
}

class _BracketViewState extends State<BracketView> {
  final TransformationController _controller = TransformationController();
  bool _placed = false;

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  BracketLayout get _layout => BracketLayout(
    size: widget.size,
    hasThirdPlace: widget.nodes.any((n) => n.kind == NodeKind.thirdPlace),
  );

  /// The first round with a node whose match is not finished (a bye is no match); the third place
  /// match counts as the round of the final. Round 1 when every node is done.
  int get _firstUnfinishedRound {
    var best = 0;
    for (final n in widget.nodes) {
      final open =
          n.state == BracketNodeState.placeholder ||
          n.state == BracketNodeState.scheduled ||
          n.state == BracketNodeState.live;
      if (open && (best == 0 || n.round < best)) {
        best = n.round;
      }
    }
    return best == 0 ? 1 : best;
  }

  @override
  Widget build(BuildContext context) {
    final layout = _layout;
    final canvas = _BracketCanvas(
      layout: layout,
      nodes: widget.nodes,
      size: widget.size,
      onOpenMatch: widget.onOpenMatch,
    );
    if (isWide(context)) {
      final tree = SingleChildScrollView(
        scrollDirection: Axis.horizontal,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            SizedBox(
              width: layout.width,
              height: _titleHeight,
              child: _RoundTitles(
                layout: layout,
                size: widget.size,
                scale: 1,
                dx: 0,
              ),
            ),
            canvas,
          ],
        ),
      );
      // A bounded height (a page body) scrolls the tree vertically too; an unbounded one
      // (inside a parent scroll view) sizes to the tree.
      return LayoutBuilder(
        builder: (context, constraints) => constraints.hasBoundedHeight
            ? SingleChildScrollView(child: tree)
            : tree,
      );
    }
    return LayoutBuilder(
      builder: (context, constraints) {
        final viewportHeight = constraints.hasBoundedHeight
            ? math.max(0.0, constraints.maxHeight - _titleHeight)
            : math.min(layout.height, _unboundedPhoneHeight);
        if (!_placed) {
          _placed = true;
          final x = layout.columnX(_firstUnfinishedRound);
          final maxX = math.max(0.0, layout.width - constraints.maxWidth);
          _controller.value = Matrix4.translationValues(
            -math.min(x, maxX),
            0,
            0,
          );
        }
        return Column(
          children: [
            SizedBox(
              height: _titleHeight,
              width: constraints.maxWidth,
              child: ListenableBuilder(
                listenable: _controller,
                builder: (context, _) => _RoundTitles(
                  layout: layout,
                  size: widget.size,
                  scale: _controller.value.getMaxScaleOnAxis(),
                  dx: _controller.value.getTranslation().x,
                ),
              ),
            ),
            SizedBox(
              height: viewportHeight,
              width: constraints.maxWidth,
              child: InteractiveViewer(
                transformationController: _controller,
                constrained: false,
                minScale: 0.5,
                maxScale: 1.5,
                boundaryMargin: const EdgeInsets.all(AppSpacing.md),
                child: canvas,
              ),
            ),
          ],
        );
      },
    );
  }
}

/// The cards, the connector lines and the third place caption on a fixed-size drawing.
class _BracketCanvas extends StatelessWidget {
  const _BracketCanvas({
    required this.layout,
    required this.nodes,
    required this.size,
    required this.onOpenMatch,
  });

  final BracketLayout layout;
  final List<BracketNodeView> nodes;
  final int size;
  final void Function(String matchId)? onOpenMatch;

  /// The rect of [n] on the drawing; null (the node is skipped) for a main node outside the
  /// layout or a third place node without a third place slot.
  Rect? _rectOf(BracketNodeView n) {
    if (n.kind == NodeKind.thirdPlace) return layout.thirdPlaceRect;
    final inRange =
        n.round >= 1 &&
        n.round <= layout.rounds &&
        n.position >= 1 &&
        n.position <= layout.nodesIn(n.round);
    return inRange ? layout.nodeRect(n.round, n.position) : null;
  }

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    final third = layout.thirdPlaceRect;
    return SizedBox(
      width: layout.width,
      height: layout.height,
      child: Stack(
        children: [
          Positioned.fill(
            child: CustomPaint(
              painter: BracketConnectorsPainter(
                layout: layout,
                color: AppColors.borderStrong(context),
              ),
            ),
          ),
          for (final n in nodes)
            if (_rectOf(n) case final rect?)
              Positioned.fromRect(
                rect: rect,
                child: BracketNodeCard(
                  node: n,
                  size: size,
                  onOpenMatch: onOpenMatch,
                ),
              ),
          if (third != null)
            Positioned(
              left: third.left,
              top: third.top - BracketLayout.thirdPlaceCaptionHeight,
              width: third.width,
              height: BracketLayout.thirdPlaceCaptionHeight,
              child: MediaQuery.withClampedTextScaling(
                maxScaleFactor: BracketLayout.maxTextScale,
                child: Align(
                  alignment: Alignment.bottomLeft,
                  child: Semantics(
                    header: true,
                    child: Text(
                      l.bracketThirdPlace,
                      style: Theme.of(context).textTheme.labelLarge,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}

/// The round titles above the columns. [scale] and [dx] follow the pan and zoom of the tree, but
/// the text keeps its size so the titles stay readable at 0.5x.
class _RoundTitles extends StatelessWidget {
  const _RoundTitles({
    required this.layout,
    required this.size,
    required this.scale,
    required this.dx,
  });

  final BracketLayout layout;
  final int size;
  final double scale;
  final double dx;

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    return ClipRect(
      child: Stack(
        children: [
          for (var r = 1; r <= layout.rounds; r++)
            Positioned(
              left: layout.columnX(r) * scale + dx,
              width: BracketLayout.cardWidth * scale,
              top: 0,
              bottom: 0,
              child: Semantics(
                header: true,
                child: Align(
                  alignment: Alignment.centerLeft,
                  child: Padding(
                    padding: const EdgeInsets.only(left: AppSpacing.xs),
                    child: Text(
                      bracketColumnTitle(l, size, r),
                      style: Theme.of(context).textTheme.titleSmall,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}
