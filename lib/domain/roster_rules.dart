import '../models/team_person.dart';

/// Pure roster rules (S96) that mirror the constraints of `team_people` (S93), so the form can show
/// the errors before the write. The database stays the boundary: a row that passes here can still be
/// refused (the unique indexes race, and enum or uuid errors cannot occur here).
///
/// Each [RosterRule] is one database constraint; the test file has one vector per rule.
enum RosterRule {
  /// First name 1 to 60 characters, last name 1 to 80, after trimming (`team_people` name checks).
  nameLength,

  /// Alias 1 to 40 characters after trimming, when set.
  aliasLength,

  /// Birth year 1900 to 2100, when set.
  birthYearRange,

  /// Height 100 to 250 cm, when set.
  heightRange,

  /// At least one role (`team_people_roles_not_empty`).
  rolesRequired,

  /// No role twice (`team_people_roles_distinct`).
  rolesDistinct,

  /// `player` if and only if jersey number and position are both set, and the two are set together
  /// (`team_people_player_fields`).
  playerFields,

  /// A captain is a player (`team_people_captain_is_player`).
  captainNeedsPlayer,

  /// Jersey number 0 to 99, when set.
  jerseyRange,

  /// Another person of the roster has the same jersey number (`team_people_jersey_unique`).
  jerseyTaken,

  /// Another person of the roster is already the captain (`team_people_one_captain`).
  captainTaken,

  /// Public consent time and consent text version are set together (`team_people_consent_fields`).
  consentFields,
}

/// The rules a person breaks. Empty [violations] means the person passes.
class RosterValidation {
  const RosterValidation(this.violations);

  final Set<RosterRule> violations;

  bool get isValid => violations.isEmpty;
}

/// Checks [p] against the roster rules. [others] are the other people of the same team (the caller
/// leaves [p] itself out, so an edit does not clash with its own row).
RosterValidation validatePerson(TeamPerson p, List<TeamPerson> others) {
  final violations = <RosterRule>{};

  final first = _sqlLength(p.firstName);
  final last = _sqlLength(p.lastName);
  if (first < 1 || first > 60 || last < 1 || last > 80) {
    violations.add(RosterRule.nameLength);
  }
  final alias = p.alias == null ? null : _sqlLength(p.alias!);
  if (alias != null && (alias < 1 || alias > 40)) {
    violations.add(RosterRule.aliasLength);
  }
  final birthYear = p.birthYear;
  if (birthYear != null && (birthYear < 1900 || birthYear > 2100)) {
    violations.add(RosterRule.birthYearRange);
  }
  final height = p.heightCm;
  if (height != null && (height < 100 || height > 250)) {
    violations.add(RosterRule.heightRange);
  }

  if (p.roles.isEmpty) violations.add(RosterRule.rolesRequired);
  if (p.roles.toSet().length != p.roles.length) {
    violations.add(RosterRule.rolesDistinct);
  }
  final isPlayer = p.roles.contains(TeamRole.player);
  final hasJersey = p.jerseyNumber != null;
  final hasPosition = p.position != null;
  if (isPlayer != (hasJersey && hasPosition) || hasJersey != hasPosition) {
    violations.add(RosterRule.playerFields);
  }
  final isCaptain = p.roles.contains(TeamRole.captain);
  if (isCaptain && !isPlayer) violations.add(RosterRule.captainNeedsPlayer);

  final jersey = p.jerseyNumber;
  if (jersey != null && (jersey < 0 || jersey > 99)) {
    violations.add(RosterRule.jerseyRange);
  }
  if (jersey != null && others.any((o) => o.jerseyNumber == jersey)) {
    violations.add(RosterRule.jerseyTaken);
  }
  if (isCaptain && others.any((o) => o.roles.contains(TeamRole.captain))) {
    violations.add(RosterRule.captainTaken);
  }

  if ((p.publicConsentAt == null) != (p.consentTextVersion == null)) {
    violations.add(RosterRule.consentFields);
  }

  return RosterValidation(violations);
}

/// Mirrors `team_person_is_minor` (S93): true when the checkbox is set, or the birth year gives an age
/// at or below [threshold] (`app_config` minor_age_threshold, default 15). [currentYear] is passed in so
/// the rule stays pure.
bool isMinor(TeamPerson p, {required int threshold, required int currentYear}) {
  if (p.isMinor) return true;
  final birthYear = p.birthYear;
  return birthYear != null && currentYear - birthYear <= threshold;
}

/// `char_length(btrim(x))` of the database: btrim removes only U+0020 at both ends, and the length counts
/// code points (runes), not UTF-16 units. Dart's `trim()` and `length` differ on both points.
int _sqlLength(String value) =>
    value.replaceAll(RegExp(r'^ +| +$'), '').runes.length;
