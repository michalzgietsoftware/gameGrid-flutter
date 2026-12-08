/// Minutes in one civil day.
const int _minutesPerDay = 24 * 60;

/// When the matches of a league are played: the date range, the playing weekdays, the first
/// match time of a day and the minutes between match starts.
///
/// Only the calendar day of [startDay] and [endDay] is used. [weekdays] holds
/// `DateTime.monday`..`DateTime.sunday`. The k-th match of a day (k = 0, 1, ...) starts at
/// [firstMatchHour]:[firstMatchMinute] plus `k * slotMinutes`. All times are device-local civil
/// time.
class ScheduleWindow {
  // No assert on [weekdays]: a const constructor cannot test set contents. Validation counts only
  // the values in 1..7 (see [_playingWeekdays]); when none is left it reports
  // ScheduleWindowNoWeekdays.
  const ScheduleWindow({
    required this.startDay,
    this.endDay,
    this.weekdays = const {DateTime.saturday},
    this.firstMatchHour = 18,
    this.firstMatchMinute = 0,
    this.slotMinutes = 90,
  }) : assert(firstMatchHour >= 0 && firstMatchHour <= 23),
       assert(firstMatchMinute >= 0 && firstMatchMinute <= 59),
       assert(slotMinutes >= 1);

  /// First day of the window. Only the calendar day is used.
  final DateTime startDay;

  /// Last day of the window, inclusive. Only the calendar day is used. Null means an open end:
  /// candidate days are generated on demand, with no limit.
  final DateTime? endDay;

  /// Playing weekdays (`DateTime.monday`..`DateTime.sunday`). Values outside 1..7 count as
  /// missing. When no valid weekday is left, [validateScheduleWindow] reports
  /// ScheduleWindowNoWeekdays.
  final Set<int> weekdays;

  /// Hour of the first match of a day, local civil time, 0..23.
  final int firstMatchHour;

  /// Minute of the first match of a day, 0..59.
  final int firstMatchMinute;

  /// Minutes between the starts of two matches on one day, at least 1. The default is 90.
  final int slotMinutes;
}

/// Why a [ScheduleWindow] cannot hold the matches. Returned by [validateScheduleWindow].
/// [planScheduleWindow] and [assignMatchDates] throw [StateError] for these.
sealed class ScheduleWindowError {
  const ScheduleWindowError();

  @override
  String toString() => '$runtimeType';
}

/// No valid playing weekday: [ScheduleWindow.weekdays] is empty or has no value in 1..7.
final class ScheduleWindowNoWeekdays extends ScheduleWindowError {
  const ScheduleWindowNoWeekdays();
}

/// [ScheduleWindow.endDay] is before [ScheduleWindow.startDay] (by calendar day).
final class ScheduleWindowEndBeforeStart extends ScheduleWindowError {
  const ScheduleWindowEndBeforeStart();
}

/// A closed window has no playing day between its start and end (for example one day, on a
/// weekday that is not selected).
final class ScheduleWindowNoCandidateDays extends ScheduleWindowError {
  const ScheduleWindowNoCandidateDays();
}

/// The first match plus one slot does not fit before midnight: the capacity of one day is 0.
final class ScheduleWindowSlotDoesNotFit extends ScheduleWindowError {
  const ScheduleWindowSlotDoesNotFit();
}

/// The closed window cannot hold all matches at [maxPerDay] matches per day.
final class ScheduleWindowTooManyMatches extends ScheduleWindowError {
  const ScheduleWindowTooManyMatches({
    required this.requiredPerDay,
    required this.maxPerDay,
    required this.minimumDaysNeeded,
    required this.candidateDays,
  });

  /// Matches per playing day needed to fit everything into the window:
  /// `ceil(matchCount / candidateDays)`.
  final int requiredPerDay;

  /// Capacity of one day: how many matches fit on one playing day at this slot length. This is
  /// NOT the peak of a plan (that is [ScheduleWindowPlan.maxPerDay]).
  final int maxPerDay;

  /// Playing days needed at [maxPerDay] matches per day: `ceil(matchCount / maxPerDay)`.
  final int minimumDaysNeeded;

  /// Playing days (days whose weekday is selected) in the window, not calendar days.
  final int candidateDays;

  @override
  String toString() =>
      'ScheduleWindowTooManyMatches(requiredPerDay: $requiredPerDay, '
      'maxPerDay: $maxPerDay, minimumDaysNeeded: $minimumDaysNeeded, '
      'candidateDays: $candidateDays)';
}

/// Summary of a planned window, for the preview. Built by [planScheduleWindow].
class ScheduleWindowPlan {
  const ScheduleWindowPlan({
    required this.matchCount,
    required this.dayCount,
    required this.maxPerDay,
    required this.firstDate,
    required this.lastDate,
  });

  /// Number of matches planned.
  final int matchCount;

  /// Playing days that have at least one match in this plan.
  final int dayCount;

  /// Peak number of matches on one day in this plan (the busiest day of this plan). This is NOT
  /// the capacity of one day ([ScheduleWindowTooManyMatches.maxPerDay]).
  final int maxPerDay;

  /// Local start instant of the first match.
  final DateTime firstDate;

  /// Local start instant of the last match.
  final DateTime lastDate;
}

/// Null when [window] can hold [matchCount] matches, otherwise the first failing rule, checked in
/// this order: no weekdays, end before start, no candidate days (closed window), slot does not
/// fit (capacity below 1), too many matches (closed window).
///
/// Throws [ArgumentError] when [matchCount] is less than 1.
ScheduleWindowError? validateScheduleWindow(
  int matchCount,
  ScheduleWindow window,
) {
  _checkMatchCount(matchCount);
  if (_playingWeekdays(window).isEmpty) return const ScheduleWindowNoWeekdays();
  final end = window.endDay;
  if (end != null && _day(end).isBefore(_day(window.startDay))) {
    return const ScheduleWindowEndBeforeStart();
  }
  // Playing days of a closed window; null for an open end.
  final candidates = end == null ? null : _candidateDays(window).length;
  if (candidates == 0) return const ScheduleWindowNoCandidateDays();
  final capacity = _capacityPerDay(window);
  if (capacity < 1) return const ScheduleWindowSlotDoesNotFit();
  if (candidates != null) {
    final requiredPerDay = _ceilDiv(matchCount, candidates);
    if (requiredPerDay > capacity) {
      return ScheduleWindowTooManyMatches(
        requiredPerDay: requiredPerDay,
        maxPerDay: capacity,
        minimumDaysNeeded: _ceilDiv(matchCount, capacity),
        candidateDays: candidates,
      );
    }
  }
  return null;
}

/// Summary of the plan for [matchCount] matches in [window], for the preview.
///
/// Throws [StateError] when [validateScheduleWindow] returns an error, and [ArgumentError] when
/// [matchCount] is less than 1.
ScheduleWindowPlan planScheduleWindow(int matchCount, ScheduleWindow window) {
  final dates = assignMatchDates(matchCount, window);
  var dayCount = 0;
  var maxPerDay = 0;
  var runOnDay = 0;
  DateTime? previous;
  for (final date in dates) {
    if (previous != null && _sameDay(previous, date)) {
      runOnDay++;
    } else {
      dayCount++;
      runOnDay = 1;
    }
    if (runOnDay > maxPerDay) maxPerDay = runOnDay;
    previous = date;
  }
  return ScheduleWindowPlan(
    matchCount: matchCount,
    dayCount: dayCount,
    maxPerDay: maxPerDay,
    firstDate: dates.first,
    lastDate: dates.last,
  );
}

/// Local start instants of the [matchCount] matches, in S30 match order (match `i` is the
/// `i`-th entry), strictly increasing.
///
/// Closed window: match `i` goes to playing day `(i * D) ~/ M` (D playing days, M matches), so
/// matches spread evenly. Open window: match `i` goes to the `i`-th playing day from
/// [ScheduleWindow.startDay], one match per day.
///
/// Throws [StateError] when [validateScheduleWindow] returns an error, and [ArgumentError] when
/// [matchCount] is less than 1.
List<DateTime> assignMatchDates(int matchCount, ScheduleWindow window) {
  final error = validateScheduleWindow(matchCount, window);
  if (error != null) {
    throw StateError('Schedule window cannot hold the matches: $error');
  }
  final firstMinutes = window.firstMatchHour * 60 + window.firstMatchMinute;
  final dates = <DateTime>[];
  if (window.endDay == null) {
    for (final day in _candidateDays(window).take(matchCount)) {
      dates.add(_at(day, firstMinutes));
    }
    return dates;
  }
  final days = _candidateDays(window).toList();
  final candidates = days.length;
  var dayIndex = -1;
  var k = 0;
  for (var i = 0; i < matchCount; i++) {
    final index = i * candidates ~/ matchCount;
    if (index == dayIndex) {
      k++;
    } else {
      dayIndex = index;
      k = 0;
    }
    dates.add(_at(days[index], firstMinutes + k * window.slotMinutes));
  }
  return dates;
}

/// Playing days from [ScheduleWindow.startDay] in date order, up to [ScheduleWindow.endDay]
/// (inclusive) when it is set. Open end: infinite, so callers take only what they need. Only
/// call this for a window that passed [validateScheduleWindow]; with no valid weekday it yields
/// nothing, so it can never loop forever.
///
/// Calendar steps use `DateTime(y, m, d + n)`, so DST changes do not shift the day.
Iterable<DateTime> _candidateDays(ScheduleWindow window) sync* {
  final playing = _playingWeekdays(window);
  if (playing.isEmpty) return;
  final start = _day(window.startDay);
  final end = window.endDay == null ? null : _day(window.endDay!);
  for (var offset = 0; ; offset++) {
    final day = DateTime(start.year, start.month, start.day + offset);
    if (end != null && day.isAfter(end)) return;
    if (playing.contains(day.weekday)) yield day;
  }
}

/// The values of [ScheduleWindow.weekdays] that are real weekdays (`DateTime.monday`..
/// `DateTime.sunday`); anything else counts as missing.
Set<int> _playingWeekdays(ScheduleWindow window) => {
  for (final day in window.weekdays)
    if (day >= DateTime.monday && day <= DateTime.sunday) day,
};

/// Matches that fit on one playing day: `(1440 - firstMatchMinutes) ~/ slotMinutes`.
int _capacityPerDay(ScheduleWindow window) {
  final firstMinutes = window.firstMatchHour * 60 + window.firstMatchMinute;
  return (_minutesPerDay - firstMinutes) ~/ window.slotMinutes;
}

/// Local start instant on [day] at [minutesOfDay] past midnight (wall-clock time).
DateTime _at(DateTime day, int minutesOfDay) => DateTime(
  day.year,
  day.month,
  day.day,
  minutesOfDay ~/ 60,
  minutesOfDay % 60,
);

/// Local midnight of the calendar day of [date]; the time part is ignored.
DateTime _day(DateTime date) => DateTime(date.year, date.month, date.day);

bool _sameDay(DateTime a, DateTime b) =>
    a.year == b.year && a.month == b.month && a.day == b.day;

/// Integer ceiling division for positive [divisor].
int _ceilDiv(int dividend, int divisor) => (dividend + divisor - 1) ~/ divisor;

void _checkMatchCount(int matchCount) {
  if (matchCount < 1) {
    throw ArgumentError.value(matchCount, 'matchCount', 'must be at least 1');
  }
}
