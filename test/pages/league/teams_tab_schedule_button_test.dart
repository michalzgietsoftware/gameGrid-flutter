import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:game_grid/controllers/schedule_controller.dart';
import 'package:game_grid/controllers/teams_controller.dart';
import 'package:game_grid/design/app_theme.dart';
import 'package:game_grid/domain/app_error.dart';
import 'package:game_grid/domain/feature_flags.dart';
import 'package:game_grid/domain/league_rules.dart';
import 'package:game_grid/models/league.dart';
import 'package:game_grid/models/team.dart';
import 'package:game_grid/pages/league/schedule_generate_section.dart';
import 'package:game_grid/pages/league/schedule_options_dialog.dart';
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

const _frozenText = 'Teams are frozen. League has started.';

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

List<Team> _teams(int count) => [
  for (var i = 1; i <= count; i++)
    Team(id: 't$i', leagueId: 'l1', name: 'Team $i'),
];

/// What the page would do after a success: counts the tab switch and league reload.
class _Host {
  _Host(this.schedule, this.teams);

  final ScheduleController schedule;
  final TeamsController teams;
  int created = 0;
}

/// Mounts the Teams tab alone (the page is not needed for these states).
Future<_Host> _pump(
  WidgetTester tester, {
  int teamCount = 4,
  LeagueStatus status = LeagueStatus.planned,
  FeatureFlags flags = _lifecycleOn,
  FakeScheduleService? service,
  Locale locale = const Locale('en'),
  bool readinessNoticeShown = false,
}) async {
  final fakeTeams = FakeTeamService(teams: _teams(teamCount));
  final teams = TeamsController(fakeTeams, 'l1');
  await teams.load();
  addTearDown(teams.dispose);
  final schedule = ScheduleController(
    service ?? FakeScheduleService()
      ..matchesCreated = 12,
  );
  addTearDown(schedule.dispose);
  final host = _Host(schedule, teams);
  await pumpApp(
    tester,
    Scaffold(
      body: TeamsTab(
        controller: teams,
        league: _league(status: status),
        rules: LeagueRules(flags),
        schedule: schedule,
        onScheduleCreated: () => host.created++,
        onAdd: () {},
        onEdit: (_) {},
        onDelete: (_) {},
        readinessNoticeShown: readinessNoticeShown,
      ),
    ),
    deps: testAppDependencies(),
    locale: locale,
  );
  await tester.pumpAndSettle();
  return host;
}

Finder _generate(String label) => find.widgetWithText(OutlinedButton, label);

/// The Generate button of the options dialog (the Teams tab button sits behind it).
Finder _dialogGenerate() => find.descendant(
  of: find.byType(ScheduleOptionsDialog),
  matching: find.widgetWithText(FilledButton, 'Generate schedule'),
);

/// Presses the Teams tab button, then the dialog's Generate button. No settle after the second
/// tap, so a test can observe the in-flight state.
Future<void> _confirmSchedule(WidgetTester tester) async {
  await tester.tap(_generate('Generate schedule'));
  await tester.pumpAndSettle();
  await tester.tap(_dialogGenerate());
  await tester.pump();
}

bool _enabled(WidgetTester tester, Finder button) =>
    tester.widget<ButtonStyleButton>(button).onPressed != null;

void main() {
  setUpAll(loadBundledRoboto);

  group('enabled by team count', () {
    testWidgets('0 teams: disabled, box with 0/4 and the same tooltip', (
      tester,
    ) async {
      await _pump(tester, teamCount: 0);

      expect(_enabled(tester, _generate('Generate schedule')), isFalse);
      expect(
        find.text('At least 4 teams are required (currently: 0/4 teams).'),
        findsOneWidget,
      );
      expect(
        find.byTooltip('At least 4 teams are required (currently: 0/4 teams).'),
        findsOneWidget,
      );
    });

    testWidgets('3 teams: disabled with the box showing 3/4', (tester) async {
      await _pump(tester, teamCount: 3);

      expect(_enabled(tester, _generate('Generate schedule')), isFalse);
      expect(
        find.text('At least 4 teams are required (currently: 3/4 teams).'),
        findsOneWidget,
      );
    });

    testWidgets('4 teams: enabled and no box', (tester) async {
      await _pump(tester, teamCount: 4);

      expect(_enabled(tester, _generate('Generate schedule')), isTrue);
      expect(find.textContaining('At least 4 teams'), findsNothing);
      expect(find.byTooltip('At least 4 teams are required'), findsNothing);
    });

    testWidgets(
      'the header readiness notice replaces the min-teams box (S166)',
      (tester) async {
        await _pump(tester, teamCount: 1, readinessNoticeShown: true);

        expect(find.textContaining('At least 4 teams'), findsNothing);
        // The disabled button still says why, as a tooltip.
        expect(_enabled(tester, _generate('Generate schedule')), isFalse);
        expect(
          find.byTooltip(
            'At least 4 teams are required (currently: 1/4 teams).',
          ),
          findsOneWidget,
        );
      },
    );

    testWidgets(
      'Generate schedule is an outlined button, Add team stays filled',
      (tester) async {
        await _pump(tester, teamCount: 4);

        expect(
          find.widgetWithText(OutlinedButton, 'Generate schedule'),
          findsOneWidget,
        );
        expect(
          find.widgetWithText(FilledButton, 'Generate schedule'),
          findsNothing,
        );
        expect(find.widgetWithText(FilledButton, 'Add team'), findsOneWidget);
      },
    );

    testWidgets('Add team and Generate schedule share one row', (tester) async {
      await _pump(tester, teamCount: 4);

      final add = tester.getRect(find.widgetWithText(FilledButton, 'Add team'));
      final generate = tester.getRect(_generate('Generate schedule'));
      expect((add.center.dy - generate.center.dy).abs(), lessThan(8));
      expect(add.right, lessThan(generate.left));
    });

    testWidgets('the info button is next to the generate button', (
      tester,
    ) async {
      await _pump(tester, teamCount: 4);

      expect(find.byType(ScheduleGenerateSection), findsOneWidget);
      expect(find.byTooltip('Circle method'), findsOneWidget);
    });
  });

  group('league state', () {
    testWidgets(
      'started league with lifecycle on: disabled, reason as tooltip',
      (tester) async {
        await _pump(tester, status: LeagueStatus.started);

        expect(_enabled(tester, _generate('Generate schedule')), isFalse);
        final tooltip = tester.widget<Tooltip>(
          find
              .ancestor(
                of: _generate('Generate schedule'),
                matching: find.byType(Tooltip),
              )
              .first,
        );
        expect(tooltip.message, _frozenText);
        expect(find.textContaining('At least 4 teams'), findsNothing);
      },
    );

    testWidgets('started league with lifecycle off: enabled (parity)', (
      tester,
    ) async {
      await _pump(tester, status: LeagueStatus.started, flags: _lifecycleOff);

      expect(_enabled(tester, _generate('Generate schedule')), isTrue);
      expect(find.byTooltip(_frozenText), findsNothing);
    });

    testWidgets('finished league with 4 teams stays disabled', (tester) async {
      await _pump(tester, status: LeagueStatus.finished);

      expect(_enabled(tester, _generate('Generate schedule')), isFalse);
    });
  });

  group('busy', () {
    testWidgets('while generating the label changes and the button is off', (
      tester,
    ) async {
      final gate = Completer<void>();
      final service = FakeScheduleService()..gate = gate;
      final host = await _pump(tester, service: service);

      await _confirmSchedule(tester);

      expect(find.text('Generating...'), findsNWidgets(2));
      for (final button in tester.widgetList<ButtonStyleButton>(
        find.widgetWithText(ButtonStyleButton, 'Generating...'),
      )) {
        expect(button.onPressed, isNull);
      }
      expect(host.created, 0);

      gate.complete();
      await tester.pumpAndSettle();

      expect(_generate('Generate schedule'), findsOneWidget);
      expect(_enabled(tester, _generate('Generate schedule')), isTrue);
      expect(host.created, 1);
      expect(service.recorder.countOf('generate'), 1);
    });
  });

  group('success', () {
    testWidgets(
      'snackbar, green inline message for 5 s, then it disappears; callback once',
      (tester) async {
        final host = await _pump(tester);

        await _confirmSchedule(tester);

        expect(find.text('Schedule generated! (12 matches)'), findsWidgets);
        final inline = find.byKey(scheduleSuccessKey);
        expect(inline, findsOneWidget);
        expect(
          find.descendant(
            of: inline,
            matching: find.text('Schedule generated! (12 matches)'),
          ),
          findsOneWidget,
        );
        expect(host.created, 1);

        await tester.pump(const Duration(milliseconds: 4900));
        expect(inline, findsOneWidget);

        await tester.pump(const Duration(milliseconds: 200));
        expect(inline, findsNothing);
      },
    );

    testWidgets('the inline timer is cancelled when the tab is disposed', (
      tester,
    ) async {
      await _pump(tester);
      await _confirmSchedule(tester);

      // Disposing the tab with the message on screen must not leave a pending timer.
      await tester.pumpWidget(const SizedBox());
      await tester.pump(const Duration(seconds: 6));
      expect(tester.takeException(), isNull);
    });
  });

  group('failure', () {
    testWidgets(
      'dialog stays open with the mapped red text; no snackbar, no callback',
      (tester) async {
        final service = FakeScheduleService()
          ..error = const Conflict(ConflictKind.scheduleAlreadyStarted);
        final host = await _pump(tester, service: service);

        await _confirmSchedule(tester);
        await tester.pumpAndSettle();

        const text = 'Cannot regenerate schedule: league has finished matches.';
        expect(find.byType(ScheduleOptionsDialog), findsOneWidget);
        expect(find.text(text), findsOneWidget);
        final color = tester.widget<Text>(find.text(text)).style?.color;
        expect(color, AppTheme.light().colorScheme.error);
        expect(find.byKey(scheduleSuccessKey), findsNothing);
        expect(find.byType(SnackBar), findsNothing);
        expect(host.created, 0);
        expect(
          tester.widget<FilledButton>(_dialogGenerate()).onPressed,
          isNotNull,
        );
      },
    );
  });

  group('layout', () {
    for (final locale in const [Locale('en'), Locale('pl')]) {
      testWidgets('320 dp ${locale.languageCode}: no overflow with the box', (
        tester,
      ) async {
        tester.view.physicalSize = const Size(320, 640);
        tester.view.devicePixelRatio = 1;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);

        await _pump(tester, teamCount: 3, locale: locale);
        expect(tester.takeException(), isNull);

        await _pump(tester, status: LeagueStatus.started, locale: locale);
        expect(tester.takeException(), isNull);
      });
    }
  });
}
