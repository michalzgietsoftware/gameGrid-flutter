import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:game_grid/controllers/schedule_controller.dart';
import 'package:game_grid/controllers/schedule_options_controller.dart';
import 'package:game_grid/design/app_theme.dart';
import 'package:game_grid/domain/app_error.dart';
import 'package:game_grid/domain/result.dart';
import 'package:game_grid/l10n/generated/app_localizations.dart';
import 'package:game_grid/pages/league/schedule_options_dialog.dart';

import '../../fakes/fake_schedule_service.dart';
import '../../helpers/bundled_fonts.dart';

/// Clock of the tests: Tuesday 2026-12-08. The first Saturday is 2026-12-12.
final DateTime _today = DateTime(2026, 12, 8, 9);

/// The result the host page received from the dialog (null until it closes).
class _Host {
  bool closed = false;
  Result<int>? result;
}

/// Mounts a page with a button that opens [ScheduleOptionsDialog] for [controller].
/// [textScale] is applied above the Navigator, so the dialog route gets it too.
Future<_Host> _pump(
  WidgetTester tester, {
  required ScheduleController schedule,
  required ScheduleOptionsController controller,
  Locale locale = const Locale('en'),
  double textScale = 1,
}) async {
  final host = _Host();
  await tester.pumpWidget(
    MaterialApp(
      theme: AppTheme.light(),
      darkTheme: AppTheme.dark(),
      locale: locale,
      localizationsDelegates: const [
        AppLocalizations.delegate,
        GlobalMaterialLocalizations.delegate,
        GlobalWidgetsLocalizations.delegate,
        GlobalCupertinoLocalizations.delegate,
      ],
      supportedLocales: AppLocalizations.supportedLocales,
      builder: (context, child) => MediaQuery(
        data: MediaQuery.of(context)
            .copyWith(textScaler: TextScaler.linear(textScale)),
        child: child!,
      ),
      home: Scaffold(
        body: Builder(
          builder: (context) => Center(
            child: FilledButton(
              onPressed: () async {
                host.result = await showDialog<Result<int>>(
                  context: context,
                  builder: (_) => ScheduleOptionsDialog(
                    controller: controller,
                    schedule: schedule,
                    leagueId: 'l1',
                  ),
                );
                host.closed = true;
              },
              child: const Text('open'),
            ),
          ),
        ),
      ),
    ),
  );
  await tester.tap(find.text('open'));
  await tester.pumpAndSettle();
  return host;
}

ScheduleOptionsController _controller({int teamCount = 4}) =>
    ScheduleOptionsController(
      now: () => _today,
      leagueStartDay: null,
      teamCount: teamCount,
    );

Finder _generateButton() =>
    find.widgetWithText(FilledButton, 'Generate schedule');

bool _generateEnabled(WidgetTester tester) =>
    tester.widget<FilledButton>(_generateButton()).onPressed != null;

Finder _preview() => find.textContaining(' matches on ');

void main() {
  setUpAll(loadBundledRoboto);

  testWidgets('renders the labels in English and Polish', (tester) async {
    await _pump(
      tester,
      schedule: ScheduleController(FakeScheduleService()),
      controller: _controller(),
    );

    expect(find.text('Schedule options'), findsOneWidget);
    expect(find.text('Start date'), findsOneWidget);
    expect(find.text('No end date (open)'), findsOneWidget);
    expect(find.text('Playing days'), findsOneWidget);
    expect(find.text('First match time'), findsOneWidget);
    expect(find.text('Minutes between matches'), findsOneWidget);
    expect(find.byType(FilterChip), findsNWidgets(7));
    expect(find.text('Generate schedule'), findsOneWidget);
    expect(find.text('Cancel'), findsOneWidget);

    await tester.pumpWidget(const SizedBox());
    await _pump(
      tester,
      schedule: ScheduleController(FakeScheduleService()),
      controller: _controller(),
      locale: const Locale('pl'),
    );

    expect(find.text('Opcje terminarza'), findsOneWidget);
    expect(find.text('Data początku'), findsOneWidget);
    expect(find.text('Dni gry'), findsOneWidget);
    expect(find.text('Godzina pierwszego meczu'), findsOneWidget);
    expect(find.text('Minut między meczami'), findsOneWidget);
    expect(find.byType(FilterChip), findsNWidgets(7));
    expect(find.text('Anuluj'), findsOneWidget);
    expect(find.text('Generuj terminarz'), findsOneWidget);
  });

  testWidgets('no overflow at 320 dp with text scale 2.0 (EN and PL)', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(320, 640);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    for (final locale in const [Locale('en'), Locale('pl')]) {
      final controller = _controller(teamCount: 30)
        ..setStartDay(DateTime(2027, 1, 2))
        ..setEndDay(DateTime(2027, 6, 30));
      await _pump(
        tester,
        schedule: ScheduleController(FakeScheduleService()),
        controller: controller,
        locale: locale,
        textScale: 2,
      );
      expect(tester.takeException(), isNull, reason: locale.languageCode);
      // The actions are hit-testable, inside the 320 dp view, and not inside the scroll view.
      final generate = find
          .descendant(
            of: find.byType(ScheduleOptionsDialog),
            matching: find.byType(FilledButton),
          )
          .hitTestable();
      final cancel = find
          .descendant(
            of: find.byType(ScheduleOptionsDialog),
            matching: find.byType(TextButton),
          )
          .hitTestable();
      expect(generate, findsOneWidget);
      expect(cancel, findsOneWidget);
      final view = Offset.zero & const Size(320, 640);
      for (final action in [generate, cancel]) {
        final rect = tester.getRect(action);
        expect(view.contains(rect.topLeft), isTrue, reason: '$rect');
        expect(view.contains(rect.bottomRight), isTrue, reason: '$rect');
        expect(
          find.ancestor(
            of: action,
            matching: find.byType(SingleChildScrollView),
          ),
          findsNothing,
        );
      }
      await tester.pumpWidget(const SizedBox());
    }
  });

  testWidgets(
    'each weekday chip has a short label and the full name as tooltip',
    (tester) async {
      await _pump(
        tester,
        schedule: ScheduleController(FakeScheduleService()),
        controller: _controller(),
      );

      const short = ['Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat', 'Sun'];
      const full = [
        'Monday',
        'Tuesday',
        'Wednesday',
        'Thursday',
        'Friday',
        'Saturday',
        'Sunday',
      ];
      for (var i = 0; i < 7; i++) {
        expect(find.widgetWithText(FilterChip, short[i]), findsOneWidget);
        expect(find.byTooltip(full[i]), findsOneWidget);
      }
      final saturday = tester.widget<FilterChip>(
        find.widgetWithText(FilterChip, 'Sat'),
      );
      expect(saturday.selected, isTrue);
    },
  );

  testWidgets('the last selected weekday chip cannot be deselected', (
    tester,
  ) async {
    final controller = _controller();
    await _pump(
      tester,
      schedule: ScheduleController(FakeScheduleService()),
      controller: controller,
    );

    await tester.tap(find.widgetWithText(FilterChip, 'Sat'));
    await tester.pumpAndSettle();
    expect(controller.options.weekdays, {DateTime.saturday});
    expect(
      tester
          .widget<FilterChip>(find.widgetWithText(FilterChip, 'Sat'))
          .selected,
      isTrue,
    );

    await tester.tap(find.widgetWithText(FilterChip, 'Mon'));
    await tester.pumpAndSettle();
    expect(controller.options.weekdays, {DateTime.monday, DateTime.saturday});
  });

  testWidgets('slot dropdown offers 60, 75, 90, 120 with 90 selected', (
    tester,
  ) async {
    await _pump(
      tester,
      schedule: ScheduleController(FakeScheduleService()),
      controller: _controller(),
    );

    expect(find.text('90 min'), findsOneWidget);
    await tester.tap(find.byType(DropdownButtonFormField<int>));
    await tester.pumpAndSettle();
    for (final label in ['60 min', '75 min', '90 min', '120 min']) {
      expect(find.text(label), findsWidgets);
    }
  });

  testWidgets('preview updates when the slot changes', (tester) async {
    // 6 matches on Saturday and Sunday 2026-12-12..13: the slot changes how the day is filled.
    final controller = _controller(teamCount: 3)
      ..setWeekday(DateTime.sunday, selected: true)
      ..setStartDay(DateTime(2026, 12, 12))
      ..setEndDay(DateTime(2026, 12, 13));
    await _pump(
      tester,
      schedule: ScheduleController(FakeScheduleService()),
      controller: controller,
    );

    expect(_preview(), findsOneWidget);
    final before = tester.widget<Text>(_preview()).data;

    await tester.tap(find.byType(DropdownButtonFormField<int>));
    await tester.pumpAndSettle();
    await tester.tap(find.text('120 min').last);
    await tester.pumpAndSettle();

    expect(controller.options.slotMinutes, 120);
    expect(tester.widget<Text>(_preview()).data, isNot(before));
    expect(_preview(), findsOneWidget);
  });

  testWidgets('Polish tooManyMatches uses the plural of the capacity per day', (
    tester,
  ) async {
    // 870 matches in a half-year Saturday-Sunday window: capacity 3, 4 and 6 matches per day.
    for (final (slot, phrase) in const [
      (120, 'najwyżej 3 mecze'),
      (90, 'najwyżej 4 mecze'),
      (60, 'najwyżej 6 meczów'),
    ]) {
      final controller = _controller(teamCount: 30)
        ..setWeekday(DateTime.sunday, selected: true)
        ..setSlotMinutes(slot)
        ..setStartDay(DateTime(2027, 1, 2))
        ..setEndDay(DateTime(2027, 6, 30));
      await _pump(
        tester,
        schedule: ScheduleController(FakeScheduleService()),
        controller: controller,
        locale: const Locale('pl'),
      );
      expect(find.textContaining(phrase), findsOneWidget, reason: '$slot');
      await tester.pumpWidget(const SizedBox());
    }
  });

  testWidgets('shows the tooManyMatches numbers and disables Generate', (
    tester,
  ) async {
    // 30 teams: 870 matches; Saturdays of a half-year window at 90 minutes.
    final controller = _controller(teamCount: 30)
      ..setWeekday(DateTime.sunday, selected: true)
      ..setStartDay(DateTime(2027, 1, 2))
      ..setEndDay(DateTime(2027, 6, 30));
    await _pump(
      tester,
      schedule: ScheduleController(FakeScheduleService()),
      controller: controller,
    );

    expect(
      find.text(
        'Not enough room: up to 4 matches fit per day, but 17 are needed. '
        'At least 218 playing days are needed; this window has 52.',
      ),
      findsOneWidget,
    );
    expect(_preview(), findsNothing);
    expect(_generateEnabled(tester), isFalse);
  });

  testWidgets(
    'end before start and start in the past are shown and disable Generate',
    (tester) async {
      final controller = _controller()..setEndDay(DateTime(2026, 11, 1));
      final schedule = ScheduleController(FakeScheduleService());
      await _pump(tester, schedule: schedule, controller: controller);

      expect(
        find.text('The end date is before the start date.'),
        findsOneWidget,
      );
      expect(_generateEnabled(tester), isFalse);

      controller
        ..setEndDay(null)
        ..setStartDay(DateTime(2026, 12, 1));
      await tester.pumpAndSettle();
      expect(
        find.text('The start date cannot be in the past.'),
        findsOneWidget,
      );
      expect(_generateEnabled(tester), isFalse);
    },
  );

  testWidgets('success pops with the result and sends the options', (
    tester,
  ) async {
    final service = FakeScheduleService()..matchesCreated = 12;
    final schedule = ScheduleController(service);
    final host = await _pump(
      tester,
      schedule: schedule,
      controller: _controller(),
    );

    await tester.tap(_generateButton());
    await tester.pumpAndSettle();

    expect(host.closed, isTrue);
    expect(host.result, isA<Ok<int>>());
    expect(host.result?.valueOrNull, 12);
    expect(service.recorder.countOf('generate'), 1);
    expect(service.lastOptions?.slotMinutes, 90);
    expect(service.lastOptions?.weekdays, {DateTime.saturday});
    expect(find.byType(ScheduleOptionsDialog), findsNothing);
  });

  testWidgets('failure keeps the dialog open with the mapped message', (
    tester,
  ) async {
    final service = FakeScheduleService()
      ..error = const Conflict(ConflictKind.scheduleAlreadyStarted);
    final host = await _pump(
      tester,
      schedule: ScheduleController(service),
      controller: _controller(),
    );

    await tester.tap(_generateButton());
    await tester.pumpAndSettle();

    expect(host.closed, isFalse);
    expect(find.byType(ScheduleOptionsDialog), findsOneWidget);
    expect(
      find.text('Cannot regenerate schedule: league has finished matches.'),
      findsOneWidget,
    );
    expect(_generateEnabled(tester), isTrue);
  });

  testWidgets('Cancel closes without any request', (tester) async {
    final service = FakeScheduleService();
    final host = await _pump(
      tester,
      schedule: ScheduleController(service),
      controller: _controller(),
    );

    await tester.tap(find.widgetWithText(TextButton, 'Cancel'));
    await tester.pumpAndSettle();

    expect(host.closed, isTrue);
    expect(host.result, isNull);
    expect(service.recorder.countOf('generate'), 0);
  });

  testWidgets('while generating, Cancel and back are blocked', (tester) async {
    final gate = Completer<void>();
    final service = FakeScheduleService()
      ..matchesCreated = 12
      ..gate = gate;
    final host = await _pump(
      tester,
      schedule: ScheduleController(service),
      controller: _controller(),
    );

    await tester.tap(_generateButton());
    await tester.pump();

    expect(find.text('Generating...'), findsOneWidget);
    expect(
      tester
          .widget<TextButton>(find.widgetWithText(TextButton, 'Cancel'))
          .onPressed,
      isNull,
    );
    final popScope = tester.widget<PopScope>(
      find.descendant(
        of: find.byType(ScheduleOptionsDialog),
        matching: find.byType(PopScope),
      ),
    );
    expect(popScope.canPop, isFalse);

    gate.complete();
    await tester.pumpAndSettle();
    expect(host.closed, isTrue);
  });
}
