import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:game_grid/controllers/members_controller.dart';
import 'package:game_grid/design/tokens.dart';
import 'package:game_grid/domain/app_error.dart';
import 'package:game_grid/domain/build_info.dart';
import 'package:game_grid/domain/feature_flags.dart';
import 'package:game_grid/domain/league_rules.dart';
import 'package:game_grid/l10n/generated/app_localizations.dart';
import 'package:game_grid/models/league_member.dart';
import 'package:game_grid/pages/league/members_tab.dart';

import '../../fakes/fake_league_member_service.dart';
import '../../fakes/fake_preferences_service.dart';
import '../../helpers/bundled_fonts.dart';
import '../../helpers/pump_app.dart';
import '../../helpers/test_dependencies.dart';

const _league = 'l1';
final _rules = LeagueRules(const FeatureFlags.allOn());

/// The fake keeps e-mails as given; [withEmails] false gives the admin's view (the RPC sends none).
FakeLeagueMemberService _service({bool withEmails = true}) =>
    FakeLeagueMemberService(
      membersByLeague: {
        _league: [
          LeagueMember(
            userId: 'owner',
            role: LeagueRole.owner,
            fullName: 'Olga Owner',
            email: withEmails ? 'owner@example.com' : null,
          ),
          const LeagueMember(
            userId: 'ann',
            role: LeagueRole.viewer,
            fullName: 'Ann',
          ),
          const LeagueMember(userId: 'bob', role: LeagueRole.admin),
        ],
      },
    );

/// Long names and addresses in both locales' widths: the layout must hold them at 320 dp.
FakeLeagueMemberService _longService() => FakeLeagueMemberService(
  membersByLeague: {
    _league: const [
      LeagueMember(
        userId: 'owner',
        role: LeagueRole.owner,
        fullName: 'Bartłomiej Maksymilian Wiśniewski-Kowalczyk',
        email: 'bartlomiej.maksymilian.wisniewski@example.com',
      ),
      LeagueMember(
        userId: 'ann',
        role: LeagueRole.admin,
        fullName: 'Anna Sobczak-Mazurkiewicz',
        email: 'anna.sobczak-mazurkiewicz@example.com',
      ),
      LeagueMember(
        userId: 'bob',
        role: LeagueRole.viewer,
        fullName: 'Bogusław Przybylski-Dąbrowski',
      ),
    ],
  },
);

Future<MembersController> _pump(
  WidgetTester tester, {
  required LeagueRole role,
  FakeLeagueMemberService? service,
  Locale locale = const Locale('en'),
}) async {
  final deps = service ?? _service();
  final members = MembersController(deps, _league, callerRole: role)..load();
  await pumpApp(
    tester,
    Scaffold(
      body: MembersTab(controller: members, rules: _rules),
    ),
    locale: locale,
    deps: fakeDependencies(
      preferences: FakePreferencesService(),
      flags: const FeatureFlags.allOn(),
      buildInfo: const BuildInfo(version: 'v0.1.2', envName: 'local'),
      leagueMembers: deps,
    ),
  );
  await tester.pump();
  return members;
}

void main() {
  setUpAll(loadBundledRoboto);

  testWidgets(
    'a non-manager with loaded rows: the first row starts AppSpacing.md below the tab top',
    (tester) async {
      // Admins see the list and no action row: no spacer may sit above the first row.
      await _pump(tester, role: LeagueRole.admin);

      expect(
        tester
                .getTopLeft(
                  find
                      .descendant(
                        of: find.byType(SliverList),
                        matching: find.byType(Padding),
                      )
                      .first,
                )
                .dy -
            tester.getTopLeft(find.byType(MembersTab)).dy,
        AppSpacing.md,
      );
    },
  );

  testWidgets(
    'an owner with loaded rows: the action row starts AppSpacing.md below the tab top',
    (tester) async {
      await _pump(tester, role: LeagueRole.owner);

      expect(
        tester
                .getTopLeft(
                  find.widgetWithText(
                    FilledButton,
                    lookupAppLocalizations(const Locale('en')).membersAdd,
                  ),
                )
                .dy -
            tester.getTopLeft(find.byType(MembersTab)).dy,
        AppSpacing.md,
      );
    },
  );

  testWidgets(
    'a non-manager with a refresh error: the error text starts AppSpacing.md below the tab top',
    (tester) async {
      // Admins see the list but no action row; a failed reload after a change shows the error.
      final service = _service(withEmails: false);
      final members = MembersController(
        service,
        _league,
        callerRole: LeagueRole.admin,
      );
      await members.load();
      service.listError = const Unknown('reload');
      await members.remove('ann');
      await pumpApp(
        tester,
        Scaffold(
          body: MembersTab(controller: members, rules: _rules),
        ),
        deps: fakeDependencies(
          preferences: FakePreferencesService(),
          flags: const FeatureFlags.allOn(),
          buildInfo: const BuildInfo(version: 'v0.1.2', envName: 'local'),
          leagueMembers: service,
        ),
      );
      await tester.pump();

      final errorColor = Theme.of(tester.element(find.byType(MembersTab)))
          .colorScheme
          .error;
      final errorText = find.byWidgetPredicate(
        (w) => w is Text && w.style?.color == errorColor,
      );
      expect(errorText, findsOneWidget);
      expect(
        tester.getTopLeft(errorText).dy -
            tester.getTopLeft(find.byType(MembersTab)).dy,
        AppSpacing.md,
      );
    },
  );

  final l10n = lookupAppLocalizations(const Locale('en'));

  testWidgets(
    'owner sees the add button, the e-mail and the row menus, not on the owner row',
    (tester) async {
      await _pump(tester, role: LeagueRole.owner);
      expect(find.text(l10n.membersAdd), findsOneWidget);
      expect(find.text('owner@example.com'), findsOneWidget);
      expect(find.text('Olga Owner'), findsOneWidget);
      // Two non-owner rows have a menu; the owner row has none.
      expect(
        find.byWidgetPredicate((w) => w is PopupMenuButton),
        findsNWidgets(2),
      );
    },
  );

  testWidgets('admin sees the list without e-mails and without controls', (
    tester,
  ) async {
    await _pump(
      tester,
      role: LeagueRole.admin,
      service: _service(withEmails: false),
    );
    expect(find.text(l10n.membersAdd), findsNothing);
    expect(find.text('owner@example.com'), findsNothing);
    expect(find.text('Ann'), findsOneWidget);
    expect(find.byWidgetPredicate((w) => w is PopupMenuButton), findsNothing);
  });

  testWidgets('a row without a name shows the neutral label', (tester) async {
    await _pump(tester, role: LeagueRole.owner);
    // The admin row (bob) has no profile name.
    expect(find.text(l10n.membersUnnamed), findsOneWidget);
  });

  testWidgets('row labels and the menu tooltip are exposed to semantics', (
    tester,
  ) async {
    final handle = tester.ensureSemantics();
    await _pump(tester, role: LeagueRole.owner);

    expect(
      find.bySemanticsLabel('Olga Owner, ${l10n.roleOwner}'),
      findsOneWidget,
    );
    expect(find.bySemanticsLabel('Ann, ${l10n.roleViewer}'), findsOneWidget);
    expect(
      find.bySemanticsLabel('${l10n.membersUnnamed}, ${l10n.roleAdmin}'),
      findsOneWidget,
    );
    expect(find.byTooltip(l10n.membersRowActions), findsNWidgets(2));
    handle.dispose();
  });

  // The Members tab at the worst case of the spec: 320 dp, text scale 2, both locales, both themes.
  for (final locale in const [Locale('en'), Locale('pl')]) {
    final l = lookupAppLocalizations(locale);
    for (final brightness in Brightness.values) {
      testWidgets(
        '${locale.languageCode} ${brightness.name}: long names lay out at 320 dp, text scale 2',
        (tester) async {
          tester.view.physicalSize = const Size(320, 640);
          tester.view.devicePixelRatio = 1;
          tester.platformDispatcher.textScaleFactorTestValue = 2;
          tester.platformDispatcher.platformBrightnessTestValue = brightness;
          addTearDown(tester.view.reset);
          addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
          addTearDown(
            tester.platformDispatcher.clearPlatformBrightnessTestValue,
          );
          final handle = tester.ensureSemantics();

          await _pump(
            tester,
            role: LeagueRole.owner,
            service: _longService(),
            locale: locale,
          );
          await tester.pumpAndSettle();

          expect(tester.takeException(), isNull);
          expect(find.text(l.membersAdd), findsOneWidget);
          expect(find.byTooltip(l.membersRowActions), findsNWidgets(2));
          await expectLater(tester, meetsGuideline(androidTapTargetGuideline));
          await expectLater(tester, meetsGuideline(labeledTapTargetGuideline));
          handle.dispose();
        },
      );
    }
  }
}
