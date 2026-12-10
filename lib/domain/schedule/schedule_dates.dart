/// Hour (UTC) at which every scheduled match starts (legacy RULE-DATES).
const int scheduledHourUtc = 18;

/// Days between consecutive matches: one match per week (Q-04, parity).
const int daysBetweenMatches = 7;

/// Scheduled UTC instants for [matchCount] matches (legacy RULE-DATES). Match `i` is at offset
/// `7 * i` days from the base day, always 18:00 UTC. The base day is:
/// - [startDate] in the future: its UTC day;
/// - [startDate] before [now]: the next day (today allowed) with the same UTC weekday;
/// - no [startDate]: the next Saturday, 1 to 7 days ahead.
///
/// All arithmetic is on UTC calendar days, so the result does not depend on DST or the local zone.
/// Throws [ArgumentError] for a negative [matchCount]; zero gives an empty list.
List<DateTime> assignScheduledDates(
  int matchCount, {
  DateTime? startDate,
  required DateTime now,
}) {
  if (matchCount < 0) {
    throw ArgumentError.value(matchCount, 'matchCount', 'must not be negative');
  }
  final nowUtc = now.toUtc();
  final base = _baseDay(startDate?.toUtc(), nowUtc);
  return [
    for (var i = 0; i < matchCount; i++)
      DateTime.utc(
        base.year,
        base.month,
        base.day + i * daysBetweenMatches,
        scheduledHourUtc,
      ),
  ];
}

/// The UTC calendar day (at 00:00 UTC, time ignored) of the first match, before the offsets.
DateTime _baseDay(DateTime? startUtc, DateTime nowUtc) {
  final today = DateTime.utc(nowUtc.year, nowUtc.month, nowUtc.day);
  if (startUtc == null) {
    // Dart weekdays: Monday = 1 ... Saturday = 6, Sunday = 7. Saturday is 1..7 days ahead.
    final daysUntilSaturday = (DateTime.saturday - nowUtc.weekday + 7) % 7;
    return _addDays(today, daysUntilSaturday == 0 ? 7 : daysUntilSaturday);
  }
  final startDay = DateTime.utc(startUtc.year, startUtc.month, startUtc.day);
  if (!startUtc.isBefore(nowUtc)) return startDay;
  // Past start: same weekday, today allowed.
  final daysUntilSameWeekday = (startUtc.weekday - nowUtc.weekday + 7) % 7;
  return _addDays(today, daysUntilSameWeekday);
}

DateTime _addDays(DateTime day, int days) =>
    DateTime.utc(day.year, day.month, day.day + days);
