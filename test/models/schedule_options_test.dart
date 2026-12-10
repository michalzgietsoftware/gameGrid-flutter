import 'package:flutter_test/flutter_test.dart';
import 'package:game_grid/models/schedule_options.dart';

void main() {
  final start = DateTime(2027, 1, 2);

  test('defaults: Saturday, 18:00, 90 minutes, open end', () {
    final options = ScheduleOptions(startDay: start);

    expect(options.endDay, isNull);
    expect(options.weekdays, {DateTime.saturday});
    expect(options.firstMatchHour, 18);
    expect(options.firstMatchMinute, 0);
    expect(options.slotMinutes, 90);
  });

  test('the allowed slot lengths are 60, 75, 90 and 120', () {
    expect(ScheduleOptions.allowedSlotMinutes, [60, 75, 90, 120]);
  });

  test('equal fields are equal, with the same hash code', () {
    final a = ScheduleOptions(
      startDay: start,
      endDay: DateTime(2027, 6, 30),
      weekdays: {DateTime.saturday, DateTime.sunday},
      slotMinutes: 60,
    );
    final b = ScheduleOptions(
      startDay: start,
      endDay: DateTime(2027, 6, 30),
      weekdays: {DateTime.sunday, DateTime.saturday},
      slotMinutes: 60,
    );

    expect(a, b);
    expect(a.hashCode, b.hashCode);
  });

  test('any differing field makes the options unequal', () {
    final base = ScheduleOptions(startDay: start);

    expect(base, isNot(base.copyWith(startDay: DateTime(2027, 1, 3))));
    expect(base, isNot(base.copyWith(endDay: DateTime(2027, 2, 1))));
    expect(base, isNot(base.copyWith(weekdays: {DateTime.sunday})));
    expect(base, isNot(base.copyWith(firstMatchHour: 10)));
    expect(base, isNot(base.copyWith(firstMatchMinute: 30)));
    expect(base, isNot(base.copyWith(slotMinutes: 60)));
  });

  test('copyWith replaces only the given fields', () {
    final base = ScheduleOptions(
      startDay: start,
      endDay: DateTime(2027, 6, 30),
    );

    final changed = base.copyWith(slotMinutes: 120);

    expect(changed.startDay, start);
    expect(changed.endDay, DateTime(2027, 6, 30));
    expect(changed.weekdays, {DateTime.saturday});
    expect(changed.slotMinutes, 120);
  });

  test('copyWith(clearEndDay: true) makes the window open-ended', () {
    final base = ScheduleOptions(
      startDay: start,
      endDay: DateTime(2027, 6, 30),
    );

    expect(base.copyWith(clearEndDay: true).endDay, isNull);
  });

  test('weekdays cannot be changed through the set it was built from', () {
    final source = {DateTime.saturday};
    final options = ScheduleOptions(startDay: start, weekdays: source);

    source.add(DateTime.sunday);

    expect(options.weekdays, {DateTime.saturday});
    expect(() => options.weekdays.add(DateTime.monday), throwsUnsupportedError);
  });

  test('an hour outside 0..23 is rejected', () {
    expect(
      () => ScheduleOptions(startDay: start, firstMatchHour: 24),
      throwsA(isA<AssertionError>()),
    );
  });

  test('a minute outside 0..59 is rejected', () {
    expect(
      () => ScheduleOptions(startDay: start, firstMatchMinute: 60),
      throwsA(isA<AssertionError>()),
    );
  });

  test('a slot length outside the four allowed values is rejected', () {
    expect(
      () => ScheduleOptions(startDay: start, slotMinutes: 45),
      throwsA(isA<AssertionError>()),
    );
  });
}
