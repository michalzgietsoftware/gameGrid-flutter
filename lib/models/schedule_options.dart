/// The owner's choice for one schedule generation (S84): the date range, the playing weekdays, the
/// first-match time and the minutes between matches. Not stored: it lives only in the options
/// dialog and is sent to `ScheduleService.generate`.
///
/// Only the calendar day of [startDay] and [endDay] is used. [weekdays] holds
/// `DateTime.monday`..`DateTime.sunday`. Times are device-local civil time. Immutable.
class ScheduleOptions {
  ScheduleOptions({
    required this.startDay,
    this.endDay,
    Set<int> weekdays = const {DateTime.saturday},
    this.firstMatchHour = 18,
    this.firstMatchMinute = 0,
    this.slotMinutes = 90,
  }) : weekdays = Set.unmodifiable(weekdays),
       assert(firstMatchHour >= 0 && firstMatchHour <= 23),
       assert(firstMatchMinute >= 0 && firstMatchMinute <= 59),
       assert(allowedSlotMinutes.contains(slotMinutes));

  /// The slot lengths the owner can pick (minutes between match starts). Owner decision 2026-12-08.
  static const List<int> allowedSlotMinutes = [60, 75, 90, 120];

  /// First day of the window (calendar day, local).
  final DateTime startDay;

  /// Last day of the window, inclusive. Null means an open end.
  final DateTime? endDay;

  /// Playing weekdays (`DateTime.monday`..`DateTime.sunday`), unmodifiable.
  final Set<int> weekdays;

  /// Hour of the first match of a day, 0..23.
  final int firstMatchHour;

  /// Minute of the first match of a day, 0..59.
  final int firstMatchMinute;

  /// Minutes between match starts on one day. One of [allowedSlotMinutes].
  final int slotMinutes;

  /// A copy with the given fields replaced. Pass [clearEndDay] to make the window open-ended.
  ScheduleOptions copyWith({
    DateTime? startDay,
    DateTime? endDay,
    bool clearEndDay = false,
    Set<int>? weekdays,
    int? firstMatchHour,
    int? firstMatchMinute,
    int? slotMinutes,
  }) => ScheduleOptions(
    startDay: startDay ?? this.startDay,
    endDay: clearEndDay ? null : (endDay ?? this.endDay),
    weekdays: weekdays ?? this.weekdays,
    firstMatchHour: firstMatchHour ?? this.firstMatchHour,
    firstMatchMinute: firstMatchMinute ?? this.firstMatchMinute,
    slotMinutes: slotMinutes ?? this.slotMinutes,
  );

  @override
  bool operator ==(Object other) =>
      other is ScheduleOptions &&
      other.startDay == startDay &&
      other.endDay == endDay &&
      other.firstMatchHour == firstMatchHour &&
      other.firstMatchMinute == firstMatchMinute &&
      other.slotMinutes == slotMinutes &&
      other.weekdays.length == weekdays.length &&
      other.weekdays.containsAll(weekdays);

  @override
  int get hashCode => Object.hash(
    startDay,
    endDay,
    Object.hashAllUnordered(weekdays),
    firstMatchHour,
    firstMatchMinute,
    slotMinutes,
  );

  @override
  String toString() =>
      'ScheduleOptions(startDay: $startDay, endDay: $endDay, weekdays: $weekdays, '
      'firstMatch: $firstMatchHour:$firstMatchMinute, slotMinutes: $slotMinutes)';
}
