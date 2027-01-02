import 'package:flutter/foundation.dart';

import '../domain/app_error.dart';
import '../domain/result.dart';
import '../domain/validators/team_validators.dart';
import '../models/team.dart';
import '../models/team_profile_suggestion.dart';
import '../services/team_link_service.dart';
import 'teams_controller.dart';

/// Result of the link request sent with a create from a suggestion (S98, S140). Only set when a suggestion
/// was picked and saved; a refused request saves nothing (the banner or the name error shows why).
enum TeamLinkOutcome {
  /// The team has no manager: the entry is linked at once.
  linkedNow,

  /// The team has a manager: the request waits for an answer.
  pending,
}

/// What a [TeamFormController.submit] call did. The page closes on [saved] and [unchanged].
enum TeamSubmitOutcome {
  /// Not sent: the input is invalid, or a submit is already in flight.
  notSent,

  /// Edit with nothing changed: no request was made.
  unchanged,

  /// The team was added or updated and the list was refreshed.
  saved,

  /// The server refused: a duplicate name sets [TeamFormController.fieldErrors], anything else sets
  /// [TeamFormController.bannerError]. With a suggestion, a refused link request saves nothing either.
  failed,
}

/// Field errors of the team form. A null field is valid. [name] can be [TeamFieldCode.duplicate].
class TeamFormErrors {
  const TeamFormErrors({this.name, this.logoUrl});

  final TeamFieldCode? name;
  final TeamFieldCode? logoUrl;

  bool get isValid => name == null && logoUrl == null;
}

/// State and submit of the create and edit team dialog (S27). One controller per opening of the
/// dialog. Create mode when [team] is null, edit mode otherwise.
///
/// Edit sends only the changed fields: a name equal to the current one is not sent, and an empty
/// logo is a clear (null) only when the team had one. Nothing changed closes without a request.
/// Writes go through [TeamsController], so the list refreshes after a save.
///
/// Create mode with a [TeamProfileSuggestion] (S98, S140): the entry and its link request are one call
/// ([TeamLinkService.addTeamWithLinkRequest]). A refused request saves nothing, so the failure is the
/// submit's failure; a saved one sets [linkOutcome].
class TeamFormController extends ChangeNotifier {
  TeamFormController(this._teams, {this.team, this.links});

  final TeamsController _teams;

  /// The link service of the suggestion path (S98), or null: a suggestion is then saved without a link.
  final TeamLinkService? links;

  /// The team being edited, or null in create mode.
  final Team? team;

  TeamFormErrors _errors = const TeamFormErrors();
  AppError? _bannerError;
  TeamLinkOutcome? _linkOutcome;
  bool _submitting = false;
  bool _disposed = false;

  bool get isEdit => team != null;

  /// Field errors of the last submit. Empty before the first submit.
  TeamFormErrors get fieldErrors => _errors;

  /// The failure of the last submit that was not a duplicate name, or null.
  AppError? get bannerError => _bannerError;

  /// The link result of the last saved submit that picked a suggestion, or null.
  TeamLinkOutcome? get linkOutcome => _linkOutcome;

  bool get isSubmitting => _submitting;

  /// Whether the signed-in user manages the team behind [suggestion] (S165): the dialog then asks before it
  /// adds the team, because the server links it at once. False without a link service and when the read
  /// fails (the server decides the link either way).
  Future<bool> managesSuggestion(TeamProfileSuggestion suggestion) async {
    final service = links;
    if (service == null || !suggestion.hasManager) return false;
    return switch (await service.managesTeam(suggestion.id)) {
      Ok<bool>(:final value) => value,
      Err<bool>() => false,
    };
  }

  /// Validates and saves. Invalid input sets [fieldErrors] and makes no call. A call while a
  /// submit is in flight returns [TeamSubmitOutcome.notSent] and changes nothing.
  ///
  /// [suggestion] applies in create mode only: after the entry is added, its link is requested.
  /// A duplicate name stops before any link request.
  Future<TeamSubmitOutcome> submit({
    required String name,
    required String logoUrl,
    TeamProfileSuggestion? suggestion,
  }) async {
    if (_submitting) return TeamSubmitOutcome.notSent;
    final trimmedName = name.trim();
    final trimmedLogo = logoUrl.trim();
    final logo = trimmedLogo.isEmpty ? null : trimmedLogo;
    _bannerError = null;
    _linkOutcome = null;
    _errors = TeamFormErrors(
      name: validateTeamName(trimmedName),
      logoUrl: validateLogoUrl(trimmedLogo),
    );
    if (!_errors.isValid) {
      _notify();
      return TeamSubmitOutcome.notSent;
    }

    final current = team;
    if (current == null) {
      _submitting = true;
      _notify();
      final service = links;
      if (suggestion != null && service != null) {
        return _addWithLink(service, trimmedName, suggestion);
      }
      final result = await _teams.add(trimmedName, logo);
      return _finish(result);
    }

    final nameChanged = trimmedName != current.name;
    final logoChanged = logo != current.logoUrl;
    if (!nameChanged && !logoChanged) {
      _notify();
      return TeamSubmitOutcome.unchanged;
    }
    _submitting = true;
    _notify();
    final result = await _teams.update(
      current,
      name: nameChanged ? trimmedName : null,
      logoUrl: logoChanged && logo != null ? logo : null,
      clearLogo: logoChanged && logo == null,
    );
    return _finish(result);
  }

  /// Adds the entry and its link request in one call (S140). A saved entry refreshes the list and the
  /// badges; a refused request saves nothing and is the submit's failure.
  Future<TeamSubmitOutcome> _addWithLink(
    TeamLinkService service,
    String name,
    TeamProfileSuggestion suggestion,
  ) async {
    final result = await service.addTeamWithLinkRequest(
      leagueId: _teams.leagueId,
      name: name,
      teamProfileId: suggestion.id,
    );
    _submitting = false;
    final outcome = switch (result) {
      Ok<TeamLinkResult>(:final value) => _linked(value),
      Err<TeamLinkResult>(:final error) => _fail(error),
    };
    if (result is Ok<TeamLinkResult>) await _teams.refresh();
    _notify();
    return outcome;
  }

  TeamSubmitOutcome _linked(TeamLinkResult value) {
    _linkOutcome = value.isLinked
        ? TeamLinkOutcome.linkedNow
        : TeamLinkOutcome.pending;
    return TeamSubmitOutcome.saved;
  }

  TeamSubmitOutcome _finish(Result<Team> result) {
    _submitting = false;
    final outcome = switch (result) {
      Ok<Team>() => TeamSubmitOutcome.saved,
      Err<Team>(:final error) => _fail(error),
    };
    _notify();
    return outcome;
  }

  TeamSubmitOutcome _fail(AppError error) {
    if (error is Conflict && error.kind == ConflictKind.duplicateTeamName) {
      _errors = TeamFormErrors(
        name: TeamFieldCode.duplicate,
        logoUrl: _errors.logoUrl,
      );
    } else {
      _bannerError = error;
    }
    return TeamSubmitOutcome.failed;
  }

  void _notify() {
    if (!_disposed) notifyListeners();
  }

  @override
  void dispose() {
    _disposed = true;
    super.dispose();
  }
}
