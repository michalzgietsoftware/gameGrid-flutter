import 'package:flutter/foundation.dart';

import '../domain/app_error.dart';
import '../domain/result.dart';
import '../domain/validators/team_validators.dart';
import '../models/team.dart';
import 'teams_controller.dart';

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
class TeamFormController extends ChangeNotifier {
  TeamFormController(this._teams, {this.team});

  final TeamsController _teams;

  /// The team being edited, or null in create mode.
  final Team? team;

  TeamFormErrors _errors = const TeamFormErrors();
  AppError? _bannerError;
  bool _submitting = false;
  bool _disposed = false;

  bool get isEdit => team != null;

  /// Field errors of the last submit. Empty before the first submit.
  TeamFormErrors get fieldErrors => _errors;

  /// The failure of the last submit that was not a duplicate name, or null.
  AppError? get bannerError => _bannerError;

  bool get isSubmitting => _submitting;

  /// Validates and saves. Invalid input sets [fieldErrors] and makes no call. A call while a
  /// submit is in flight returns [TeamSubmitOutcome.notSent] and changes nothing.
  Future<TeamSubmitOutcome> submit({
    required String name,
    required String logoUrl,
  }) async {
    if (_submitting) return TeamSubmitOutcome.notSent;
    final trimmedName = name.trim();
    final trimmedLogo = logoUrl.trim();
    final logo = trimmedLogo.isEmpty ? null : trimmedLogo;
    _bannerError = null;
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
