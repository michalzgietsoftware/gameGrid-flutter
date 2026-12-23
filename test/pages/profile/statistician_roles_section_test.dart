import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:game_grid/controllers/statistician_roles_controller.dart';
import 'package:game_grid/domain/build_info.dart';
import 'package:game_grid/domain/feature_flags.dart';
import 'package:game_grid/l10n/generated/app_localizations_en.dart';
import 'package:game_grid/l10n/generated/app_localizations_pl.dart';
import 'package:game_grid/models/staff_link.dart';
import 'package:game_grid/pages/profile/statistician_roles_section.dart';

import '../../fakes/fake_preferences_service.dart';
import '../../fakes/fake_team_roster_service.dart';
import '../../helpers/bundled_fonts.dart';
import '../../helpers/pump_app.dart';
import '../../helpers/test_dependencies.dart';

final _en = AppLocalizationsEn();
final _pl = AppLocalizationsPl();

StaffLink _link(String person, String team, {bool active = true}) => StaffLink(
  personId: person,
  teamProfileId: 'team-$person',
  teamName: team,
  linkedAt: DateTime.utc(2026, 12, 20, 10),
  isActive: active,
);

Future<StatisticianRolesController> _load(
  WidgetTester tester,
  FakeTeamRosterService roster, {
  Locale locale = const Locale('en'),
}) async {
  final controller = StatisticianRolesController(roster);
  addTearDown(controller.dispose);
  await controller.load();
  await pumpApp(
    tester,
    Scaffold(
      body: MediaQuery(
        data: const MediaQueryData(
          size: Size(320, 640),
          textScaler: TextScaler.linear(2),
        ),
        child: SingleChildScrollView(
          child: StatisticianRolesSection(controller: controller),
        ),
      ),
    ),
    deps: fakeDependencies(
      preferences: FakePreferencesService(),
      flags: const FeatureFlags.allOn(),
      buildInfo: const BuildInfo(version: 'test', envName: 'local'),
      teamRoster: roster,
    ),
    locale: locale,
  );
  await tester.pump();
  return controller;
}

void main() {
  setUpAll(loadBundledRoboto);

  testWidgets('lists the team of each link and marks a paused one', (
    tester,
  ) async {
    final roster = FakeTeamRosterService()
      ..staffLinks = [
        _link('p1', 'Aces'),
        _link('p2', 'Wolves', active: false),
      ];

    await _load(tester, roster);

    expect(find.text('Aces'), findsOneWidget);
    expect(find.text('Wolves'), findsOneWidget);
    expect(find.text(_en.staffLinkPaused), findsOneWidget);
  });

  testWidgets('an empty list shows the empty text', (tester) async {
    final roster = FakeTeamRosterService();

    await _load(tester, roster);

    expect(find.text(_en.profileStatisticianRolesEmpty), findsOneWidget);
  });

  testWidgets('leave asks first, then removes the row', (tester) async {
    final roster = FakeTeamRosterService()..staffLinks = [_link('p1', 'Aces')];

    await _load(tester, roster);
    await tester.tap(find.text(_en.staffLinkLeave));
    await tester.pumpAndSettle();

    final dialog = find.byType(AlertDialog);
    expect(
      find.descendant(
        of: dialog,
        matching: find.text(_en.staffLinkLeaveConfirm('Aces')),
      ),
      findsOneWidget,
    );
    expect(roster.recorder.countOf('unlinkStaff'), 0);

    await tester.tap(
      find.descendant(of: dialog, matching: find.byType(FilledButton)),
    );
    await tester.pumpAndSettle();

    expect(
      roster.recorder.calls.where((c) => c.method == 'unlinkStaff').single.args,
      ['p1'],
    );
    expect(find.text('Aces'), findsNothing);
    expect(find.text(_en.profileStatisticianRolesEmpty), findsOneWidget);
  });

  for (final (label, locale, strings) in [
    ('English', const Locale('en'), _en),
    ('Polish', const Locale('pl'), _pl),
  ]) {
    testWidgets('at 320 dp and text scale 2 in $label there is no overflow', (
      tester,
    ) async {
      tester.view.physicalSize = const Size(320, 640);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      final roster = FakeTeamRosterService()
        ..staffLinks = [
          _link('p1', 'Drużyna z bardzo długą nazwą', active: false),
        ];

      await _load(tester, roster, locale: locale);

      expect(tester.takeException(), isNull);
      expect(find.text(strings.profileStatisticianRoles), findsOneWidget);
      expect(find.text(strings.staffLinkPaused), findsOneWidget);
    });
  }

  testWidgets(
    'an active team has the statistics button; a paused one does not (S112)',
    (tester) async {
      final roster = FakeTeamRosterService()
        ..staffLinks = [
          _link('p1', 'Aces'),
          _link('p2', 'Wolves', active: false),
        ];

      await _load(tester, roster);

      expect(find.text(_en.statsAccessTitle), findsOneWidget);
      expect(find.text(_en.staffLinkLeave), findsNWidgets(2));
    },
  );
}
