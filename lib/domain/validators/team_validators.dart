/// Why a team form field is invalid. Pages map each code to localised text; the domain never
/// returns display strings.
enum TeamFieldCode {
  /// Empty after trimming (team name).
  required,

  /// Longer than [maxTeamNameLength] characters after trimming (team name).
  tooLong,

  /// Another team of the league has the same name (team name). Set by the server's conflict, not
  /// by [validateTeamName].
  duplicate,

  /// Not an absolute http or https URL with a host (logo URL).
  invalidUrl,
}

/// Maximum length of a team name after trimming (legacy RULE-STR).
const int maxTeamNameLength = 100;

/// Validates a team name (legacy RULE-STR). The value is trimmed first; empty is [TeamFieldCode.required],
/// more than [maxTeamNameLength] characters is [TeamFieldCode.tooLong], otherwise null.
TeamFieldCode? validateTeamName(String value) {
  final trimmed = value.trim();
  if (trimmed.isEmpty) return TeamFieldCode.required;
  return trimmed.length > maxTeamNameLength ? TeamFieldCode.tooLong : null;
}

/// Validates an optional logo URL (legacy RULE-LOGO). Empty after trimming is valid (no logo, null).
/// Otherwise it must be an absolute http or https URI with a host, else [TeamFieldCode.invalidUrl].
TeamFieldCode? validateLogoUrl(String value) {
  final trimmed = value.trim();
  if (trimmed.isEmpty) return null;
  final uri = Uri.tryParse(trimmed);
  final valid =
      uri != null &&
      uri.isAbsolute &&
      (uri.scheme == 'http' || uri.scheme == 'https') &&
      uri.host.isNotEmpty;
  return valid ? null : TeamFieldCode.invalidUrl;
}
