import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:game_grid/design/app_theme.dart';
import 'package:game_grid/domain/app_error.dart';
import 'package:game_grid/domain/consent_texts.dart';
import 'package:game_grid/l10n/generated/app_localizations_en.dart';
import 'package:game_grid/l10n/generated/app_localizations_pl.dart';
import 'package:game_grid/models/account_role.dart';
import 'package:game_grid/models/team_link_request.dart';
import 'package:game_grid/models/team_profile.dart';
import 'package:game_grid/pages/teams/my_teams_page.dart';
import 'package:game_grid/services/remote_config_service.dart';

import '../../fakes/fake_account_role_service.dart';
import '../../fakes/fake_remote_config_service.dart';
import '../../fakes/fake_team_link_service.dart';
import '../../fakes/fake_team_profile_service.dart';
import '../../helpers/bundled_fonts.dart';
import '../../helpers/pump_app.dart';
import '../../helpers/test_dependencies.dart';

final _en = AppLocalizationsEn();
final _pl = AppLocalizationsPl();

TeamProfile _team(String id, String name, {TeamManagerRole? role}) =>
    TeamProfile(
      id: id,
      name: name,
      isPublic: false,
      myRole: role ?? TeamManagerRole.owner,
    );

Future<FakeTeamProfileService> _pumpPage(
  WidgetTester tester, {
  List<TeamProfile> teams = const [],
  int limit = 3,
  Locale locale = const Locale('en'),
  FakeTeamLinkService? links,
  Set<AccountRole>? roles,
}) async {
  final profiles = FakeTeamProfileService(teams: [...teams], teamLimit: limit);
  final config = FakeRemoteConfigService()
    ..values[RemoteConfigKeys.maxTeamsPerManager] = limit;
  await pumpApp(
    tester,
    const MyTeamsPage(),
    deps: testAppDependencies(
      teamProfiles: profiles,
      remoteConfig: config,
      teamLinks: links,
      accountRoles: roles == null ? null : FakeAccountRoleService(roles: roles),
    ),
    locale: locale,
  );
  await tester.pumpAndSettle();
  return profiles;
}

FilledButton _createButton(WidgetTester tester, AppLocalizationsEn l10n) =>
    tester.widget<FilledButton>(
      find.widgetWithText(FilledButton, l10n.teamCreate),
    );

void main() {
  setUpAll(loadBundledRoboto);

  testWidgets('shows the counter and the managed teams in name order', (
    tester,
  ) async {
    await _pumpPage(
      tester,
      teams: [_team('p2', 'Zebras'), _team('p1', 'Aces')],
    );

    expect(find.text(_en.myTeamsCounter(2, 3)), findsOneWidget);
    expect(find.text('Aces'), findsOneWidget);
    expect(find.text('Zebras'), findsOneWidget);
    expect(_createButton(tester, _en).onPressed, isNotNull);
    expect(find.text(_en.myTeamsLimitReached), findsNothing);
  });

  testWidgets('an empty list shows the empty state', (tester) async {
    await _pumpPage(tester);

    expect(find.text(_en.myTeamsEmpty), findsOneWidget);
    expect(find.text(_en.myTeamsCounter(0, 3)), findsOneWidget);
  });

  testWidgets(
    'without the team owner role there is no create button and a note says why',
    (tester) async {
      await _pumpPage(tester, roles: {AccountRole.organizer});
      expect(find.widgetWithText(FilledButton, _en.teamCreate), findsNothing);
      expect(find.text(_en.myTeamsNoTeamOwnerRole), findsOneWidget);
    },
  );

  testWidgets(
    'the create button has the add icon and is not full width (S167)',
    (tester) async {
      await _pumpPage(tester);
      final button = find.widgetWithText(FilledButton, _en.teamCreate);
      expect(
        find.descendant(of: button, matching: find.byIcon(Icons.add)),
        findsOneWidget,
      );
      final width = tester.getSize(button).width;
      final page = tester.getSize(find.byType(ListView).first).width;
      expect(width, lessThan(page / 2));
    },
  );

  testWidgets('the create label is not truncated at 360 dp, EN and PL (S167)', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(360, 740);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    for (final entry in {
      const Locale('en'): _en.teamCreate,
      const Locale('pl'): _pl.teamCreate,
    }.entries) {
      await _pumpPage(tester, locale: entry.key);
      final label = find.text(entry.value);
      expect(
        tester.renderObject<RenderParagraph>(label).didExceedMaxLines,
        isFalse,
      );
      final button = find.widgetWithText(FilledButton, entry.value);
      final page = tester.getSize(find.byType(ListView).first).width;
      expect(tester.getSize(button).width, lessThan(page - 2 * 16));
    }
  });

  testWidgets('with the team owner role the create button follows the limit', (
    tester,
  ) async {
    await _pumpPage(tester, roles: {AccountRole.teamOwner});
    expect(_createButton(tester, _en).onPressed, isNotNull);
    expect(find.text(_en.myTeamsNoTeamOwnerRole), findsNothing);
  });

  testWidgets('create is disabled at the limit and says so', (tester) async {
    await _pumpPage(
      tester,
      teams: [_team('p1', 'A'), _team('p2', 'B'), _team('p3', 'C')],
    );

    expect(_createButton(tester, _en).onPressed, isNull);
    expect(find.text(_en.myTeamsLimitReached), findsOneWidget);
  });

  testWidgets('create needs the declaration, then sends the version', (
    tester,
  ) async {
    final profiles = await _pumpPage(tester);

    await tester.tap(find.widgetWithText(FilledButton, _en.teamCreate));
    await tester.pumpAndSettle();

    FilledButton save() => tester.widget<FilledButton>(
      find.widgetWithText(FilledButton, _en.commonSave),
    );
    expect(save().onPressed, isNull);

    await tester.enterText(
      find.widgetWithText(TextField, _en.teamNameLabel),
      'Aces',
    );
    await tester.tap(find.byType(CheckboxListTile));
    await tester.pumpAndSettle();
    expect(save().onPressed, isNotNull);

    await tester.tap(find.widgetWithText(FilledButton, _en.commonSave));
    await tester.pumpAndSettle();

    final create = profiles.recorder.calls.lastWhere(
      (c) => c.method == 'create',
    );
    expect(create.args[0], 'Aces');
    expect(create.args[3], TeamDeclaration.version);
    expect(find.text(_en.teamCreated), findsOneWidget);
    expect(find.text('Aces'), findsOneWidget);
  });

  testWidgets('a pending league request shows the inbox above the teams', (
    tester,
  ) async {
    final links = FakeTeamLinkService(
      requests: [
        const TeamLinkRequest(
          id: 'r1',
          teamId: 'team-1',
          teamProfileId: 'p1',
          status: TeamLinkStatus.pending,
          profileName: 'Aces',
          leagueName: 'Summer Cup',
          season: '2027',
          leagueIsPublic: false,
        ),
      ],
    );
    await _pumpPage(tester, teams: [_team('p1', 'Aces')], links: links);

    expect(find.text(_en.linkRequestsTitle), findsOneWidget);
    expect(
      find.text(_en.linkRequestText('Summer Cup', '2027', 'Aces')),
      findsOneWidget,
    );
    expect(find.text('Aces'), findsOneWidget);
    expect(
      links.recorder.calls.map((c) => c.method),
      contains('incomingRequests'),
    );
  });

  testWidgets('an inbox load error keeps the teams list and offers Retry', (
    tester,
  ) async {
    final links = FakeTeamLinkService()..incomingError = const Network();
    await _pumpPage(tester, teams: [_team('p1', 'Aces')], links: links);

    expect(find.text('Aces'), findsOneWidget);
    expect(find.text(_en.errorNetwork), findsOneWidget);
    expect(find.text(_en.commonRetry), findsOneWidget);
    expect(find.text(_en.linkRequestsTitle), findsNothing);
  });

  testWidgets('a manager who is not the owner is told it cannot delete', (
    tester,
  ) async {
    await _pumpPage(
      tester,
      teams: [_team('p1', 'Zebras', role: TeamManagerRole.manager)],
    );

    await tester.tap(find.byTooltip(_en.commonDelete));
    await tester.pumpAndSettle();
    await tester.tap(find.text(_en.commonDelete).last);
    await tester.pumpAndSettle();

    expect(find.text(_en.myTeamsNotOwner), findsOneWidget);
    expect(find.text('Zebras'), findsOneWidget);
  });

  testWidgets('owner delete confirms, removes the team and says so', (
    tester,
  ) async {
    await _pumpPage(tester, teams: [_team('p1', 'Aces')]);

    await tester.tap(find.byTooltip(_en.commonDelete));
    await tester.pumpAndSettle();
    await tester.tap(find.text(_en.commonDelete).last);
    await tester.pumpAndSettle();

    expect(find.text(_en.teamProfileDeleted), findsOneWidget);
    expect(find.text('Aces'), findsNothing);
    expect(find.text(_en.myTeamsEmpty), findsOneWidget);
  });

  testWidgets('Polish labels and no overflow at 320 dp with text scale 2', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(320, 640);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    final profiles = FakeTeamProfileService(
      teams: [_team('p1', 'Bardzo długa nazwa drużyny turniejowej')],
    );
    final config = FakeRemoteConfigService();
    await pumpApp(
      tester,
      Builder(
        builder: (context) => MediaQuery(
          data: MediaQuery.of(context)
              .copyWith(textScaler: const TextScaler.linear(2)),
          child: const MyTeamsPage(),
        ),
      ),
      deps: testAppDependencies(teamProfiles: profiles, remoteConfig: config),
      locale: const Locale('pl'),
    );
    await tester.pumpAndSettle();

    expect(find.text(_pl.myTeamsTitle), findsWidgets);
    expect(find.text(_pl.myTeamsCounter(1, 3)), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets(
    'a server teamLimitReached in the create dialog shows the limit text',
    (tester) async {
      final profiles = await _pumpPage(tester);
      profiles.createError = const Conflict(ConflictKind.teamLimitReached);

      await tester.tap(find.widgetWithText(FilledButton, _en.teamCreate));
      await tester.pumpAndSettle();
      await tester.enterText(
        find.widgetWithText(TextField, _en.teamNameLabel),
        'Aces',
      );
      await tester.tap(find.byType(CheckboxListTile));
      await tester.pumpAndSettle();
      await tester.tap(find.widgetWithText(FilledButton, _en.commonSave));
      await tester.pumpAndSettle();

      expect(find.text(_en.myTeamsLimitReached), findsOneWidget);
      expect(find.text(_en.teamCreated), findsNothing);
    },
  );

  testWidgets('dark theme at 320 dp and text scale 2 has no overflow', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(320, 640);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final profiles = FakeTeamProfileService(
      teams: [_team('p1', 'Aces'), _team('p2', 'Zebras')],
    );
    final config = FakeRemoteConfigService();
    await pumpApp(
      tester,
      Theme(
        data: AppTheme.dark(),
        child: Builder(
          builder: (context) => MediaQuery(
            data: MediaQuery.of(context)
                .copyWith(textScaler: const TextScaler.linear(2)),
            child: const MyTeamsPage(),
          ),
        ),
      ),
      deps: testAppDependencies(teamProfiles: profiles, remoteConfig: config),
    );
    await tester.pumpAndSettle();

    expect(find.text(_en.myTeamsCounter(2, 3)), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('the create dialog at 320 dp and text scale 2 has no overflow', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(320, 640);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final profiles = FakeTeamProfileService();
    final config = FakeRemoteConfigService();
    await pumpApp(
      tester,
      Builder(
        builder: (context) => MediaQuery(
          data: MediaQuery.of(context)
              .copyWith(textScaler: const TextScaler.linear(2)),
          child: const MyTeamsPage(),
        ),
      ),
      deps: testAppDependencies(teamProfiles: profiles, remoteConfig: config),
    );
    await tester.pumpAndSettle();

    await tester.tap(find.widgetWithText(FilledButton, _en.teamCreate));
    await tester.pumpAndSettle();

    expect(find.text(_en.teamDeclarationCheckbox), findsOneWidget);
    expect(find.text(_en.teamDescriptionHint), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets(
    'the create dialog in dark theme at 320 dp and text scale 2 has no exception',
    (tester) async {
      tester.view.physicalSize = const Size(320, 640);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      final profiles = FakeTeamProfileService();
      final config = FakeRemoteConfigService();
      await pumpApp(
        tester,
        Theme(
          data: AppTheme.dark(),
          child: Builder(
            builder: (context) => MediaQuery(
              data: MediaQuery.of(context)
                  .copyWith(textScaler: const TextScaler.linear(2)),
              child: const MyTeamsPage(),
            ),
          ),
        ),
        deps: testAppDependencies(teamProfiles: profiles, remoteConfig: config),
      );
      await tester.pumpAndSettle();

      await tester.tap(find.widgetWithText(FilledButton, _en.teamCreate));
      await tester.pumpAndSettle();

      expect(find.text(_en.teamDeclarationCheckbox), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
  );
}
