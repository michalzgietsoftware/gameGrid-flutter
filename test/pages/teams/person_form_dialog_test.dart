import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:game_grid/controllers/team_editor_controller.dart';
import 'package:game_grid/design/app_theme.dart';
import 'package:game_grid/domain/app_error.dart';
import 'package:game_grid/domain/team_declaration.dart';
import 'package:game_grid/l10n/generated/app_localizations_en.dart';
import 'package:game_grid/l10n/generated/app_localizations_pl.dart';
import 'package:game_grid/models/team_person.dart';
import 'package:game_grid/models/team_profile.dart';
import 'package:game_grid/pages/teams/person_form_dialog.dart';
import 'package:game_grid/services/remote_config_service.dart';

import '../../fakes/fake_remote_config_service.dart';
import '../../fakes/fake_team_profile_service.dart';
import '../../fakes/fake_team_roster_service.dart';
import '../../helpers/bundled_fonts.dart';
import '../../helpers/pump_app.dart';
import '../../helpers/test_dependencies.dart';

final _en = AppLocalizationsEn();
final _pl = AppLocalizationsPl();

const _teamId = 'profile-1';

/// Opens the person form in a host page. [person] null is the add form.
Future<FakeTeamRosterService> _open(
  WidgetTester tester, {
  TeamPerson? person,
  List<TeamPerson> people = const [],
  Locale locale = const Locale('en'),
  bool textScale2 = false,
  bool dark = false,
}) async {
  // The form is taller than the default 800x600 test view: a tall view keeps every field on screen.
  tester.view.physicalSize = textScale2
      ? const Size(320, 640)
      : const Size(800, 1600);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
  final teams = FakeTeamProfileService(
    teams: [
      const TeamProfile(
        id: _teamId,
        name: 'Aces',
        isPublic: false,
        myRole: TeamManagerRole.owner,
      ),
    ],
  );
  final roster = FakeTeamRosterService(people: [...people]);
  final config = FakeRemoteConfigService()
    ..values[RemoteConfigKeys.minorAgeThreshold] = 15;
  final controller = TeamEditorController(_teamId, teams, roster, config);
  await controller.load();

  await pumpApp(
    tester,
    Builder(
      builder: (context) {
        final scaffold = Scaffold(
          body: Center(
            child: TextButton(
              onPressed: () {
                showPersonFormDialog(context, controller, person: person);
              },
              child: const Text('open'),
            ),
          ),
        );
        final child = dark
            ? Theme(data: AppTheme.dark(), child: scaffold)
            : scaffold;
        return textScale2
            ? MediaQuery(
                data: MediaQuery.of(context)
                    .copyWith(textScaler: const TextScaler.linear(2)),
                child: child,
              )
            : child;
      },
    ),
    deps: testAppDependencies(teamProfiles: teams, remoteConfig: config),
    locale: locale,
  );
  await tester.tap(find.text('open'));
  await tester.pumpAndSettle();
  return roster;
}

Finder _chip(String label) => find.widgetWithText(FilterChip, label);

void main() {
  setUpAll(loadBundledRoboto);

  testWidgets('number and position appear only with the player role', (
    tester,
  ) async {
    await _open(tester);

    expect(find.text(_en.personJerseyNumber), findsNothing);
    expect(find.text(_en.personPosition), findsNothing);

    await tester.tap(_chip(_en.teamRolePlayer));
    await tester.pumpAndSettle();

    expect(find.text(_en.personJerseyNumber), findsOneWidget);
    expect(find.text(_en.personPosition), findsOneWidget);

    await tester.tap(_chip(_en.teamRolePlayer));
    await tester.pumpAndSettle();

    expect(find.text(_en.personJerseyNumber), findsNothing);
  });

  testWidgets('the captain chip needs the player role', (tester) async {
    await _open(tester);

    FilterChip captain() =>
        tester.widget<FilterChip>(_chip(_en.teamRoleCaptain));
    expect(captain().onSelected, isNull);

    await tester.tap(_chip(_en.teamRolePlayer));
    await tester.pumpAndSettle();
    expect(captain().onSelected, isNotNull);
  });

  testWidgets('a minor checkbox locks the consent checkbox', (tester) async {
    await _open(tester);

    CheckboxListTile consent() => tester.widget<CheckboxListTile>(
      find.widgetWithText(CheckboxListTile, _en.personPublicConsent),
    );
    expect(consent().onChanged, isNotNull);

    await tester.tap(find.widgetWithText(CheckboxListTile, _en.personIsMinor));
    await tester.pumpAndSettle();

    expect(consent().onChanged, isNull);
  });

  testWidgets('an age below the threshold counts as minor', (tester) async {
    await _open(tester);

    await tester.enterText(find.widgetWithText(TextField, _en.personAge), '12');
    await tester.pumpAndSettle();

    expect(find.text(_en.personMinorByAge), findsOneWidget);
    expect(
      tester
          .widget<CheckboxListTile>(
            find.widgetWithText(CheckboxListTile, _en.personPublicConsent),
          )
          .onChanged,
      isNull,
    );
  });

  testWidgets('an empty save shows the roster messages and sends nothing', (
    tester,
  ) async {
    final opened = await _open(tester);

    await tester.tap(find.widgetWithText(FilledButton, _en.commonSave));
    await tester.pumpAndSettle();

    expect(find.text(_en.rosterErrorNames), findsOneWidget);
    expect(find.text(_en.rosterErrorRolesEmpty), findsOneWidget);
    expect(opened.recorder.countOf('add'), 0);
  });

  testWidgets('a player without a position shows the player message', (
    tester,
  ) async {
    final opened = await _open(tester);

    await tester.enterText(
      find.widgetWithText(TextField, _en.personFirstName),
      'Ana',
    );
    await tester.enterText(
      find.widgetWithText(TextField, _en.personLastName),
      'Nowak',
    );
    await tester.tap(_chip(_en.teamRolePlayer));
    await tester.pumpAndSettle();
    await tester.enterText(
      find.widgetWithText(TextField, _en.personJerseyNumber),
      '7',
    );
    await tester.tap(find.widgetWithText(FilledButton, _en.commonSave));
    await tester.pumpAndSettle();

    expect(find.text(_en.rosterErrorPlayerFields), findsOneWidget);
    expect(opened.recorder.countOf('add'), 0);
  });

  testWidgets('a valid player is added with the declared consent version', (
    tester,
  ) async {
    final opened = await _open(tester);

    await tester.enterText(
      find.widgetWithText(TextField, _en.personFirstName),
      'Ana',
    );
    await tester.enterText(
      find.widgetWithText(TextField, _en.personLastName),
      'Nowak',
    );
    await tester.tap(_chip(_en.teamRolePlayer));
    await tester.pumpAndSettle();
    await tester.enterText(
      find.widgetWithText(TextField, _en.personJerseyNumber),
      '7',
    );
    await tester.tap(find.byType(DropdownButtonFormField<VolleyballPosition>));
    await tester.pumpAndSettle();
    await tester.tap(find.text(_en.positionSetter).last);
    await tester.pumpAndSettle();
    await tester.tap(
      find.widgetWithText(CheckboxListTile, _en.personPublicConsent),
    );
    await tester.pumpAndSettle();

    await tester.tap(find.widgetWithText(FilledButton, _en.commonSave));
    await tester.pumpAndSettle();

    final add = opened.recorder.calls.lastWhere((c) => c.method == 'add');
    expect(add.args, [_teamId]);
    final saved = opened.people.single;
    expect(saved.firstName, 'Ana');
    expect(saved.jerseyNumber, 7);
    expect(saved.position, VolleyballPosition.setter);
    expect(saved.consentTextVersion, PublicConsentText.version);
    expect(find.text(_en.teamPersonAddTitle), findsNothing);
  });

  testWidgets('Polish labels and no overflow at 320 dp with text scale 2', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(320, 640);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await _open(tester, locale: const Locale('pl'), textScale2: true);

    expect(find.text(_pl.personFirstName), findsOneWidget);
    expect(find.text(_pl.personPublicConsent), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('dark theme at 320 dp and text scale 2 has no overflow', (
    tester,
  ) async {
    await _open(tester, textScale2: true, dark: true);

    expect(find.text(_en.personFirstName), findsOneWidget);
    expect(find.text(_en.personPublicConsent), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('a server teamRosterFull on add shows the roster text', (
    tester,
  ) async {
    final roster = await _open(tester);
    roster.addError = const Conflict(ConflictKind.teamRosterFull);

    await tester.enterText(
      find.widgetWithText(TextField, _en.personFirstName),
      'Ana',
    );
    await tester.enterText(
      find.widgetWithText(TextField, _en.personLastName),
      'Nowak',
    );
    await tester.tap(_chip(_en.teamRoleDoctor));
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(FilledButton, _en.commonSave));
    await tester.pumpAndSettle();

    expect(find.text(_en.rosterErrorFull), findsOneWidget);
    expect(roster.recorder.countOf('add'), 1);
  });

  testWidgets('a server duplicate jersey on edit shows the number text', (
    tester,
  ) async {
    final ana = TeamPerson(
      id: 'p1',
      teamProfileId: _teamId,
      firstName: 'Ana',
      lastName: 'Nowak',
      roles: const [TeamRole.player],
      jerseyNumber: 7,
      position: VolleyballPosition.setter,
    );
    final roster = await _open(tester, person: ana, people: [ana]);
    roster.updateError = const Conflict(ConflictKind.duplicateJerseyNumber);

    await tester.tap(find.widgetWithText(FilledButton, _en.commonSave));
    await tester.pumpAndSettle();

    expect(find.text(_en.rosterErrorJerseyTaken(7)), findsOneWidget);
  });

  testWidgets('a server duplicate captain on edit shows the captain text', (
    tester,
  ) async {
    final ana = TeamPerson(
      id: 'p1',
      teamProfileId: _teamId,
      firstName: 'Ana',
      lastName: 'Nowak',
      roles: const [TeamRole.player],
      jerseyNumber: 7,
      position: VolleyballPosition.setter,
    );
    final roster = await _open(tester, person: ana, people: [ana]);
    roster.updateError = const Conflict(ConflictKind.duplicateCaptain);

    await tester.tap(_chip(_en.teamRoleCaptain));
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(FilledButton, _en.commonSave));
    await tester.pumpAndSettle();

    expect(find.text(_en.rosterErrorCaptainTaken), findsOneWidget);
  });
}
