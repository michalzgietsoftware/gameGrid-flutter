import 'package:flutter/foundation.dart';

import '../domain/app_error.dart';
import '../domain/result.dart';
import '../domain/validators/team_validators.dart';
import '../models/team.dart';
import '../models/team_profile_suggestion.dart';
import '../services/team_link_service.dart';
import 'teams_controller.dart';

/// Result of the link request sent after a create with a suggestion (S98). Only set when a suggestion
/// was picked; the entry exists in every case.
enum TeamLinkOutcome {
  /// The team has no manager: the entry is linked at once.
  linkedNow,

  /// The team has a manager: the request waits for an answer.
  pending,

  /// The request was refused or failed. The entry is saved without the link ([TeamFormController.linkError]).
  failed,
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
  /// [TeamFormController.bannerError].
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
/// Create mode with a [TeamProfileSuggestion] (S98): after the entry is added, [links] requests the
/// link to the suggested profile. A failed link does not fail the submit: the entry is saved and
/// [linkOutcome] is [TeamLinkOutcome.failed] with [linkError] set.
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
  AppError? _linkError;
  bool _submitting = false;
  bool _disposed = false;

  bool get isEdit => team != null;

  /// Field errors of the last submit. Empty before the first submit.
  TeamFormErrors get fieldErrors => _errors;

  /// The failure of the last submit that was not a duplicate name, or null.
  AppError? get bannerError => _bannerError;

  /// The link result of the last submit that picked a suggestion, or null.
  TeamLinkOutcome? get linkOutcome => _linkOutcome;

  /// The error of the link request when [linkOutcome] is [TeamLinkOutcome.failed], otherwise null.
  AppError? get linkError => _linkError;

  bool get isSubmitting => _submitting;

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
    _linkError = null;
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
      final result = await _teams.add(trimmedName, logo);
      if (result case Ok<Team>(:final value) when suggestion != null) {
        await _requestLink(value.id, suggestion);
      }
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

  /// Requests the link of the new entry [teamId]. Its failure is kept in [linkError], not thrown.
  /// The list and the pending requests are re-read after the request (Ok or Err), so the new entry
  /// shows its link state (pending or linked) without a reload.
  Future<void> _requestLink(
    String teamId,
    TeamProfileSuggestion suggestion,
  ) async {
    final service = links;
    if (service == null) return;
    final result = await service.requestLink(
      teamId: teamId,
      teamProfileId: suggestion.id,
    );
    await _teams.refresh();
    switch (result) {
      case Ok<TeamLinkResult>(:final value):
        _linkOutcome = value.isLinked
            ? TeamLinkOutcome.linkedNow
            : TeamLinkOutcome.pending;
      case Err<TeamLinkResult>(:final error):
        _linkOutcome = TeamLinkOutcome.failed;
        _linkError = error;
    }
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
