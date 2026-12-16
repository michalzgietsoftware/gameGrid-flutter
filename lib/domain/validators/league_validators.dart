/// Why a create league field is invalid. Pages map each code to localised text; the domain never
/// returns display strings.
enum LeagueFieldCode {
  /// Empty after trimming (name, season) or no date chosen (start date).
  required,

  /// Longer than [LeagueValidators.maxTextLength] characters (name, season).
  tooLong,

  /// Contains a control character, U+0000-U+001F or U+007F (name only, S126). Checked on the value
  /// before trimming, so a pasted tab at either end is refused too.
  controlCharacter,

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

  /// Control characters a league name may not hold (S126): U+0000-U+001F and U+007F. The same set
  /// as the database CHECK leagues_name_no_control_chars and the e-mail worker's text rule.
  static final RegExp controlCharacter = RegExp(r'[\u0000-\u001f\u007f]');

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
      name: _name(draft.name),
      seasonName: _text(draft.seasonName),
      startDate: startDate(draft.startDate, now: now),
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

  /// The league name: required after trimming, no control character (checked on the raw value),
  /// at most [maxTextLength] characters after trimming.
  static LeagueFieldCode? _name(String value) {
    final trimmed = value.trim();
    if (trimmed.isEmpty) return LeagueFieldCode.required;
    if (controlCharacter.hasMatch(value)) {
      return LeagueFieldCode.controlCharacter;
    }
    return trimmed.length > maxTextLength ? LeagueFieldCode.tooLong : null;
  }

  /// The start date rule (S20, S132): a day is chosen and it is today or later. Used by the create form
  /// and by the start date edit of a league (S132).
  static LeagueFieldCode? startDate(DateTime? day, {required DateTime now}) {
    if (day == null) return LeagueFieldCode.required;
    final chosen = DateTime(day.year, day.month, day.day);
    final today = DateTime(now.year, now.month, now.day);
    return chosen.isBefore(today) ? LeagueFieldCode.startDatePast : null;
  }
}
