/// One set as typed in the result form, before validation. A null side is an empty field.
final class SetDraft {
  /// Creates a draft from scores that are already parsed; null means an empty field.
  const SetDraft({this.home, this.away});

  /// Parses both fields from the text the user typed (see [parseScore]).
  factory SetDraft.fromText({required String home, required String away}) =>
      SetDraft(home: parseScore(home), away: parseScore(away));

  /// Home team's score, or null when the field is empty or not a number.
  final int? home;

  /// Away team's score, or null when the field is empty or not a number.
  final int? away;

  /// Reads a score the way the legacy `parseInt` did: surrounding spaces are ignored and the
  /// leading integer is taken, so " 25 " is 25 and "12abc" is 12. Blank or non-numeric text is
  /// null (an empty field).
  static int? parseScore(String text) {
    final match = _leadingInteger.firstMatch(text.trim());
    return match == null ? null : int.tryParse(match.group(0)!);
  }
}

final RegExp _leadingInteger = RegExp(r'^[+-]?\d+');
