import 'package:flutter_test/flutter_test.dart';
import 'package:game_grid/controllers/schedule_options_controller.dart';
import 'package:game_grid/domain/schedule/schedule_window.dart';
import 'package:game_grid/models/schedule_options.dart';

/// Clock fixed at 2026-12-08 15:30 local, so "today" is known.
final DateTime _today = DateTime(2026, 12, 8, 15, 30);

ScheduleOptionsController _controller({
  DateTime? leagueStart,
  int teamCount = 30,
  DateTime? now,
}) => ScheduleOptionsController(
  now: () => now ?? _today,
  leagueStartDay: leagueStart,
  teamCount: teamCount,
);

void main() {
  group('defaults', () {
    test('league start in the future is the start day', () {
      final c = _controller(leagueStart: DateTime(2027, 3, 6, 10));

      expect(c.options.startDay, DateTime(2027, 3, 6));
    });

    test('league start today is the start day', () {
      final c = _controller(leagueStart: DateTime(2026, 12, 8));

      expect(c.options.startDay, DateTime(2026, 12, 8));
    });

    test('league start in the past falls back to today', () {
      final c = _controller(leagueStart: DateTime(2026, 11, 1));

      expect(c.options.startDay, DateTime(2026, 12, 8));
      expect(c.startInPast, isFalse);
    });

    test('no league start is today', () {
      final c = _controller();

      expect(c.options.startDay, DateTime(2026, 12, 8));
    });

    test('other defaults: no end day, Saturday, 18:00, 90 minutes', () {
      final c = _controller();

      expect(c.options.endDay, isNull);
      expect(c.options.weekdays, {DateTime.saturday});
      expect(c.options.firstMatchHour, 18);
      expect(c.options.firstMatchMinute, 0);
      expect(c.options.slotMinutes, 90);
    });

    test('a fresh controller is valid and can generate', () {
      final c = _controller(teamCount: 4);

      expect(c.windowError, isNull);
      expect(c.canGenerate, isTrue);
    });
  });

  group('startInPast and canGenerate', () {
    test('a start day before today is in the past and blocks Generate', () {
      final c = _controller(teamCount: 4);

      c.setStartDay(DateTime(2026, 12, 7));

      expect(c.startInPast, isTrue);
      expect(c.canGenerate, isFalse);
    });

    test('today itself is not in the past, even after 15:30', () {
      final c = _controller(teamCount: 4);

      c.setStartDay(DateTime(2026, 12, 8));

      expect(c.startInPast, isFalse);
      expect(c.canGenerate, isTrue);
    });

    test('a window error blocks Generate', () {
      final c = _controller();
      c.setEndDay(DateTime(2027, 6, 30));
      c.setStartDay(DateTime(2027, 1, 2));
      c.setWeekday(DateTime.monday, selected: true);
      c.setWeekday(DateTime.saturday, selected: false);

      // Mondays only in a window that is too small for 870 matches: an error.
      expect(c.windowError, isNotNull);
      expect(c.canGenerate, isFalse);
    });
  });

  group('windowError and plan', () {
    test('870 matches, Sat+Sun 2027-01-02..06-30 at 90 minutes: too many, '
        'with minimum playing days from the peak capacity', () {
      final c = _controller();
      c.setWeekday(DateTime.sunday, selected: true);
      c.setStartDay(DateTime(2027, 1, 2));
      c.setEndDay(DateTime(2027, 6, 30));

      expect(
        c.windowError,
        isA<ScheduleWindowTooManyMatches>()
            .having((e) => e.requiredPerDay, 'requiredPerDay', 17)
            .having((e) => e.maxPerDay, 'maxPerDay', 4)
            .having((e) => e.minimumDaysNeeded, 'minimumDaysNeeded', 218)
            .having((e) => e.candidateDays, 'candidateDays', 52),
      );
      expect(c.plan, isNull);
    });

    test('same window at 60 minutes: capacity 6, minimum 145 days', () {
      final c = _controller();
      c.setWeekday(DateTime.sunday, selected: true);
      c.setStartDay(DateTime(2027, 1, 2));
      c.setEndDay(DateTime(2027, 6, 30));
      c.setSlotMinutes(60);

      expect(
        c.windowError,
        isA<ScheduleWindowTooManyMatches>()
            .having((e) => e.requiredPerDay, 'requiredPerDay', 17)
            .having((e) => e.maxPerDay, 'maxPerDay', 6)
            .having((e) => e.minimumDaysNeeded, 'minimumDaysNeeded', 145)
            .having((e) => e.candidateDays, 'candidateDays', 52),
      );
    });

    test('two years Sat+Sun at 60 minutes is valid with a peak of 5', () {
      final c = _controller();
      c.setWeekday(DateTime.sunday, selected: true);
      c.setStartDay(DateTime(2027, 1, 2));
      c.setEndDay(DateTime(2028, 12, 31));
      c.setSlotMinutes(60);

      expect(c.windowError, isNull);
      expect(c.canGenerate, isTrue);
      expect(c.plan, isNotNull);
      expect(c.plan!.matchCount, 870);
      expect(c.plan!.maxPerDay, 5);
    });

    test('two years Sat+Sun at 90 minutes: too many, capacity 4', () {
      final c = _controller();
      c.setWeekday(DateTime.sunday, selected: true);
      c.setStartDay(DateTime(2027, 1, 2));
      c.setEndDay(DateTime(2028, 12, 31));

      expect(
        c.windowError,
        isA<ScheduleWindowTooManyMatches>()
            .having((e) => e.maxPerDay, 'maxPerDay', 4)
            .having((e) => e.minimumDaysNeeded, 'minimumDaysNeeded', 218)
            .having((e) => e.candidateDays, 'candidateDays', 210),
      );
    });

    test('an open end never reports too many matches and has a plan', () {
      final c = _controller();
      c.setStartDay(DateTime(2027, 1, 2));

      expect(c.windowError, isNull);
      expect(c.plan!.matchCount, 870);
      expect(c.plan!.dayCount, 870);
    });

    test('a slot that does not fit a day is reported', () {
      final c = _controller(teamCount: 4);
      c.setFirstMatch(23, 0);
      c.setEndDay(DateTime(2027, 1, 31));

      expect(c.windowError, isA<ScheduleWindowSlotDoesNotFit>());
      expect(c.plan, isNull);
    });

    test('a valid window has a plan with the first and last match', () {
      final c = _controller(teamCount: 4);
      c.setStartDay(DateTime(2027, 1, 2));
      c.setEndDay(DateTime(2027, 12, 31));

      expect(c.windowError, isNull);
      expect(c.plan!.firstDate, DateTime(2027, 1, 2, 18));
      expect(c.plan!.matchCount, 12);
    });
  });

  group('setters', () {
    test('setEndDay(null) makes the window open-ended again', () {
      final c = _controller();
      c.setEndDay(DateTime(2027, 6, 30));

      c.setEndDay(null);

      expect(c.options.endDay, isNull);
    });

    test('setFirstMatch changes the first match time', () {
      final c = _controller();

      c.setFirstMatch(10, 30);

      expect(c.options.firstMatchHour, 10);
      expect(c.options.firstMatchMinute, 30);
    });

    test('setSlotMinutes accepts each allowed value', () {
      final c = _controller();

      for (final minutes in ScheduleOptions.allowedSlotMinutes) {
        c.setSlotMinutes(minutes);
        expect(c.options.slotMinutes, minutes);
      }
    });

    test('setSlotMinutes rejects values outside the allowed four', () {
      final c = _controller();

      expect(() => c.setSlotMinutes(45), throwsArgumentError);
      expect(() => c.setSlotMinutes(0), throwsArgumentError);
      expect(() => c.setSlotMinutes(150), throwsArgumentError);
      expect(c.options.slotMinutes, 90);
    });

    test('the last selected weekday cannot be deselected', () {
      final c = _controller();
      expect(c.options.weekdays, {DateTime.saturday});

      c.setWeekday(DateTime.saturday, selected: false);

      expect(c.options.weekdays, {DateTime.saturday});
    });

    test('another weekday can be removed while one stays selected', () {
      final c = _controller();
      c.setWeekday(DateTime.sunday, selected: true);

      c.setWeekday(DateTime.saturday, selected: false);

      expect(c.options.weekdays, {DateTime.sunday});
    });

    test('a weekday outside 1..7 is rejected', () {
      final c = _controller();

      expect(() => c.setWeekday(0, selected: true), throwsArgumentError);
    });

    test('a weekday change notifies once, a no-op does not', () {
      final c = _controller();
      var notified = 0;
      c.addListener(() => notified++);

      c.setWeekday(DateTime.sunday, selected: true);
      c.setWeekday(DateTime.sunday, selected: true);

      expect(notified, 1);
    });
  });
}
