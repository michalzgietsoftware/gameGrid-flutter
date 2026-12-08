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
}
