import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:game_grid/components/error_view.dart';
import 'package:game_grid/components/loading_view.dart';
import 'package:game_grid/components/team_avatar.dart';
import 'package:game_grid/controllers/schedule_controller.dart';
import 'package:game_grid/controllers/teams_controller.dart';
import 'package:game_grid/domain/app_error.dart';
import 'package:game_grid/domain/feature_flags.dart';
import 'package:game_grid/domain/league_rules.dart';
import 'package:game_grid/design/tokens.dart';
import 'package:game_grid/domain/result.dart';
import 'package:game_grid/models/league.dart';
import 'package:game_grid/l10n/generated/app_localizations.dart';
import 'package:game_grid/models/team.dart';
import 'package:game_grid/pages/league/team_card.dart';
import 'package:game_grid/pages/league/teams_tab.dart';

import '../../fakes/fake_schedule_service.dart';
import '../../fakes/fake_team_service.dart';
import '../../helpers/bundled_fonts.dart';
import '../../helpers/pump_app.dart';
import '../../helpers/test_dependencies.dart';

const _lifecycleOn = FeatureFlags.allOn();
const _lifecycleOff = FeatureFlags(
  registerAccount: true,
  deleteLeague: true,
  lifecycle: false,
  detailPages: true,
);

League _league({LeagueStatus status = LeagueStatus.planned}) {
  final created = DateTime.utc(2026, 1, 1, 12);
  return League(
    id: 'l1',
    userId: 'user-1',
    name: 'Summer Cup',
    seasonName: 'Season 2027',
    status: status,
    startDate: DateTime.utc(2027, 3, 1, 12),
    isPublic: false,
    createdAt: created,
    updatedAt: created,
    version: 1,
  );
}

Team _team(String id, String name, {String? logo}) =>
    Team(id: id, leagueId: 'l1', name: name, logoUrl: logo);

/// Builds the controller on [fake] and loads it (the page does this in its State).
Future<TeamsController> _loaded(FakeTeamService fake) async {
  final controller = TeamsController(fake, 'l1');
  await controller.load();
  return controller;
}

/// Lets the add succeed, then makes the reload fail.
class _ListFailsAfterAdd extends FakeTeamService {
  _ListFailsAfterAdd({super.teams});

  @override
  Future<Result<Team>> add(
    String leagueId, {
    required String name,
    String? logoUrl,
  }) async {
    final result = await super.add(leagueId, name: name, logoUrl: logoUrl);
    listError = const Network();
    return result;
  }
}

class _Actions {
  int adds = 0;
  final List<String> edited = [];
  final List<String> deleted = [];
}

Future<void> _pump(
  WidgetTester tester, {
  required TeamsController controller,
  required League league,
  FeatureFlags flags = _lifecycleOn,
  _Actions? actions,
  Locale locale = const Locale('en'),
  bool settle = true,
}) async {
  final log = actions ?? _Actions();
  await pumpApp(
    tester,
    Scaffold(
      body: TeamsTab(
        controller: controller,
        league: league,
        rules: LeagueRules(flags),
        schedule: ScheduleController(FakeScheduleService()),
        onScheduleCreated: () {},
        onAdd: () => log.adds++,
        onEdit: (t) => log.edited.add(t.name),
        onDelete: (t) => log.deleted.add(t.name),
      ),
    ),
    deps: testAppDependencies(),
    locale: locale,
  );
  if (settle) {
    await tester.pumpAndSettle();
  } else {
    await tester.pump();
  }
}

/// The button with [label] (FilledButton for Add, TextButton for Edit and Delete).
Finder _button(String label) =>
    find.widgetWithText(label == 'Add team' ? FilledButton : TextButton, label);

bool _enabled(WidgetTester tester, String label) {
  final button = tester.widget<ButtonStyleButton>(
    find.ancestor(
      of: find.text(label),
      matching: find.byWidgetPredicate((w) => w is ButtonStyleButton),
    ),
  );
  return button.onPressed != null;
}

void main() {
  setUpAll(loadBundledRoboto);

  group('states', () {
    testWidgets('before the first load shows the loading view', (tester) async {
      final controller = TeamsController(FakeTeamService(), 'l1');
      addTearDown(controller.dispose);
      await _pump(
        tester,
        controller: controller,
        league: _league(),
        settle: false,
      );
      expect(find.byType(LoadingView), findsOneWidget);
    });

    testWidgets('error shows the error view and Retry loads the teams', (
      tester,
    ) async {
      final fake = FakeTeamService(teams: [_team('t1', 'Bears')])
        ..listError = const Network();
      final controller = await _loaded(fake);
      addTearDown(controller.dispose);
      await _pump(tester, controller: controller, league: _league());

      expect(find.byType(ErrorView), findsOneWidget);
      expect(find.text('Bears'), findsNothing);

      fake.listError = null;
      await tester.tap(find.text('Retry'));
      await tester.pumpAndSettle();

      expect(find.byType(ErrorView), findsNothing);
      expect(find.text('Bears'), findsOneWidget);
    });

    testWidgets(
      'with teams loaded the Add team button still starts AppSpacing.md below the tab top',
      (tester) async {
        final controller = TeamsController(
          FakeTeamService(
            teams: [Team(id: 't-1', leagueId: 'l1', name: 'Bears')],
          ),
          'l1',
        );
        addTearDown(controller.dispose);
        await controller.load();
        await _pump(
          tester,
          controller: controller,
          league: _league(),
          settle: false,
        );
        await tester.pump();

        final l10n = lookupAppLocalizations(const Locale('en'));
        expect(find.text('Bears'), findsOneWidget);
        expect(
          tester
                  .getTopLeft(find.widgetWithText(FilledButton, l10n.teamsAdd))
                  .dy -
              tester.getTopLeft(find.byType(TeamsTab)).dy,
          AppSpacing.md,
        );
      },
    );

    testWidgets('the Add team button starts AppSpacing.md below the tab top', (
      tester,
    ) async {
      final controller = TeamsController(FakeTeamService(), 'l1');
      addTearDown(controller.dispose);
      await _pump(
        tester,
        controller: controller,
        league: _league(),
        settle: false,
      );
      await tester.pump();

      final l10n = lookupAppLocalizations(const Locale('en'));
      expect(
        tester.getTopLeft(find.widgetWithText(FilledButton, l10n.teamsAdd)).dy -
            tester.getTopLeft(find.byType(TeamsTab)).dy,
        AppSpacing.md,
      );
    });

    testWidgets('empty state shows the text and the Add button', (
      tester,
    ) async {
      final controller = await _loaded(FakeTeamService());
      addTearDown(controller.dispose);
      await _pump(tester, controller: controller, league: _league());

      expect(
        find.text('No teams. Add the first team to start.'),
        findsOneWidget,
      );
      expect(_button('Add team'), findsOneWidget);
      expect(find.byType(TeamCard), findsNothing);
    });
  });

  group('cards', () {
    testWidgets('one card per team ordered by name, with avatar and name', (
      tester,
    ) async {
      final controller = await _loaded(
        FakeTeamService(
          teams: [
            _team('t2', 'Zebras'),
            _team('t1', 'Antelopes', logo: 'https://example.com/a.png'),
          ],
        ),
      );
      addTearDown(controller.dispose);
      await _pump(tester, controller: controller, league: _league());

      final cards = find.byType(TeamCard);
      expect(cards, findsNWidgets(2));
      expect(
        find.descendant(of: cards.at(0), matching: find.text('Antelopes')),
        findsOneWidget,
      );
      expect(
        find.descendant(of: cards.at(1), matching: find.text('Zebras')),
        findsOneWidget,
      );
      expect(find.byType(TeamAvatar), findsNWidgets(2));
    });
  });

  testWidgets(
    'failed refresh after a mutation keeps the cards and shows the notice',
    (tester) async {
      final fake = _ListFailsAfterAdd(teams: [_team('t1', 'Bears')]);
      final controller = await _loaded(fake);
      addTearDown(controller.dispose);
      await controller.add('Lions', null);
      await _pump(tester, controller: controller, league: _league());

      expect(find.byType(ErrorView), findsNothing);
      expect(find.byType(TeamCard), findsOneWidget);
      expect(
        find.text('Connection error. Check your internet connection.'),
        findsOneWidget,
      );
    },
  );

  group('editable and frozen', () {
    testWidgets(
      'planned league: Add, Edit and Delete are enabled and call back',
      (tester) async {
        final controller = await _loaded(
          FakeTeamService(teams: [_team('t1', 'Bears')]),
        );
        addTearDown(controller.dispose);
        final actions = _Actions();
        await _pump(
          tester,
          controller: controller,
          league: _league(),
          actions: actions,
        );

        expect(_enabled(tester, 'Add team'), isTrue);
        expect(_enabled(tester, 'Edit'), isTrue);
        expect(_enabled(tester, 'Delete'), isTrue);

        await tester.tap(_button('Add team'));
        await tester.tap(_button('Edit'));
        await tester.tap(_button('Delete'));
        await tester.pump();

        expect(actions.adds, 1);
        expect(actions.edited, ['Bears']);
        expect(actions.deleted, ['Bears']);
      },
    );

    testWidgets(
      'started league with lifecycle on: buttons disabled, tooltip on long press',
      (tester) async {
        final controller = await _loaded(
          FakeTeamService(teams: [_team('t1', 'Bears')]),
        );
        addTearDown(controller.dispose);
        final actions = _Actions();
        await _pump(
          tester,
          controller: controller,
          league: _league(status: LeagueStatus.started),
          actions: actions,
        );

        expect(_enabled(tester, 'Add team'), isFalse);
        expect(_enabled(tester, 'Edit'), isFalse);
        expect(_enabled(tester, 'Delete'), isFalse);
        expect(
          find.byTooltip('Teams are frozen. League has started.'),
          findsNWidgets(4),
        );

        await tester.tap(_button('Edit'));
        await tester.pump();
        expect(actions.edited, isEmpty);

        // The reason is visible on the tab; the long press adds the tooltip with the same text.
        expect(
          find.text('Teams are frozen. League has started.'),
          findsOneWidget,
        );
        await tester.longPress(_button('Delete'));
        await tester.pump(const Duration(milliseconds: 600));
        expect(
          find.text('Teams are frozen. League has started.'),
          findsNWidgets(2),
        );
        await tester.pumpAndSettle();
      },
    );

    testWidgets('finished league with lifecycle off: still editable', (
      tester,
    ) async {
      final controller = await _loaded(FakeTeamService());
      addTearDown(controller.dispose);
      await _pump(
        tester,
        controller: controller,
        league: _league(status: LeagueStatus.finished),
        flags: _lifecycleOff,
      );

      expect(_enabled(tester, 'Add team'), isTrue);
      expect(
        find.byTooltip('Teams are frozen. League has started.'),
        findsNothing,
      );
    });
  });

  testWidgets('320 dp, Polish, long names: no overflow', (tester) async {
    tester.view.physicalSize = const Size(320, 640);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    const long =
        'Klub Sportowy Akademia Siatkówki Wielkopolska Juniorzy Starsi Drużyna Numer Jeden';
    final controller = await _loaded(
      FakeTeamService(
        teams: [
          _team('t1', long),
          _team('t2', 'Krótka'),
          _team('t3', 'Wiewiórki Ślązaczki Łódzkie Źródła'),
        ],
      ),
    );
    addTearDown(controller.dispose);
    await _pump(
      tester,
      controller: controller,
      league: _league(status: LeagueStatus.started),
      locale: const Locale('pl'),
    );

    expect(tester.takeException(), isNull);
    expect(find.text('Dodaj drużynę'), findsOneWidget);
    expect(find.text('Edytuj'), findsWidgets);
    expect(find.text('Usuń'), findsWidgets);
  });
}
