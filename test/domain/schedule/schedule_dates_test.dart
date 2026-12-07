import 'package:flutter_test/flutter_test.dart';
import 'package:game_grid/domain/schedule/schedule_dates.dart';

void main() {
  // Fixed clock: Monday 2026-12-07 12:00 UTC.
  final now = DateTime.utc(2026, 12, 7, 12);

  group('future startDate', () {
    test('same UTC day at 18:00, then +7 days per match', () {
      final dates = assignScheduledDates(
        3,
        startDate: DateTime.utc(2027, 1, 6),
        now: now,
      );
      expect(dates, [
        DateTime.utc(2027, 1, 6, 18),
        DateTime.utc(2027, 1, 13, 18),
        DateTime.utc(2027, 1, 20, 18),
      ]);
    });

    test('time of day of startDate is ignored', () {
      final dates = assignScheduledDates(
        1,
        startDate: DateTime.utc(2027, 1, 6, 23, 59),
        now: now,
      );
      expect(dates, [DateTime.utc(2027, 1, 6, 18)]);
    });
  });

  group('past startDate', () {
    test('same weekday as today: today at 18:00 (today allowed)', () {
      // 2026-11-30 is a Monday, same as now.
      final dates = assignScheduledDates(
        2,
        startDate: DateTime.utc(2026, 11, 30, 9),
        now: now,
      );
      expect(dates, [
        DateTime.utc(2026, 12, 7, 18),
        DateTime.utc(2026, 12, 14, 18),
      ]);
    });

    test('same weekday as today, now after 18:00: today is kept', () {
      final dates = assignScheduledDates(
        1,
        startDate: DateTime.utc(2026, 11, 30),
        now: DateTime.utc(2026, 12, 7, 20),
      );
      expect(dates, [DateTime.utc(2026, 12, 7, 18)]);
    });

    test('different weekday: next occurrence of the start weekday', () {
      // 2026-12-05 is a Saturday; from Monday 12-07 the next one is 12-12.
      final dates = assignScheduledDates(
        3,
        startDate: DateTime.utc(2026, 12, 5),
        now: now,
      );
      expect(dates, [
        DateTime.utc(2026, 12, 12, 18),
        DateTime.utc(2026, 12, 19, 18),
        DateTime.utc(2026, 12, 26, 18),
      ]);
    });

    test('a Sunday start from a Monday is 6 days ahead', () {
      // 2026-12-06 is a Sunday.
      final dates = assignScheduledDates(
        1,
        startDate: DateTime.utc(2026, 12, 6),
        now: now,
      );
      expect(dates, [DateTime.utc(2026, 12, 13, 18)]);
    });
  });

  group('no startDate (next Saturday)', () {
    test('from Monday: the coming Saturday 18:00 UTC', () {
      expect(assignScheduledDates(1, now: now), [
        DateTime.utc(2026, 12, 12, 18),
      ]);
    });

    test('when now is itself a Saturday: +7 days, not today', () {
      final saturday = DateTime.utc(2026, 12, 5, 10);
      expect(assignScheduledDates(1, now: saturday), [
        DateTime.utc(2026, 12, 12, 18),
      ]);
    });

    test('from Sunday: 6 days ahead', () {
      expect(assignScheduledDates(1, now: DateTime.utc(2026, 12, 6, 9)), [
        DateTime.utc(2026, 12, 12, 18),
      ]);
    });

    test('from Friday: 1 day ahead', () {
      expect(assignScheduledDates(1, now: DateTime.utc(2026, 12, 4, 23, 59)), [
        DateTime.utc(2026, 12, 5, 18),
      ]);
    });
  });

  group('UTC boundaries', () {
    test('no startDate uses the UTC weekday, not the local one', () {
      // 23:30 on Saturday 2026-12-05 at UTC-5 is Sunday 04:30 UTC.
      final now = DateTime.parse('2026-12-05T23:30:00-05:00');
      expect(now.toUtc(), DateTime.utc(2026, 12, 6, 4, 30));
      expect(assignScheduledDates(1, now: now), [
        DateTime.utc(2026, 12, 12, 18),
      ]);
    });

    test('future startDate with an offset is converted to its UTC day', () {
      // 01:00 on 2027-01-06 at UTC+5 is 20:00 UTC on 2027-01-05.
      final start = DateTime.parse('2027-01-06T01:00:00+05:00');
      expect(assignScheduledDates(1, startDate: start, now: now), [
        DateTime.utc(2027, 1, 5, 18),
      ]);
    });

    test('startDate just before UTC midnight stays on its UTC day', () {
      final start = DateTime.parse('2027-01-06T23:45:00-02:00');
      // 01:45 UTC on 2027-01-07.
      expect(assignScheduledDates(1, startDate: start, now: now), [
        DateTime.utc(2027, 1, 7, 18),
      ]);
    });

    test('results are UTC instants', () {
      final dates = assignScheduledDates(
        2,
        startDate: DateTime.parse('2027-01-06T10:00:00+02:00'),
        now: now,
      );
      expect(dates.every((d) => d.isUtc), isTrue);
    });
  });

  group('offsets and DST', () {
    test('match i is 7 * i days after match 0 (across the EU DST change)', () {
      // EU clocks change on 2027-03-28; the UTC instants must still be exactly 7 days apart.
      final dates = assignScheduledDates(
        6,
        startDate: DateTime.utc(2027, 3, 24),
        now: now,
      );
      for (var i = 0; i < dates.length; i++) {
        expect(
          dates[i].difference(dates[0]),
          Duration(days: 7 * i),
          reason: 'match $i',
        );
        expect(dates[i].hour, 18);
      }
    });
  });

  group('edge cases', () {
    test('zero matches: empty list', () {
      expect(assignScheduledDates(0, now: now), isEmpty);
    });

    test('negative count: ArgumentError', () {
      expect(() => assignScheduledDates(-1, now: now), throwsArgumentError);
    });
  });
}
