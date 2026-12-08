import 'package:flutter/foundation.dart';

import '../domain/schedule/schedule_options_window.dart';
import '../domain/schedule/schedule_window.dart';
import '../models/schedule_options.dart';

/// State of the schedule options dialog (S84): the owner's [ScheduleOptions], the S83 window
/// validation and the preview plan. Pure: no I/O. The dialog view only reads it and calls setters.
///
/// Defaults: the start day is the league start date when it is today or later, otherwise today
/// (local); no end day; Saturday; 18:00; 90 minutes. The setters keep the weekday set non-empty:
/// the last selected weekday cannot be deselected. [setSlotMinutes] rejects values outside
/// [ScheduleOptions.allowedSlotMinutes] with an [ArgumentError].
class ScheduleOptionsController extends ChangeNotifier {
  /// [now] is the clock for "today" (local). [leagueStartDay] is the league start date, or null.
  /// [teamCount] is the number of teams (at least 2); the schedule has `teamCount * (teamCount - 1)`
  /// matches.
  ScheduleOptionsController({
    required this.now,
    required DateTime? leagueStartDay,
    required this.teamCount,
  }) : assert(teamCount >= 2),
       _options = ScheduleOptions(
         startDay: _defaultStartDay(now(), leagueStartDay),
       );

  /// Clock for "today" (local calendar day).
  final DateTime Function() now;

  /// Number of teams in the league.
  final int teamCount;

  ScheduleOptions _options;

  /// The options chosen so far.
  ScheduleOptions get options => _options;

  /// The S83 window built from [options].
  ScheduleWindow get window => scheduleWindowOf(_options);

  /// True when the start day is before today (local). Set by a route other than the date picker,
  /// which cannot select past days.
  bool get startInPast => _day(_options.startDay).isBefore(_day(now()));

  /// The S83 validation of [window] for [teamCount] teams, or null when the window holds all matches.
  ScheduleWindowError? get windowError =>
      validateScheduleWindow(_matchCount, window);

  /// The preview of the plan, or null when [windowError] is set.
  ScheduleWindowPlan? get plan =>
      windowError == null ? planScheduleWindow(_matchCount, window) : null;

  /// True when Generate may be pressed (the view adds "not generating").
  bool get canGenerate => !startInPast && windowError == null;

  int get _matchCount => teamCount * (teamCount - 1);

  void setStartDay(DateTime day) => _update(_options.copyWith(startDay: day));

  /// Sets the last day of the window (inclusive), or null for an open end.
  void setEndDay(DateTime? day) => _update(
    day == null
        ? _options.copyWith(clearEndDay: true)
        : _options.copyWith(endDay: day),
  );

  /// Selects or deselects [weekday] (`DateTime.monday`..`DateTime.sunday`). Deselecting the last
  /// selected weekday is ignored.
  void setWeekday(int weekday, {required bool selected}) {
    if (weekday < DateTime.monday || weekday > DateTime.sunday) {
      throw ArgumentError.value(weekday, 'weekday', 'must be 1..7');
    }
    final current = _options.weekdays;
    if (selected) {
      if (current.contains(weekday)) return;
      _update(_options.copyWith(weekdays: {...current, weekday}));
      return;
    }
    if (!current.contains(weekday) || current.length == 1) return;
    _update(_options.copyWith(weekdays: {...current}..remove(weekday)));
  }

  void setFirstMatch(int hour, int minute) => _update(
    _options.copyWith(firstMatchHour: hour, firstMatchMinute: minute),
  );

  /// Sets the minutes between matches. Must be one of [ScheduleOptions.allowedSlotMinutes].
  void setSlotMinutes(int minutes) {
    if (!ScheduleOptions.allowedSlotMinutes.contains(minutes)) {
      throw ArgumentError.value(
        minutes,
        'minutes',
        'must be one of ${ScheduleOptions.allowedSlotMinutes}',
      );
    }
    _update(_options.copyWith(slotMinutes: minutes));
  }

  void _update(ScheduleOptions next) {
    if (next == _options) return;
    _options = next;
    notifyListeners();
  }

  /// The league start date when it is today or later (local), otherwise today.
  static DateTime _defaultStartDay(DateTime today, DateTime? leagueStartDay) {
    final todayDay = _day(today);
    if (leagueStartDay == null) return todayDay;
    final start = DateTime(
      leagueStartDay.year,
      leagueStartDay.month,
      leagueStartDay.day,
    );
    return start.isBefore(todayDay) ? todayDay : start;
  }

  /// Local midnight of the calendar day of [date].
  static DateTime _day(DateTime date) =>
      DateTime(date.year, date.month, date.day);
}
