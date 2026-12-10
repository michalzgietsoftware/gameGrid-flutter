import 'package:flutter_test/flutter_test.dart';
import 'package:game_grid/domain/schedule/schedule_window.dart';

/// Saturday and Sunday, first match 18:00, default slot unless given.
ScheduleWindow weekend({
  required DateTime start,
  DateTime? end,
  int slot = 90,
}) {
  return ScheduleWindow(
    startDay: start,
    endDay: end,
    weekdays: const {DateTime.saturday, DateTime.sunday},
    slotMinutes: slot,
  );
}

/// Playing days (selected weekdays) from [start] to [end] inclusive, built independently of the
/// implementation.
List<DateTime> playingDays(DateTime start, DateTime end, Set<int> weekdays) {
  final days = <DateTime>[];
  for (var n = 0; ; n++) {
    final day = DateTime(start.year, start.month, start.day + n);
    if (day.isAfter(end)) break;
    if (weekdays.contains(day.weekday)) days.add(day);
  }
  return days;
}

void expectTooMany(
  ScheduleWindowError? error, {
  required int requiredPerDay,
  required int maxPerDay,
  required int minimumDaysNeeded,
  required int candidateDays,
}) {
  expect(error, isA<ScheduleWindowTooManyMatches>());
  final e = error as ScheduleWindowTooManyMatches;
  expect(
    [e.requiredPerDay, e.maxPerDay, e.minimumDaysNeeded, e.candidateDays],
    [requiredPerDay, maxPerDay, minimumDaysNeeded, candidateDays],
  );
}

void main() {
  group('ScheduleWindow constructor', () {
    test('default slot is 90 minutes and default first match 18:00', () {
      final window = ScheduleWindow(startDay: DateTime(2027, 1, 2));
      expect(window.slotMinutes, 90);
      expect(window.firstMatchHour, 18);
      expect(window.firstMatchMinute, 0);
      expect(window.weekdays, {DateTime.saturday});
    });

    test('asserts the hour, minute and slot ranges', () {
      final start = DateTime(2027, 1, 2);
      expect(
        () => ScheduleWindow(startDay: start, firstMatchHour: 24),
        throwsA(isA<AssertionError>()),
      );
      expect(
        () => ScheduleWindow(startDay: start, firstMatchHour: -1),
        throwsA(isA<AssertionError>()),
      );
      expect(
        () => ScheduleWindow(startDay: start, firstMatchMinute: 60),
        throwsA(isA<AssertionError>()),
      );
      expect(
        () => ScheduleWindow(startDay: start, slotMinutes: 0),
        throwsA(isA<AssertionError>()),
      );
    });

    test('the time part of startDay and endDay is ignored', () {
      final plain = weekend(
        start: DateTime(2027, 1, 2),
        end: DateTime(2027, 1, 9),
      );
      final withTimes = weekend(
        start: DateTime(2027, 1, 2, 23, 59),
        end: DateTime(2027, 1, 9, 0, 5),
      );
      expect(
        planScheduleWindow(3, withTimes).firstDate,
        planScheduleWindow(3, plain).firstDate,
      );
      expect(
        planScheduleWindow(3, withTimes).lastDate,
        planScheduleWindow(3, plain).lastDate,
      );
      expect(validateScheduleWindow(3, withTimes), isNull);
    });
  });

  group('owner cases (first match 18:00)', () {
    final halfYearStart = DateTime(2027, 1, 2);
    final halfYearEnd = DateTime(2027, 6, 30);

    test('870 matches, 6 months, slot 60: 17 per day needed, capacity 6', () {
      final error = validateScheduleWindow(
        870,
        weekend(start: halfYearStart, end: halfYearEnd, slot: 60),
      );
      expectTooMany(
        error,
        requiredPerDay: 17,
        maxPerDay: 6,
        minimumDaysNeeded: 145,
        candidateDays: 52,
      );
    });

    test('870 matches, 6 months, slot 75 and 90: capacity 4', () {
      for (final slot in [75, 90]) {
        final error = validateScheduleWindow(
          870,
          weekend(start: halfYearStart, end: halfYearEnd, slot: slot),
        );
        expectTooMany(
          error,
          requiredPerDay: 17,
          maxPerDay: 4,
          minimumDaysNeeded: 218,
          candidateDays: 52,
        );
      }
    });

    test('870 matches, 6 months, slot 120: capacity 3', () {
      final error = validateScheduleWindow(
        870,
        weekend(start: halfYearStart, end: halfYearEnd, slot: 120),
      );
      expectTooMany(
        error,
        requiredPerDay: 17,
        maxPerDay: 3,
        minimumDaysNeeded: 290,
        candidateDays: 52,
      );
    });

    test('870 matches, 2 years: fits at slot 60 with peak 5 over 210 days', () {
      final window = weekend(
        start: DateTime(2027, 1, 2),
        end: DateTime(2028, 12, 31),
        slot: 60,
      );
      expect(validateScheduleWindow(870, window), isNull);
      final plan = planScheduleWindow(870, window);
      expect(plan.dayCount, 210);
      expect(plan.maxPerDay, 5);
      expect(plan.matchCount, 870);
    });

    test('870 matches, 2 years: slot 90 needs 5 per day, capacity 4', () {
      final error = validateScheduleWindow(
        870,
        weekend(start: DateTime(2027, 1, 2), end: DateTime(2028, 12, 31)),
      );
      expectTooMany(
        error,
        requiredPerDay: 5,
        maxPerDay: 4,
        minimumDaysNeeded: 218,
        candidateDays: 210,
      );
    });

    test('12 matches, Saturdays only, 4 days: 3 per day at 90 minutes', () {
      final window = ScheduleWindow(
        startDay: DateTime(2027, 1, 2),
        endDay: DateTime(2027, 1, 23),
      );
      expect(validateScheduleWindow(12, window), isNull);
      final dates = assignMatchDates(12, window);
      expect(dates, [
        DateTime(2027, 1, 2, 18),
        DateTime(2027, 1, 2, 19, 30),
        DateTime(2027, 1, 2, 21),
        DateTime(2027, 1, 9, 18),
        DateTime(2027, 1, 9, 19, 30),
        DateTime(2027, 1, 9, 21),
        DateTime(2027, 1, 16, 18),
        DateTime(2027, 1, 16, 19, 30),
        DateTime(2027, 1, 16, 21),
        DateTime(2027, 1, 23, 18),
        DateTime(2027, 1, 23, 19, 30),
        DateTime(2027, 1, 23, 21),
      ]);
      final plan = planScheduleWindow(12, window);
      expect(plan.dayCount, 4);
      expect(plan.maxPerDay, 3);
    });
  });

  group('capacity', () {
    test(
      'per slot length at 18:00: 6, 4, 4, 3 (fill and overflow one day)',
      () {
        const capacities = {60: 6, 75: 4, 90: 4, 120: 3};
        final saturday = DateTime(2027, 1, 2);
        for (final entry in capacities.entries) {
          final window = ScheduleWindow(
            startDay: saturday,
            endDay: saturday,
            slotMinutes: entry.key,
          );
          final cap = entry.value;
          expect(validateScheduleWindow(cap, window), isNull);
          expect(planScheduleWindow(cap, window).maxPerDay, cap);
          expectTooMany(
            validateScheduleWindow(cap + 1, window),
            requiredPerDay: cap + 1,
            maxPerDay: cap,
            minimumDaysNeeded: 2,
            candidateDays: 1,
          );
        }
      },
    );
  });

  group('spreading', () {
    test(
      'fewer matches than days: one per day, gaps differ by at most one',
      () {
        final start = DateTime(2027, 1, 2);
        final end = DateTime(2027, 6, 30);
        final window = weekend(start: start, end: end);
        final dates = assignMatchDates(6, window);
        expect(dates.toSet().length, 6);
        final days = playingDays(start, end, {
          DateTime.saturday,
          DateTime.sunday,
        });
        expect(days.length, 52);
        final indexes = [
          for (final date in dates)
            days.indexWhere(
              (day) =>
                  day.year == date.year &&
                  day.month == date.month &&
                  day.day == date.day,
            ),
        ];
        expect(indexes.every((i) => i >= 0), isTrue);
        final gaps = [
          for (var i = 1; i < indexes.length; i++) indexes[i] - indexes[i - 1],
        ];
        final smallest = gaps.reduce((a, b) => a < b ? a : b);
        final largest = gaps.reduce((a, b) => a > b ? a : b);
        expect(largest - smallest, lessThanOrEqualTo(1));
      },
    );

    test('dates are strictly increasing; first and last inside the window', () {
      final start = DateTime(2027, 1, 2);
      final end = DateTime(2028, 12, 31, 23, 59);
      final window = weekend(start: start, end: end, slot: 60);
      final dates = assignMatchDates(870, window);
      expect(dates.length, 870);
      for (var i = 1; i < dates.length; i++) {
        expect(dates[i].isAfter(dates[i - 1]), isTrue, reason: 'index $i');
      }
      expect(dates.first.isBefore(start), isFalse);
      expect(dates.last.isAfter(end), isFalse);
    });
  });

  group('open end', () {
    test('12 Saturdays from 2027-01-02 end on 2027-03-20', () {
      final window = ScheduleWindow(startDay: DateTime(2027, 1, 2));
      final plan = planScheduleWindow(12, window);
      expect(plan.lastDate, DateTime(2027, 3, 20, 18));
      expect(plan.dayCount, 12);
      expect(plan.maxPerDay, 1);
      expect(plan.firstDate, DateTime(2027, 1, 2, 18));
    });

    test('{Monday, Wednesday} from a Tuesday: Wed, Mon, Wed, Mon', () {
      final window = ScheduleWindow(
        startDay: DateTime(2027, 1, 5),
        weekdays: const {DateTime.monday, DateTime.wednesday},
      );
      final dates = assignMatchDates(4, window);
      expect(dates, [
        DateTime(2027, 1, 6, 18),
        DateTime(2027, 1, 11, 18),
        DateTime(2027, 1, 13, 18),
        DateTime(2027, 1, 18, 18),
      ]);
      expect(
        [for (final d in dates) d.weekday],
        [
          DateTime.wednesday,
          DateTime.monday,
          DateTime.wednesday,
          DateTime.monday,
        ],
      );
    });
  });

  group('validation errors', () {
    test('no weekdays (empty set)', () {
      final window = ScheduleWindow(
        startDay: DateTime(2027, 1, 2),
        weekdays: const {},
      );
      expect(
        validateScheduleWindow(5, window),
        isA<ScheduleWindowNoWeekdays>(),
      );
    });

    test('end before start', () {
      final window = weekend(
        start: DateTime(2027, 1, 10),
        end: DateTime(2027, 1, 9),
      );
      expect(
        validateScheduleWindow(5, window),
        isA<ScheduleWindowEndBeforeStart>(),
      );
    });

    test('no candidate days: start and end on a Monday, Saturdays only', () {
      final window = ScheduleWindow(
        startDay: DateTime(2027, 1, 4),
        endDay: DateTime(2027, 1, 4),
      );
      expect(
        validateScheduleWindow(5, window),
        isA<ScheduleWindowNoCandidateDays>(),
      );
    });

    test('slot does not fit: first match 23:30, slot 60', () {
      final window = ScheduleWindow(
        startDay: DateTime(2027, 1, 2),
        endDay: DateTime(2027, 1, 9),
        firstMatchHour: 23,
        firstMatchMinute: 30,
        slotMinutes: 60,
      );
      expect(
        validateScheduleWindow(5, window),
        isA<ScheduleWindowSlotDoesNotFit>(),
      );
    });

    test('7 matches on one Saturday at slot 60 is too many (capacity 6)', () {
      final window = ScheduleWindow(
        startDay: DateTime(2027, 1, 2),
        endDay: DateTime(2027, 1, 2),
        slotMinutes: 60,
      );
      expectTooMany(
        validateScheduleWindow(7, window),
        requiredPerDay: 7,
        maxPerDay: 6,
        minimumDaysNeeded: 2,
        candidateDays: 1,
      );
    });

    test('no valid weekday (empty, 0, 8, -1) is NoWeekdays on open and closed windows', () {
      // The timeout guards against an endless candidate search; the synchronous loop itself
      // could not be interrupted, so the early return in validation is the real guard.
      for (final weekdays in [
        <int>{},
        {0},
        {8},
        {-1},
      ]) {
        final open = ScheduleWindow(
          startDay: DateTime(2027, 1, 2),
          weekdays: weekdays,
        );
        final closed = ScheduleWindow(
          startDay: DateTime(2027, 1, 2),
          endDay: DateTime(2027, 1, 9),
          weekdays: weekdays,
        );
        expect(
          validateScheduleWindow(5, open),
          isA<ScheduleWindowNoWeekdays>(),
          reason: '$weekdays open',
        );
        expect(
          validateScheduleWindow(5, closed),
          isA<ScheduleWindowNoWeekdays>(),
          reason: '$weekdays closed',
        );
        expect(
          () => assignMatchDates(5, open),
          throwsA(isA<StateError>()),
          reason: '$weekdays open assign',
        );
      }
    }, timeout: const Timeout(Duration(seconds: 5)));

    test('out-of-range weekdays are ignored next to valid ones', () {
      // {0, 3}: only Wednesday (3) counts, so the open window gives Wednesdays.
      final window = ScheduleWindow(
        startDay: DateTime(2027, 1, 2),
        weekdays: const {0, DateTime.wednesday},
      );
      expect(validateScheduleWindow(2, window), isNull);
      expect(assignMatchDates(2, window), [
        DateTime(2027, 1, 6, 18),
        DateTime(2027, 1, 13, 18),
      ]);
    });

    test('ArgumentError for matchCount 0 (validate, plan and assign)', () {
      final window = ScheduleWindow(startDay: DateTime(2027, 1, 2));
      expect(() => validateScheduleWindow(0, window), throwsArgumentError);
      expect(() => planScheduleWindow(0, window), throwsArgumentError);
      expect(() => assignMatchDates(0, window), throwsArgumentError);
    });

    test(
      'StateError from planScheduleWindow and assignMatchDates when invalid',
      () {
        final window = ScheduleWindow(
          startDay: DateTime(2027, 1, 2),
          weekdays: const {},
        );
        expect(() => planScheduleWindow(5, window), throwsStateError);
        expect(
          () => assignMatchDates(5, window),
          throwsA(
            isA<StateError>().having(
              (e) => e.message,
              'message',
              allOf(
                contains('ScheduleWindowNoWeekdays'),
                isNot(contains('Instance of')),
              ),
            ),
          ),
        );
      },
    );
  });

  group('DST days (local wall-clock time kept)', () {
    test('2027-03-28 spring change: 6 matches, Sat 27 to Sun 4 April', () {
      final window = weekend(
        start: DateTime(2027, 3, 27),
        end: DateTime(2027, 4, 4),
      );
      expect(validateScheduleWindow(6, window), isNull);
      final dates = assignMatchDates(6, window);
      expect(dates, [
        DateTime(2027, 3, 27, 18),
        DateTime(2027, 3, 27, 19, 30),
        DateTime(2027, 3, 28, 18),
        DateTime(2027, 4, 3, 18),
        DateTime(2027, 4, 3, 19, 30),
        DateTime(2027, 4, 4, 18),
      ]);
    });

    test('2027-10-31 autumn change: 4 matches, Sat 30 Oct to Sun 7 Nov', () {
      final window = weekend(
        start: DateTime(2027, 10, 30),
        end: DateTime(2027, 11, 7),
      );
      expect(validateScheduleWindow(4, window), isNull);
      final dates = assignMatchDates(4, window);
      expect(dates, [
        DateTime(2027, 10, 30, 18),
        DateTime(2027, 10, 31, 18),
        DateTime(2027, 11, 6, 18),
        DateTime(2027, 11, 7, 18),
      ]);
      for (final date in dates) {
        expect(date.hour, 18);
        expect(date.minute, 0);
      }
    });
  });
}
