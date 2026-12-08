import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:game_grid/components/match_qr_code.dart';
import 'package:qr_flutter/qr_flutter.dart';

void main() {
  testWidgets('QR is 200 px on a white square with the given label', (
    tester,
  ) async {
    await tester.pumpWidget(
      const MaterialApp(
        home: Scaffold(
          body: MatchQrCode(data: '{"league_uuid":"l"}', semanticsLabel: 'QR'),
        ),
      ),
    );

    final view = tester.widget<QrImageView>(find.byType(QrImageView));
    expect(view.size, MatchQrCode.size);
    expect(view.backgroundColor, Colors.white);
    expect(tester.getSize(find.byType(QrImageView)), const Size(200, 200));
    expect(find.bySemanticsLabel('QR'), findsOneWidget);
  });

  testWidgets(
    'the caption sits under the code at 200 px and wraps at text scale 2',
    (tester) async {
      await tester.pumpWidget(
        const MaterialApp(
          home: Scaffold(
            body: MediaQuery(
              data: MediaQueryData(
                size: Size(320, 640),
                textScaler: TextScaler.linear(2),
              ),
              child: MatchQrCode(
                data: '{"league_uuid":"l"}',
                semanticsLabel: 'QR',
                caption: 'Follow the score of this match',
              ),
            ),
          ),
        ),
      );

      expect(find.text('Follow the score of this match'), findsOneWidget);
      expect(tester.takeException(), isNull);
      expect(tester.getSize(find.byType(QrImageView)).width, 200);
      final captionTop = tester
          .getTopLeft(find.text('Follow the score of this match'))
          .dy;
      final codeBottom = tester.getBottomLeft(find.byType(QrImageView)).dy;
      expect(captionTop, greaterThanOrEqualTo(codeBottom));
    },
  );

  testWidgets('no caption renders the code alone', (tester) async {
    await tester.pumpWidget(
      const MaterialApp(
        home: Scaffold(
          body: MatchQrCode(data: '{"league_uuid":"l"}', semanticsLabel: 'QR'),
        ),
      ),
    );

    expect(find.byType(Text), findsNothing);
  });
}
