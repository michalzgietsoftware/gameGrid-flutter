import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:game_grid/l10n/generated/app_localizations_en.dart';
import 'package:game_grid/l10n/generated/app_localizations_pl.dart';
import 'package:game_grid/models/team_person.dart';
import 'package:game_grid/models/team_profile.dart';
import 'package:game_grid/pages/teams/team_editor_page.dart';

import '../../fakes/fake_remote_config_service.dart';
import '../../fakes/fake_team_profile_service.dart';
import '../../fakes/fake_team_roster_service.dart';
import '../../helpers/bundled_fonts.dart';
import '../../helpers/pump_app.dart';
import '../../helpers/test_dependencies.dart';

final _en = AppLocalizationsEn();
final _pl = AppLocalizationsPl();

const _teamId = 'profile-1';

TeamPerson _person(
  String id,
  String first,
  String last, {
  List<TeamRole> roles = const [TeamRole.player],
  int? jersey = 7,
  VolleyballPosition? position = VolleyballPosition.setter,
}) => TeamPerson(
  id: id,
  teamProfileId: _teamId,
  firstName: first,
  lastName: last,
  roles: roles,
  jerseyNumber: jersey,
  position: position,
);

void main() {
  setUpAll(loadBundledRoboto);

  testWidgets(
    'the editor with a roster at 320 dp and text scale 2 in Polish has no overflow',
    (tester) async {
      tester.view.physicalSize = const Size(320, 640);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      final teams = FakeTeamProfileService(
        teams: const [
          TeamProfile(
            id: _teamId,
            name: 'Aces',
            city: 'Kraków',
            description: 'Opis drużyny',
            isPublic: false,
            myRole: TeamManagerRole.owner,
          ),
        ],
      );
      final roster = FakeTeamRosterService(
        people: [
          _person('p1', 'Ana', 'Nowak', jersey: 7),
          _person('p2', 'Ewa', 'Bardzo Długa', jersey: 8),
          _person(
            'h1',
            'Jan',
            'Kot',
            roles: const [TeamRole.headCoach],
            jersey: null,
            position: null,
          ),
        ],
      );
      final config = FakeRemoteConfigService();

      await pumpApp(
        tester,
        Builder(
          builder: (context) => MediaQuery(
            data: MediaQuery.of(context)
                .copyWith(textScaler: const TextScaler.linear(2)),
            child: const TeamEditorPage(teamProfileId: _teamId),
          ),
        ),
        deps: testAppDependencies(
          teamProfiles: teams,
          teamRoster: roster,
          remoteConfig: config,
        ),
        locale: const Locale('pl'),
      );
      await tester.pumpAndSettle();

      expect(find.text(_pl.teamDetailsTitle), findsOneWidget);
      // The page is a lazy ListView: scroll the roster into view before asserting on it.
      final scrollable = find
          .descendant(
            of: find.byType(ListView),
            matching: find.byType(Scrollable),
          )
          .first;
      await tester.scrollUntilVisible(
        find.text('Jan Kot'),
        200,
        scrollable: scrollable,
      );
      expect(find.text('Ana Nowak'), findsOneWidget);
      expect(find.text('Jan Kot'), findsOneWidget);
      await tester.scrollUntilVisible(
        find.text(_pl.teamPersonAdd),
        200,
        scrollable: scrollable,
      );
      expect(find.text(_pl.teamPersonAdd), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets('a team the caller does not manage shows the not-found text', (
    tester,
  ) async {
    await pumpApp(
      tester,
      const TeamEditorPage(teamProfileId: _teamId),
      deps: testAppDependencies(
        teamProfiles: FakeTeamProfileService(),
        teamRoster: FakeTeamRosterService(),
        remoteConfig: FakeRemoteConfigService(),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text(_en.errorNotFound), findsOneWidget);
    expect(find.text(_en.teamDetailsTitle), findsNothing);
  });

  testWidgets('shows the data notice and the privacy policy link (S101)', (
    tester,
  ) async {
    final teams = FakeTeamProfileService(
      teams: const [
        TeamProfile(
          id: _teamId,
          name: 'Aces',
          city: null,
          description: null,
          isPublic: false,
          myRole: TeamManagerRole.owner,
        ),
      ],
    );

    await pumpApp(
      tester,
      const TeamEditorPage(teamProfileId: _teamId),
      deps: testAppDependencies(
        teamProfiles: teams,
        teamRoster: FakeTeamRosterService(),
        remoteConfig: FakeRemoteConfigService(),
      ),
    );
    await tester.pumpAndSettle();

    final notice = find.text(_en.teamDataNotice);
    await tester.scrollUntilVisible(
      notice,
      200,
      scrollable: find
          .descendant(
            of: find.byType(ListView),
            matching: find.byType(Scrollable),
          )
          .first,
    );
    expect(notice, findsOneWidget);
    // One in the version footer, one under the editor's notice.
    expect(find.text(_en.privacyPolicyLink), findsNWidgets(2));
  });
}
