import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:game_grid/app_dependencies.dart';
import 'package:game_grid/controllers/staff_link_token_store.dart';
import 'package:game_grid/domain/build_info.dart';
import 'package:game_grid/domain/feature_flags.dart';
import 'package:game_grid/l10n/generated/app_localizations_en.dart';
import 'package:game_grid/l10n/generated/app_localizations_pl.dart';
import 'package:game_grid/models/app_user.dart';
import 'package:game_grid/models/auth_models.dart';
import 'package:game_grid/pages/teams/accept_staff_link_page.dart';

import '../../fakes/fake_auth_service.dart';
import '../../fakes/fake_preferences_service.dart';
import '../../fakes/fake_team_roster_service.dart';
import '../../helpers/bundled_fonts.dart';
import '../../helpers/pump_app.dart';
import '../../helpers/test_dependencies.dart';

final _en = AppLocalizationsEn();
final _pl = AppLocalizationsPl();

const _fragment = 't=fake-token-0123456789abcdef';

/// Dependencies with the session settled: signed in as a user, or signed out.
Future<AppDependencies> _deps(
  WidgetTester tester, {
  required FakeTeamRosterService roster,
  required bool signedIn,
}) async {
  final deps = fakeDependencies(
    preferences: FakePreferencesService(),
    flags: const FeatureFlags.allOn(),
    buildInfo: const BuildInfo(version: 'test', envName: 'local'),
    teamRoster: roster,
  );
  final auth = deps.auth as FakeAuthService;
  if (signedIn) {
    auth.currentUser = const AppUser(id: 'user-1', email: 'stat@example.com');
  }
  deps.session.start();
  if (!signedIn) auth.emit(AuthEvent.signedOut);
  await tester.pump();
  await tester.pump();
  return deps;
}

/// Phone width with text scale 2: the layout rule of the app (S-wide rule, 320 dp).
Future<void> _narrow(WidgetTester tester) async {
  tester.view.physicalSize = const Size(320, 640);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
}

Widget _page(StaffLinkTokenStore store, String fragment) => MediaQuery(
  data: const MediaQueryData(
    size: Size(320, 640),
    textScaler: TextScaler.linear(2),
  ),
  child: AcceptStaffLinkPage(store: store, fragment: fragment),
);

void main() {
  setUpAll(loadBundledRoboto);

  testWidgets('the fragment token is kept in the store, not in a query', (
    tester,
  ) async {
    final roster = FakeTeamRosterService();
    final store = StaffLinkTokenStore();
    final deps = await _deps(tester, roster: roster, signedIn: true);

    await pumpApp(tester, _page(store, _fragment), deps: deps);
    await tester.pump();

    expect(store.token, 'fake-token-0123456789abcdef');
  });

  testWidgets(
    'signed out: sign-in and registration are offered, the token is kept',
    (tester) async {
      final roster = FakeTeamRosterService();
      final store = StaffLinkTokenStore();
      final deps = await _deps(tester, roster: roster, signedIn: false);

      await pumpApp(tester, _page(store, _fragment), deps: deps);
      await tester.pump();

      expect(find.text(_en.staffLinkSignInPrompt), findsOneWidget);
      expect(find.text(_en.staffLinkSignIn), findsOneWidget);
      expect(find.text(_en.staffLinkRegister), findsOneWidget);
      expect(store.token, isNotNull);
      expect(roster.recorder.countOf('claimStaffLink'), 0);
    },
  );

  testWidgets(
    'signed in: the declaration is required before the role is accepted',
    (tester) async {
      final roster = FakeTeamRosterService();
      final store = StaffLinkTokenStore();
      final deps = await _deps(tester, roster: roster, signedIn: true);

      await pumpApp(tester, _page(store, _fragment), deps: deps);
      await tester.pump();
      await tester.tap(find.text(_en.staffLinkAcceptButton));
      await tester.pump();

      expect(find.text(_en.staffLinkDeclarationRequired), findsOneWidget);
      expect(roster.recorder.countOf('claimStaffLink'), 0);
    },
  );

  testWidgets(
    'accepting with the declaration shows the team and drops the token',
    (tester) async {
      final roster = FakeTeamRosterService();
      final store = StaffLinkTokenStore();
      final deps = await _deps(tester, roster: roster, signedIn: true);

      await pumpApp(tester, _page(store, _fragment), deps: deps);
      await tester.pump();
      await tester.tap(find.byType(CheckboxListTile));
      await tester.pump();
      await tester.tap(find.text(_en.staffLinkAcceptButton));
      await tester.pumpAndSettle();

      expect(find.text(_en.staffLinkAccepted('Aces')), findsOneWidget);
      expect(roster.recorder.countOf('claimStaffLink'), 1);
      expect(store.token, isNull);
    },
  );

  testWidgets(
    'an invalid token shows the invalid text at the preview and drops the token',
    (tester) async {
      final roster = FakeTeamRosterService();
      final store = StaffLinkTokenStore();
      final deps = await _deps(tester, roster: roster, signedIn: true);

      await pumpApp(
        tester,
        _page(store, 't=another-token-0123456789'),
        deps: deps,
      );
      await tester.pumpAndSettle();

      expect(find.text(_en.staffLinkInvalid), findsOneWidget);
      expect(roster.recorder.countOf('claimStaffLink'), 0);
      expect(store.token, isNull);
    },
  );

  testWidgets('no token at all signed in shows the open-again text', (
    tester,
  ) async {
    final roster = FakeTeamRosterService();
    final deps = await _deps(tester, roster: roster, signedIn: true);

    await pumpApp(tester, _page(StaffLinkTokenStore(), ''), deps: deps);
    await tester.pump();

    expect(find.text(_en.staffLinkOpenAgain), findsOneWidget);
    expect(find.text(_en.staffLinkInvalid), findsNothing);
  });

  for (final (label, locale, strings) in [
    ('English', const Locale('en'), _en),
    ('Polish', const Locale('pl'), _pl),
  ]) {
    testWidgets(
      'at 320 dp and text scale 2 in $label there is no overflow (signed out)',
      (tester) async {
        await _narrow(tester);
        final roster = FakeTeamRosterService();
        final deps = await _deps(tester, roster: roster, signedIn: false);

        await pumpApp(
          tester,
          _page(
            StaffLinkTokenStore()..remember('fake-token-0123456789abcdef'),
            _fragment,
          ),
          deps: deps,
          locale: locale,
        );
        await tester.pump();

        expect(tester.takeException(), isNull);
        expect(find.text(strings.staffLinkSignInPrompt), findsOneWidget);
      },
    );

    testWidgets(
      'at 320 dp and text scale 2 in $label there is no overflow (accept form)',
      (tester) async {
        await _narrow(tester);
        final roster = FakeTeamRosterService();
        final deps = await _deps(tester, roster: roster, signedIn: true);

        await pumpApp(
          tester,
          _page(StaffLinkTokenStore(), _fragment),
          deps: deps,
          locale: locale,
        );
        await tester.pump();

        expect(tester.takeException(), isNull);
        expect(find.text(strings.staffLinkDeclaration('Aces')), findsOneWidget);
      },
    );
  }

  testWidgets(
    'signed in without a token asks to open the invitation link again',
    (tester) async {
      final roster = FakeTeamRosterService();
      final deps = await _deps(tester, roster: roster, signedIn: true);

      await pumpApp(tester, _page(StaffLinkTokenStore(), ''), deps: deps);
      await tester.pump();

      expect(find.text(_en.staffLinkOpenAgain), findsOneWidget);
      expect(find.text(_en.staffLinkInvalid), findsNothing);
      expect(roster.recorder.countOf('peekStaffLink'), 0);
    },
  );

  testWidgets(
    'the team is previewed, not claimed, before the declaration is shown',
    (tester) async {
      final roster = FakeTeamRosterService();
      final store = StaffLinkTokenStore();
      final deps = await _deps(tester, roster: roster, signedIn: true);

      await pumpApp(tester, _page(store, _fragment), deps: deps);
      await tester.pump();

      expect(roster.recorder.countOf('peekStaffLink'), 1);
      expect(roster.recorder.countOf('claimStaffLink'), 0);
      expect(find.text(_en.staffLinkDeclaration('Aces')), findsOneWidget);
      expect(store.token, isNotNull);
    },
  );

  testWidgets('a refused preview shows the invalid text and drops the token', (
    tester,
  ) async {
    final roster = FakeTeamRosterService();
    final store = StaffLinkTokenStore();
    final deps = await _deps(tester, roster: roster, signedIn: true);

    await pumpApp(
      tester,
      _page(store, 't=another-token-0123456789'),
      deps: deps,
    );
    await tester.pump();

    expect(find.text(_en.staffLinkInvalid), findsOneWidget);
    expect(find.byType(CheckboxListTile), findsNothing);
    expect(store.token, isNull);
  });
}
