import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:game_grid/components/bracket/bracket_node_view.dart';
import 'package:game_grid/components/bracket/bracket_view.dart';

import '../../helpers/bundled_fonts.dart';
import 'bracket_test_support.dart';

/// The longest source codes of every placeholder kind a bracket of [size] places can hold:
/// winner, loser, group place (group P, the 16th), best place, table place, seed, bye, unknown.
List<String> _placeholderCodes(int size) => [
  'winner:1:${size ~/ 2}',
  'loser:1:${size ~/ 2}',
  'group:P:12',
  'best:3:12',
  'best:12:12',
  'table:12',
  'seed:$size',
  'bye',
  'x:12',
];

/// Every node with two placeholder rows; the codes cycle so every kind sits on a card.
List<BracketNodeView> _placeholderNodes(int size) {
  final codes = _placeholderCodes(size);
  var i = 0;
  return [
    for (final n in bracketNodes(size))
      BracketNodeView(
        round: n.round,
        position: n.position,
        kind: n.kind,
        home: BracketSideView(source: codes[i++ % codes.length]),
        away: BracketSideView(source: codes[i++ % codes.length]),
        state: BracketNodeState.placeholder,
      ),
  ];
}

/// The texts of the paragraphs that are cut off: more lines than allowed (ellipsis), or a box
/// shorter than the text needs (vertical clipping, which [RenderParagraph.didExceedMaxLines]
/// does not report).
List<String> _cutOffTexts(WidgetTester tester) {
  final paragraphs = tester.allRenderObjects
      .whereType<RenderParagraph>()
      .toList();
  expect(paragraphs, isNotEmpty);
  return [
    for (final p in paragraphs)
      if (p.didExceedMaxLines ||
          p.size.height + 0.01 < p.getMinIntrinsicHeight(p.size.width))
        p.text.toPlainText(),
  ];
}

/// No text of a card is cut off (S153, decision D8: short placeholder codes keep the match
/// number visible), for every placeholder kind and for team names of the sample data.
void main() {
  setUpAll(loadBundledRoboto);

  for (final locale in const [Locale('en'), Locale('pl')]) {
    for (final scale in [1.0, 1.3]) {
      for (final size in [8, 32, 64]) {
        testWidgets('size $size, $locale, text scale $scale: no cut-off text', (
          tester,
        ) async {
          tester.platformDispatcher.textScaleFactorTestValue = scale;
          addTearDown(tester.platformDispatcher.clearAllTestValues);
          bracketSurface(tester, const Size(1400, 4000));
          for (final nodes in [bracketNodes(size), _placeholderNodes(size)]) {
            await bracketPump(
              tester,
              BracketView(size: size, nodes: nodes),
              locale: locale,
            );
            expect(_cutOffTexts(tester), isEmpty);
          }
        });
      }
    }
  }
}
