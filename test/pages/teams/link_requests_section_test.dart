import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:game_grid/components/request_card.dart';
import 'package:game_grid/design/app_theme.dart';
import 'package:game_grid/domain/app_error.dart';
import 'package:game_grid/l10n/generated/app_localizations_en.dart';
import 'package:game_grid/l10n/generated/app_localizations_pl.dart';
import 'package:game_grid/models/team_link_request.dart';
import 'package:game_grid/pages/teams/link_requests_section.dart';

import '../../fakes/fake_team_link_service.dart';
import '../../helpers/bundled_fonts.dart';
import '../../helpers/pump_app.dart';
import '../../helpers/test_dependencies.dart';

final _en = AppLocalizationsEn();
final _pl = AppLocalizationsPl();

TeamLinkRequest _request({
  String id = 'r1',
  String? league = 'Summer Cup',
  String? season = '2027',
  bool? public = false,
  String profile = 'Blue Foxes',
}) => TeamLinkRequest(
  id: id,
  teamId: 'team-1',
  teamProfileId: 'p1',
  status: TeamLinkStatus.pending,
  teamName: 'Aces',
  profileName: profile,
  leagueName: league,
  season: season,
  leagueIsPublic: public,
);

/// Mounts the section alone (in a list, as on /teams) with the fake links.
Future<FakeTeamLinkService> _pump(
  WidgetTester tester, {
  List<TeamLinkRequest> requests = const [],
  Locale locale = const Locale('en'),
  bool dark = false,
  bool bigText = false,
}) async {
  final links = FakeTeamLinkService(requests: [...requests]);
  Widget child = Scaffold(
    body: ListView(
      padding: EdgeInsets.all(16),
      children: [const LinkRequestsSection()],
    ),
  );
  if (bigText) {
    final inner = child;
    child = Builder(
      builder: (context) => MediaQuery(
        data: MediaQuery.of(context)
            .copyWith(textScaler: const TextScaler.linear(2)),
        child: inner,
      ),
    );
  }
  if (dark) child = Theme(data: AppTheme.dark(), child: child);
  await pumpApp(
    tester,
    child,
    deps: testAppDependencies(teamLinks: links),
    locale: locale,
  );
  await tester.pumpAndSettle();
  return links;
}

/// The Accept button inside the open confirm dialog.
Finder _dialogAccept(AppLocalizationsEn l10n) => find.descendant(
  of: find.byType(AlertDialog),
  matching: find.text(l10n.linkRequestAccept),
);

void _phoneSize(WidgetTester tester) {
  tester.view.physicalSize = const Size(320, 640);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
}

void main() {
  setUpAll(loadBundledRoboto);

  testWidgets('hidden when there are no requests', (tester) async {
    await _pump(tester);

    expect(find.text(_en.linkRequestsTitle), findsNothing);
    expect(find.text(_en.linkRequestAccept), findsNothing);
    expect(find.text(_en.linkRequestDecline), findsNothing);
  });

  testWidgets('shows the title and the request text', (tester) async {
    await _pump(tester, requests: [_request()]);

    expect(find.text(_en.linkRequestsTitle), findsOneWidget);
    expect(
      find.text(_en.linkRequestText('Summer Cup', '2027', 'Blue Foxes')),
      findsOneWidget,
    );
    expect(find.text(_en.linkRequestAccept), findsOneWidget);
    expect(find.text(_en.linkRequestDecline), findsOneWidget);
  });

  testWidgets('a hidden league (null name) uses the unknown-league text', (
    tester,
  ) async {
    await _pump(tester, requests: [_request(league: null, season: null)]);

    expect(
      find.text(_en.linkRequestTextUnknownLeague('Blue Foxes')),
      findsOneWidget,
    );
  });

  testWidgets('accept dialog shows the note only for a public league', (
    tester,
  ) async {
    await _pump(tester, requests: [_request(public: true)]);

    await tester.tap(find.text(_en.linkRequestAccept));
    await tester.pumpAndSettle();

    expect(find.byType(AlertDialog), findsOneWidget);
    expect(find.text(_en.linkRequestAcceptNote), findsOneWidget);
    expect(
      find.descendant(
        of: find.byType(AlertDialog),
        matching: find.text(
          _en.linkRequestText('Summer Cup', '2027', 'Blue Foxes'),
        ),
      ),
      findsOneWidget,
    );
  });

  testWidgets('accept dialog has no note for a private or unknown league', (
    tester,
  ) async {
    await _pump(tester, requests: [_request(public: false)]);

    await tester.tap(find.text(_en.linkRequestAccept));
    await tester.pumpAndSettle();

    expect(find.byType(AlertDialog), findsOneWidget);
    expect(find.text(_en.linkRequestAcceptNote), findsNothing);
  });

  testWidgets('cancel in the dialog sends nothing and keeps the request', (
    tester,
  ) async {
    final links = await _pump(tester, requests: [_request()]);

    await tester.tap(find.text(_en.linkRequestAccept));
    await tester.pumpAndSettle();
    await tester.tap(find.text(_en.commonCancel));
    await tester.pumpAndSettle();

    expect(links.recorder.calls.where((c) => c.method == 'respond'), isEmpty);
    expect(find.text(_en.linkRequestAccept), findsOneWidget);
  });

  testWidgets('accept sends respond(accept: true) and the item goes', (
    tester,
  ) async {
    final links = await _pump(tester, requests: [_request()]);

    await tester.tap(find.text(_en.linkRequestAccept));
    await tester.pumpAndSettle();
    await tester.tap(_dialogAccept(_en));
    await tester.pumpAndSettle();

    final respond = links.recorder.calls.singleWhere(
      (c) => c.method == 'respond',
    );
    expect(respond.args, ['r1', true]);
    expect(links.requests, isEmpty);
    expect(find.text(_en.linkRequestsTitle), findsNothing);
    expect(find.text(_en.linkRequestAccepted), findsOneWidget);
  });

  testWidgets('decline sends respond(accept: false) with no dialog', (
    tester,
  ) async {
    final links = await _pump(tester, requests: [_request()]);

    await tester.tap(find.text(_en.linkRequestDecline));
    await tester.pumpAndSettle();

    expect(find.byType(AlertDialog), findsNothing);
    final respond = links.recorder.calls.singleWhere(
      (c) => c.method == 'respond',
    );
    expect(respond.args, ['r1', false]);
    expect(links.requests, isEmpty);
    expect(find.text(_en.linkRequestsTitle), findsNothing);
    expect(find.text(_en.linkRequestDeclined), findsOneWidget);
  });

  testWidgets('a refused answer shows its text and keeps the item', (
    tester,
  ) async {
    final links = await _pump(tester, requests: [_request()]);
    links.respondError = const Conflict(ConflictKind.linkRequestNotPending);

    await tester.tap(find.text(_en.linkRequestDecline));
    await tester.pumpAndSettle();

    expect(find.text(_en.appErrorLinkRequestNotPending), findsOneWidget);
    expect(find.text(_en.linkRequestDeclined), findsNothing);
    expect(
      find.text(_en.linkRequestText('Summer Cup', '2027', 'Blue Foxes')),
      findsOneWidget,
    );
    expect(links.requests, hasLength(1));
  });

  testWidgets('a load error shows Retry and no request', (tester) async {
    final links = FakeTeamLinkService(requests: [_request()])
      ..incomingError = const Network();
    await pumpApp(
      tester,
      Scaffold(body: ListView(children: [const LinkRequestsSection()])),
      deps: testAppDependencies(teamLinks: links),
    );
    await tester.pumpAndSettle();

    expect(find.text(_en.errorNetwork), findsOneWidget);
    expect(find.text(_en.linkRequestAccept), findsNothing);

    links.incomingError = null;
    await tester.tap(find.text(_en.commonRetry));
    await tester.pumpAndSettle();

    expect(find.text(_en.linkRequestAccept), findsOneWidget);
  });

  testWidgets('Polish labels with the public note', (tester) async {
    await _pump(
      tester,
      requests: [_request(public: true)],
      locale: const Locale('pl'),
    );

    expect(find.text(_pl.linkRequestsTitle), findsOneWidget);
    await tester.tap(find.text(_pl.linkRequestAccept));
    await tester.pumpAndSettle();
    expect(find.text(_pl.linkRequestAcceptNote), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('dark theme at 320 dp and text scale 2 has no overflow', (
    tester,
  ) async {
    _phoneSize(tester);
    await _pump(
      tester,
      requests: [_request(public: true)],
      dark: true,
      bigText: true,
    );

    expect(find.text(_en.linkRequestAccept), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('Polish at 320 dp and text scale 2 has no overflow', (
    tester,
  ) async {
    _phoneSize(tester);
    await _pump(
      tester,
      requests: [_request(league: null, season: null)],
      locale: const Locale('pl'),
      bigText: true,
    );

    expect(
      find.text(_pl.linkRequestTextUnknownLeague('Blue Foxes')),
      findsOneWidget,
    );
    expect(tester.takeException(), isNull);
  });

  // S141: the request cards are full width, as the team cards of My teams are (same list, same padding).
  for (final width in [1200.0, 360.0]) {
    testWidgets(
      'request cards are as wide as a team card at ${width.toInt()} dp',
      (tester) async {
        tester.view.physicalSize = Size(width, 900);
        tester.view.devicePixelRatio = 1;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);
        await pumpApp(
          tester,
          Scaffold(
            body: ListView(
              padding: const EdgeInsets.all(16),
              children: [
                const LinkRequestsSection(),
                Card(
                  key: const ValueKey('team-card'),
                  child: ListTile(title: Text('Aces')),
                ),
              ],
            ),
          ),
          deps: testAppDependencies(
            teamLinks: FakeTeamLinkService(requests: [_request()]),
          ),
        );
        await tester.pumpAndSettle();

        final request = tester.getSize(find.byType(RequestCard));
        final team = tester.getSize(find.byKey(const ValueKey('team-card')));
        expect(request.width, team.width);
        expect(request.width, width - 32);
      },
    );
  }
}
