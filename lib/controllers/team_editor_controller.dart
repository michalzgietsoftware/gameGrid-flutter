import 'package:flutter/foundation.dart';

import '../domain/app_error.dart';
import '../domain/result.dart';
import '../domain/roster_rules.dart';
import '../domain/validators/team_validators.dart';
import '../models/team_person.dart';
import '../models/team_profile.dart';
import '../services/remote_config_service.dart';
import '../services/team_profile_service.dart';
import '../services/team_roster_service.dart';
import 'base_controller.dart';

/// Team editor page (S97): one team profile with its details and roster (players and staff).
///
/// [load] reads the team profile (found among the caller's teams: another team is NotFound), the
/// roster and the minor age threshold (`minor_age_threshold`, through [RemoteConfigService]). It shows
/// [ViewState.loading] and is the retry. Saves return the service [Result] and refresh the roster in the
/// background; a failed save leaves the lists as they were. Server conflicts are returned as
/// `Err(Conflict(kind))` so the page picks the message (`teamRosterFull`, `duplicateJerseyNumber`,
/// `duplicateCaptain`, ...). A rule the client knows is checked first by [validate] and [savePerson]
/// returns `Err(Validation)` with the failed [RosterRule] names as keys, without a call.
///
/// Input is normalised before any check or write: names are trimmed, a blank alias becomes null, and a
/// minor (checkbox or age) never sends public consent, because minors are never public (S90 D5).
class TeamEditorController extends ChangeNotifier with LoadableController {
  TeamEditorController(
    this.teamProfileId,
    this._teams,
    this._roster,
    this._config,
  );

  /// The team profile this editor works on.
  final String teamProfileId;

  final TeamProfileService _teams;
  final TeamRosterService _roster;
  final RemoteConfigService _config;

  TeamProfile? _team;
  List<TeamPerson> _people = const [];
  int _minorAgeThreshold = RemoteConfigKeys.minorAgeThresholdDefault;
  AppError? _refreshError;

  /// The team profile, or null while loading or after a failed load.
  TeamProfile? get team => _team;

  /// Players (the roster people with the `player` role), in the service order.
  List<TeamPerson> get players => List.unmodifiable(
    _people.where((p) => p.roles.contains(TeamRole.player)),
  );

  /// Staff: the roster people with at least one staff role ([TeamRole.isStaff]), in the service order.
  /// A player with a staff role is also in [players].
  List<TeamPerson> get staff => List.unmodifiable(
    _people.where((p) => p.roles.any((role) => role.isStaff)),
  );

  /// Age below which a person counts as a minor (`minor_age_threshold`). Seeded default before [load].
  int get minorAgeThreshold => _minorAgeThreshold;

  /// The error of the last background refresh that failed, or null. The lists stay on screen.
  AppError? get refreshError => _refreshError;

  /// First fetch, or retry after an error. Shows [ViewState.loading].
  Future<void> load() => run(() async {
    _minorAgeThreshold = await _config.getInt(
      RemoteConfigKeys.minorAgeThreshold,
      fallback: RemoteConfigKeys.minorAgeThresholdDefault,
    );
    final teamResult = await _fetchTeam();
    if (teamResult is Err<void>) return teamResult;
    return _fetchPeople();
  });

  /// True when the form input counts as a minor: the checkbox, or a birth year whose age is at or below
  /// [minorAgeThreshold] at [currentYear]. The page disables the consent checkbox for a minor.
  bool isMinorFor(TeamPersonInput input, {required int currentYear}) => isMinor(
    _draft(_normalise(input), null),
    threshold: _minorAgeThreshold,
    currentYear: currentYear,
  );

  /// Saves the details. A null argument keeps the field; a blank [city] or [description] (after
  /// trimming) clears it. The name is checked with `validateTeamName` first (no call when invalid).
  Future<Result<TeamProfile>> saveDetails({
    String? name,
    String? city,
    String? description,
  }) async {
    final trimmedName = name?.trim();
    if (trimmedName != null) {
      final nameError = validateTeamName(trimmedName);
      if (nameError != null) {
        return Err(Validation({'name': nameError.name}, null));
      }
    }
    final cityText = city?.trim();
    final descriptionText = description?.trim();
    final result = await _teams.update(
      teamProfileId,
      name: trimmedName,
      city: _nonBlank(cityText),
      description: _nonBlank(descriptionText),
      clearCity: cityText != null && cityText.isEmpty,
      clearDescription: descriptionText != null && descriptionText.isEmpty,
    );
    if (result is Ok<TeamProfile>) {
      _team = result.value;
      notifyListeners();
    }
    return result;
  }

  /// The rules [input] breaks, checked against the loaded roster. [editingId] is the person being
  /// edited (left out of the uniqueness checks), or null for a new person.
  RosterValidation validate(TeamPersonInput input, {String? editingId}) {
    final clean = _normalise(input);
    final others = _people.where((p) => p.id != editingId).toList();
    return validatePerson(_draft(clean, editingId), others);
  }

  /// Adds a person ([editingId] null) or saves the edited one. The input is checked with [validate]
  /// first; a broken input returns `Err(Validation)` with the rule names and makes no call.
  ///
  /// An edit reads the roster again and passes that fresh row to the roster service, because the
  /// service needs the stored consent to send consent only when it changes. A person that is not in
  /// the team any more is `Err(NotFound)`. Server conflicts (`teamRosterFull`, `duplicateJerseyNumber`,
  /// `duplicateCaptain`) are returned unchanged.
  Future<Result<TeamPerson>> savePerson(
    TeamPersonInput input, {
    String? editingId,
  }) async {
    final clean = _normalise(input);
    final validation = validate(clean, editingId: editingId);
    if (!validation.isValid) {
      return Err(
        Validation({
          for (final rule in validation.violations) rule.name: rule.name,
        }, null),
      );
    }
    if (editingId == null) {
      final added = await _roster.add(teamProfileId, clean);
      if (added is Ok<TeamPerson>) await _refreshPeople();
      return added;
    }
    final fresh = await _roster.list(teamProfileId);
    switch (fresh) {
      case Err<List<TeamPerson>>(:final error):
        return Err(error);
      case Ok<List<TeamPerson>>(:final value):
        final matches = value.where((p) => p.id == editingId).toList();
        if (matches.isEmpty) return const Err(NotFound());
        final result = await _roster.update(matches.single, clean);
        if (result is Ok<TeamPerson>) await _refreshPeople();
        return result;
    }
  }

  /// Reloads the roster in the background, for changes made outside the editor's own saves (S109: a
  /// statistician link). Never enters [ViewState.loading].
  Future<void> refreshRoster() => _refreshPeople();

  /// Hard-deletes a person (GDPR erasure), then refreshes the roster. The page asks for confirmation.
  Future<Result<void>> deletePerson(String personId) async {
    final result = await _roster.delete(personId);
    if (result is Ok<void>) await _refreshPeople();
    return result;
  }

  Future<Result<void>> _fetchTeam() async {
    final result = await _teams.myTeams();
    switch (result) {
      case Err<List<TeamProfile>>(:final error):
        _team = null;
        return Err<void>(error);
      case Ok<List<TeamProfile>>(:final value):
        final matches = value.where((t) => t.id == teamProfileId).toList();
        if (matches.isEmpty) {
          _team = null;
          return const Err<void>(NotFound());
        }
        _team = matches.single;
        return const Ok<void>(null);
    }
  }

  Future<Result<void>> _fetchPeople() async {
    final result = await _roster.list(teamProfileId);
    switch (result) {
      case Err<List<TeamPerson>>(:final error):
        return Err<void>(error);
      case Ok<List<TeamPerson>>(:final value):
        _people = value;
        _refreshError = null;
        return const Ok<void>(null);
    }
  }

  /// Background roster refresh after a write. Never enters [ViewState.loading].
  Future<void> _refreshPeople() async {
    final result = await _roster.list(teamProfileId);
    switch (result) {
      case Ok<List<TeamPerson>>(:final value):
        _people = value;
        _refreshError = null;
      case Err<List<TeamPerson>>(:final error):
        _refreshError = error;
    }
    notifyListeners();
  }

  /// The input with names trimmed, a blank alias as null, and no public consent for a minor
  /// (checkbox or age). The age rule needs the current year, so it is applied with [DateTime.now].
  TeamPersonInput _normalise(TeamPersonInput input) {
    final alias = _nonBlank(input.alias?.trim());
    final checkboxMinor = input.isMinor;
    final ageMinor = isMinor(
      _draft(
        TeamPersonInput(
          firstName: input.firstName.trim(),
          lastName: input.lastName.trim(),
          birthYear: input.birthYear,
          isMinor: checkboxMinor,
        ),
        null,
      ),
      threshold: _minorAgeThreshold,
      currentYear: DateTime.now().year,
    );
    final minor = checkboxMinor || ageMinor;
    final consent = input.publicConsent && !minor;
    return TeamPersonInput(
      firstName: input.firstName.trim(),
      lastName: input.lastName.trim(),
      alias: alias,
      heightCm: input.heightCm,
      gender: input.gender,
      birthYear: input.birthYear,
      isMinor: checkboxMinor,
      roles: input.roles,
      jerseyNumber: input.jerseyNumber,
      position: input.position,
      publicConsent: consent,
      consentTextVersion: consent ? input.consentTextVersion : null,
    );
  }

  /// A draft row for the roster rules. Only the null pattern of the consent fields matters to
  /// [validatePerson]; the time is the moment of the check.
  TeamPerson _draft(TeamPersonInput input, String? editingId) => TeamPerson(
    id: editingId ?? '',
    teamProfileId: teamProfileId,
    firstName: input.firstName,
    lastName: input.lastName,
    alias: input.alias,
    heightCm: input.heightCm,
    gender: input.gender,
    birthYear: input.birthYear,
    isMinor: input.isMinor,
    roles: input.roles,
    jerseyNumber: input.jerseyNumber,
    position: input.position,
    publicConsentAt: input.publicConsent ? DateTime.now().toUtc() : null,
    consentTextVersion: input.publicConsent ? input.consentTextVersion : null,
  );

  static String? _nonBlank(String? value) =>
      value == null || value.isEmpty ? null : value;
}
