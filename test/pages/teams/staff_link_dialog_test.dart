import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:game_grid/domain/build_info.dart';
import 'package:game_grid/domain/feature_flags.dart';
import 'package:game_grid/controllers/staff_link_controller.dart';
import 'package:game_grid/domain/consent_texts.dart';
import 'package:game_grid/l10n/generated/app_localizations_en.dart';
import 'package:game_grid/l10n/generated/app_localizations_pl.dart';
import 'package:game_grid/models/team_person.dart';
import 'package:game_grid/pages/teams/staff_link_dialog.dart';

import '../../fakes/fake_team_roster_service.dart';
import '../../helpers/bundled_fonts.dart';
import '../../helpers/pump_app.dart';
import '../../helpers/test_dependencies.dart';
import '../../fakes/fake_preferences_service.dart';

final _en = AppLocalizationsEn();
final _pl = AppLocalizationsPl();

const _siteUrl = 'https://smyle.example';

TeamPerson _person({bool statistician = true, bool linked = false}) =>
    TeamPerson(
      id: 'person-1',
      teamProfileId: 'team-1',
      firstName: 'Ola',
      lastName: 'Nowak',
      roles: [if (statistician) TeamRole.statistician],
      isAccountLinked: linked,
    );

Widget _host(StaffLinkActions actions) => MediaQuery(
  data: const MediaQueryData(
    size: Size(320, 640),
    textScaler: TextScaler.linear(2),
  ),
  child: Scaffold(body: SingleChildScrollView(child: actions)),
);

StaffLinkActions _actions(
  StaffLinkController controller, {
  required TeamPerson person,
  String siteUrl = _siteUrl,
  VoidCallback? onLinked,
}) => StaffLinkActions(
  controller: controller,
  person: person,
  teamName: 'Aces',
  siteUrl: siteUrl,
  onLinked: onLinked,
);

void main() {
  setUpAll(loadBundledRoboto);

  testWidgets(
    'shows "This is me" and "Invite" for an unlinked statistician entry',
    (tester) async {
      final roster = FakeTeamRosterService(people: [_person()]);
      final controller = StaffLinkController(roster);
      addTearDown(controller.dispose);

      await pumpApp(
        tester,
        _host(_actions(controller, person: _person())),
        deps: fakeDependencies(
          preferences: FakePreferencesService(),
          flags: const FeatureFlags.allOn(),
          buildInfo: const BuildInfo(version: 'test', envName: 'local'),
          teamRoster: roster,
        ),
      );

      expect(find.text(_en.staffLinkThisIsMe), findsOneWidget);
      expect(find.text(_en.staffLinkInvite), findsOneWidget);
    },
  );

  testWidgets('hidden for a linked entry and for a non-statistician entry', (
    tester,
  ) async {
    final roster = FakeTeamRosterService();
    final controller = StaffLinkController(roster);
    addTearDown(controller.dispose);

    for (final person in [
      _person(linked: true),
      _person(statistician: false),
    ]) {
      await pumpApp(
        tester,
        _host(_actions(controller, person: person)),
        deps: fakeDependencies(
          preferences: FakePreferencesService(),
          flags: const FeatureFlags.allOn(),
          buildInfo: const BuildInfo(version: 'test', envName: 'local'),
          teamRoster: roster,
        ),
      );
      expect(find.text(_en.staffLinkThisIsMe), findsNothing);
      expect(find.text(_en.staffLinkInvite), findsNothing);
    }
  });

  testWidgets('the invite is left out without SITE_URL', (tester) async {
    final roster = FakeTeamRosterService();
    final controller = StaffLinkController(roster);
    addTearDown(controller.dispose);

    await pumpApp(
      tester,
      _host(_actions(controller, person: _person(), siteUrl: '')),
      deps: fakeDependencies(
        preferences: FakePreferencesService(),
        flags: const FeatureFlags.allOn(),
        buildInfo: const BuildInfo(version: 'test', envName: 'local'),
        teamRoster: roster,
      ),
    );

    expect(find.text(_en.staffLinkThisIsMe), findsOneWidget);
    expect(find.text(_en.staffLinkInvite), findsNothing);
  });

  testWidgets(
    '"This is me": the declaration is needed, then the link is made and reported',
    (tester) async {
      final roster = FakeTeamRosterService(people: [_person()]);
      final controller = StaffLinkController(roster);
      addTearDown(controller.dispose);
      var linked = false;

      await pumpApp(
        tester,
        _host(
          _actions(
            controller,
            person: _person(),
            onLinked: () => linked = true,
          ),
        ),
        deps: fakeDependencies(
          preferences: FakePreferencesService(),
          flags: const FeatureFlags.allOn(),
          buildInfo: const BuildInfo(version: 'test', envName: 'local'),
          teamRoster: roster,
        ),
      );

      await tester.tap(find.text(_en.staffLinkThisIsMe));
      await tester.pumpAndSettle();
      final dialog = find.byType(AlertDialog);
      expect(
        find.descendant(
          of: dialog,
          matching: find.text(_en.staffLinkDeclaration('Aces')),
        ),
        findsOneWidget,
      );

      // Confirm without the checkbox: nothing is sent.
      await tester.tap(
        find.descendant(of: dialog, matching: find.byType(FilledButton)),
      );
      await tester.pumpAndSettle();
      expect(roster.recorder.countOf('linkSelf'), 0);

      await tester.tap(
        find.descendant(of: dialog, matching: find.byType(CheckboxListTile)),
      );
      await tester.pump();
      await tester.tap(
        find.descendant(of: dialog, matching: find.byType(FilledButton)),
      );
      await tester.pumpAndSettle();

      final call = roster.recorder.calls.single;
      expect(call.method, 'linkSelf');
      expect(call.args, ['person-1', StatisticianDeclaration.version]);
      expect(linked, isTrue);
      expect(find.byType(AlertDialog), findsNothing);
      expect(find.text(_en.staffLinkThisIsMe), findsNothing);
    },
  );

  testWidgets('"Invite" creates a link and shows its copy action and QR code', (
    tester,
  ) async {
    final roster = FakeTeamRosterService(people: [_person()]);
    final controller = StaffLinkController(roster);
    addTearDown(controller.dispose);

    await pumpApp(
      tester,
      _host(_actions(controller, person: _person())),
      deps: fakeDependencies(
        preferences: FakePreferencesService(),
        flags: const FeatureFlags.allOn(),
        buildInfo: const BuildInfo(version: 'test', envName: 'local'),
        teamRoster: roster,
      ),
    );

    await tester.tap(find.text(_en.staffLinkInvite));
    await tester.pumpAndSettle();

    expect(roster.recorder.countOf('createStaffLink'), 1);
    expect(find.text(_en.staffLinkInviteHint), findsOneWidget);
    expect(find.text(_en.shareCopyLink), findsOneWidget);
    expect(find.text(_en.qrShow), findsOneWidget);
    // Closing the dialog drops the link from the controller.
    await tester.tap(find.text(_en.qrClose));
    await tester.pumpAndSettle();
    expect(controller.link, isNull);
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
      final roster = FakeTeamRosterService(people: [_person()]);
      final controller = StaffLinkController(roster);
      addTearDown(controller.dispose);

      await pumpApp(
        tester,
        _host(_actions(controller, person: _person())),
        deps: fakeDependencies(
          preferences: FakePreferencesService(),
          flags: const FeatureFlags.allOn(),
          buildInfo: const BuildInfo(version: 'test', envName: 'local'),
          teamRoster: roster,
        ),
        locale: locale,
      );

      expect(tester.takeException(), isNull);
      expect(find.text(strings.staffLinkThisIsMe), findsOneWidget);
    });
  }
}
