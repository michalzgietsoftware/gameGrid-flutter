import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:game_grid/domain/app_error.dart';
import 'package:game_grid/l10n/generated/app_localizations_en.dart';
import 'package:game_grid/l10n/generated/app_localizations_pl.dart';
import 'package:game_grid/models/match_referee.dart';
import 'package:game_grid/models/my_referee_assignment.dart';
import 'package:game_grid/pages/referee/my_referee_assignments_page.dart';

import '../../fakes/fake_match_referee_service.dart';
import '../../helpers/bundled_fonts.dart';
import '../../helpers/pump_app.dart';
import '../../helpers/test_dependencies.dart';

final _en = AppLocalizationsEn();

MyRefereeAssignment _match(
  String id, {
  RefereeStatus status = RefereeStatus.pending,
  String home = 'Blue',
  String away = 'Red',
}) => MyRefereeAssignment(
  matchId: id,
  leagueName: 'Spring Cup',
  seasonName: '2027',
  homeTeamName: home,
  awayTeamName: away,
  scheduledAt: DateTime.utc(2027, 1, 10, 17),
  status: status,
);

Future<FakeMatchRefereeService> _pump(
  WidgetTester tester, {
  List<MyRefereeAssignment> rows = const [],
  Locale locale = const Locale('en'),
  Widget page = const MyRefereeAssignmentsPage(),
}) async {
  final service = FakeMatchRefereeService()..myRows = [...rows];
  await pumpApp(
    tester,
    page,
    deps: testAppDependencies(matchReferees: service),
    locale: locale,
  );
  await tester.pumpAndSettle();
  return service;
}

/// The arguments of the last answer sent (the list is read again after each answer).
List<Object?> _lastAnswer(FakeMatchRefereeService service) =>
    service.recorder.calls.lastWhere((call) => call.method == 'respond').args;

void main() {
  setUpAll(loadBundledRoboto);

  testWidgets('lists pending and confirmed matches in their sections', (
    tester,
  ) async {
    await _pump(
      tester,
      rows: [
        _match('m1'),
        _match(
          'm2',
          status: RefereeStatus.confirmed,
          home: 'Green',
          away: 'Gold',
        ),
      ],
    );

    expect(find.text(_en.myRefereeingPending), findsOneWidget);
    expect(find.text(_en.myRefereeingConfirmed), findsOneWidget);
    expect(find.text('Blue ${_en.matchVs} Red'), findsOneWidget);
    expect(find.text('Green ${_en.matchVs} Gold'), findsOneWidget);
    expect(find.text('Spring Cup (2027)'), findsNWidgets(2));
    // pending: Confirm and Decline; confirmed: Decline only
    expect(find.text(_en.myRefereeingConfirm), findsOneWidget);
    expect(find.text(_en.myRefereeingDecline), findsNWidgets(2));
  });

  testWidgets('no assignments shows the empty text', (tester) async {
    await _pump(tester);
    expect(find.text(_en.myRefereeingEmpty), findsOneWidget);
    expect(find.text(_en.myRefereeingPending), findsNothing);
  });

  testWidgets('confirm answers the match and moves it to confirmed', (
    tester,
  ) async {
    final service = await _pump(tester, rows: [_match('m1')]);

    await tester.tap(find.text(_en.myRefereeingConfirm));
    await tester.pumpAndSettle();

    expect(_lastAnswer(service), ['m1', true]);
    expect(find.text(_en.myRefereeingPending), findsNothing);
    expect(find.text(_en.myRefereeingConfirmed), findsOneWidget);
  });

  testWidgets('declining a pending match removes it without a dialog', (
    tester,
  ) async {
    final service = await _pump(tester, rows: [_match('m1')]);

    await tester.tap(find.text(_en.myRefereeingDecline));
    await tester.pumpAndSettle();

    expect(_lastAnswer(service), ['m1', false]);
    expect(find.byType(AlertDialog), findsNothing);
    expect(find.text(_en.myRefereeingEmpty), findsOneWidget);
  });

  testWidgets('withdrawing from a confirmed match asks first', (tester) async {
    final service = await _pump(
      tester,
      rows: [_match('m1', status: RefereeStatus.confirmed)],
    );

    await tester.tap(find.text(_en.myRefereeingDecline));
    await tester.pumpAndSettle();
    expect(find.text(_en.myRefereeingWithdrawConfirm), findsOneWidget);
    expect(service.recorder.countOf('respond'), 0);

    await tester.tap(
      find.descendant(
        of: find.byType(AlertDialog),
        matching: find.text(_en.myRefereeingDecline),
      ),
    );
    await tester.pumpAndSettle();

    expect(_lastAnswer(service), ['m1', false]);
    expect(find.byType(AlertDialog), findsNothing);
    expect(find.text(_en.myRefereeingEmpty), findsOneWidget);
  });

  testWidgets('a refused answer shows its text and keeps the match', (
    tester,
  ) async {
    final service = await _pump(tester, rows: [_match('m1')]);
    service.respondError = const Conflict(ConflictKind.matchAlreadyStarted);

    await tester.tap(find.text(_en.myRefereeingConfirm));
    await tester.pumpAndSettle();

    expect(find.text(_en.conflictMatchAlreadyStarted), findsOneWidget);
    expect(find.text(_en.myRefereeingConfirm), findsOneWidget);
  });

  for (final locale in const [Locale('en'), Locale('pl')]) {
    testWidgets(
      'no overflow at 320 dp and text scale 2 (${locale.languageCode})',
      (tester) async {
        tester.view.physicalSize = const Size(320, 640);
        tester.view.devicePixelRatio = 1;
        addTearDown(tester.view.reset);
        await _pump(
          tester,
          locale: locale,
          page: const MediaQuery(
            data: MediaQueryData(
              size: Size(320, 640),
              textScaler: TextScaler.linear(2),
            ),
            child: MyRefereeAssignmentsPage(),
          ),
          rows: [
            _match(
              'm1',
              home: 'A very long home team name for the test',
              away: 'Another long away team name',
            ),
            _match('m2', status: RefereeStatus.confirmed),
          ],
        );
        expect(tester.takeException(), isNull);
      },
    );
  }

  test('Polish strings are available for the page', () {
    final pl = AppLocalizationsPl();
    expect(pl.myRefereeingTitle, isNotEmpty);
    expect(pl.myRefereeingWithdrawConfirm, isNotEmpty);
  });
}
