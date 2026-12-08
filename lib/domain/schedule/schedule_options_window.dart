import '../../models/schedule_options.dart';
import 'schedule_window.dart';

/// The S83 window for the owner's [options] (S84). Pure: no I/O, no clock.
ScheduleWindow scheduleWindowOf(ScheduleOptions options) => ScheduleWindow(
  startDay: options.startDay,
  endDay: options.endDay,
  weekdays: options.weekdays,
  firstMatchHour: options.firstMatchHour,
  firstMatchMinute: options.firstMatchMinute,
  slotMinutes: options.slotMinutes,
);
