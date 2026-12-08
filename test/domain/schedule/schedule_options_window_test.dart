import 'package:flutter_test/flutter_test.dart';
import 'package:game_grid/domain/schedule/schedule_options_window.dart';
import 'package:game_grid/models/schedule_options.dart';

void main() {
  test('the window carries every field of the options', () {
    final options = ScheduleOptions(
      startDay: DateTime(2027, 1, 2),
      endDay: DateTime(2027, 6, 30),
      weekdays: {DateTime.saturday, DateTime.sunday},
      firstMatchHour: 10,
      firstMatchMinute: 15,
      slotMinutes: 60,
    );

    final window = scheduleWindowOf(options);

    expect(window.startDay, options.startDay);
    expect(window.endDay, options.endDay);
    expect(window.weekdays, {DateTime.saturday, DateTime.sunday});
    expect(window.firstMatchHour, 10);
    expect(window.firstMatchMinute, 15);
    expect(window.slotMinutes, 60);
  });
}
