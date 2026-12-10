/// Why a create league field is invalid. Pages map each code to localised text; the domain never
/// returns display strings.
enum LeagueFieldCode {
  /// Empty after trimming (name, season) or no date chosen (start date).
  required,

  /// Longer than [LeagueValidators.maxTextLength] characters (name, season).
  tooLong,

  /// The chosen day is before today (start date).
  startDatePast,
}

/// Input of [LeagueValidators.createLeague]. Text is validated after trimming; [startDate] is the
/// chosen calendar day (null when none was chosen). Only the day part of [startDate] is used.
class CreateLeagueDraft {
  const CreateLeagueDraft({
    required this.name,
    required this.seasonName,
    required this.startDate,
  });

  final String name;
  final String seasonName;
  final DateTime? startDate;
}

/// Field errors of a create league form. A null field means the field is valid.
class CreateLeagueErrors {
  const CreateLeagueErrors({this.name, this.seasonName, this.startDate});

  final LeagueFieldCode? name;
  final LeagueFieldCode? seasonName;
  final LeagueFieldCode? startDate;

  /// True when no field has an error.
  bool get isValid => name == null && seasonName == null && startDate == null;
}

/// Pure rules for the league forms (S20, legacy RULE-STR and RULE-START).
abstract final class LeagueValidators {
  /// Maximum length of the league name and the season name (legacy RULE-STR).
  static const int maxTextLength = 100;

  /// Hour of the scheduled start on the chosen day. The legacy UI forced 18:00 (Q-04).
  static const int startHour = 18;

  /// Validates the create league form. [now] is the current instant, injected for tests.
  ///
  /// The start date is valid when its calendar day is today or later, in the local zone.
  static CreateLeagueErrors createLeague(
    CreateLeagueDraft draft, {
    required DateTime now,
  }) {
    return CreateLeagueErrors(
      name: _text(draft.name),
      seasonName: _text(draft.seasonName),
      startDate: _startDate(draft.startDate, now),
    );
  }

  /// The instant sent as the league start: [pickedDay]'s calendar day at 18:00 local time.
  ///
  /// Only the calendar day of [pickedDay] is used. The result is a local DateTime; the service
  /// sends its UTC ISO string, so the same instant as the legacy UI (browser zone) is stored.
  static DateTime leagueStartInstant(DateTime pickedDay) =>
      DateTime(pickedDay.year, pickedDay.month, pickedDay.day, startHour);

  static LeagueFieldCode? _text(String value) {
    final trimmed = value.trim();
    if (trimmed.isEmpty) return LeagueFieldCode.required;
    return trimmed.length > maxTextLength ? LeagueFieldCode.tooLong : null;
  }

  static LeagueFieldCode? _startDate(DateTime? day, DateTime now) {
    if (day == null) return LeagueFieldCode.required;
    final chosen = DateTime(day.year, day.month, day.day);
    final today = DateTime(now.year, now.month, now.day);
    return chosen.isBefore(today) ? LeagueFieldCode.startDatePast : null;
  }
}
