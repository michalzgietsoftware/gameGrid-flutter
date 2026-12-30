import 'package:flutter/foundation.dart';

import '../domain/app_error.dart';
import '../domain/result.dart';
import '../domain/validators/league_validators.dart';
import '../models/league.dart';
import '../services/league_service.dart';
import 'account_roles_controller.dart';

/// State and submit of the create league form (S20, DLG-CREATE-LEAGUE). Pages forward the field
/// values and show the errors; no logic in views.
///
/// One controller per opening of the form: the dialog creates it and disposes it on close, so
/// the form starts empty every time. [_clock] supplies "now" (default start date and validation).
///
/// With [accountRoles] (S138) a create refused with `Conflict(accountRoleRequired)` reads the account
/// roles again, so the dashboard's create action follows the refusal.
class CreateLeagueController extends ChangeNotifier {
  CreateLeagueController(this._leagues, this._clock, {this.accountRoles})
    : _startDate = _dayOf(_clock());

  final LeagueService _leagues;
  final DateTime Function() _clock;

  /// The account roles of the signed-in user (S138), or null when the form does not check them.
  final AccountRolesController? accountRoles;

  DateTime _startDate;
  bool _isPublic = false;
  CreateLeagueErrors _errors = const CreateLeagueErrors();
  AppError? _bannerError;
  bool _submitting = false;
  bool _disposed = false;

  /// Field errors of the last submit. Empty before the first submit.
  CreateLeagueErrors get fieldErrors => _errors;

  /// The failure of the last submit, or null. The page maps it to localised text.
  AppError? get bannerError => _bannerError;

  bool get isSubmitting => _submitting;

  /// The chosen calendar day (time is always midnight; the 18:00 is added on submit).
  DateTime get startDate => _startDate;

  bool get isPublic => _isPublic;

  /// Sets the chosen day. Only its calendar day is kept. Clears the start date error (S164).
  void setStartDate(DateTime day) {
    _startDate = _dayOf(day);
    _errors = CreateLeagueErrors(
      name: _errors.name,
      seasonName: _errors.seasonName,
    );
    _notify();
  }

  /// The name changed: its error clears, the other fields keep theirs until the next submit (S164).
  void nameChanged() {
    if (_errors.name == null) return;
    _errors = CreateLeagueErrors(
      seasonName: _errors.seasonName,
      startDate: _errors.startDate,
    );
    _notify();
  }

  /// The season changed: its error clears, the other fields keep theirs until the next submit (S164).
  void seasonChanged() {
    if (_errors.seasonName == null) return;
    _errors = CreateLeagueErrors(
      name: _errors.name,
      startDate: _errors.startDate,
    );
    _notify();
  }

  void setPublic(bool value) {
    _isPublic = value;
    _notify();
  }

  /// Validates, then creates the league. Invalid input sets [fieldErrors] and makes no service
  /// call. A call while a submit is in flight changes nothing and returns null.
  ///
  /// Returns the created league, or null when the form is invalid or the service failed (then
  /// [bannerError] is set).
  Future<League?> submit({required String name, required String season}) async {
    if (_submitting) return null;
    final trimmedName = name.trim();
    final trimmedSeason = season.trim();
    _bannerError = null;
    _errors = LeagueValidators.createLeague(
      CreateLeagueDraft(
        // The raw name: the validator refuses control characters before it trims.
        name: name,
        seasonName: trimmedSeason,
        startDate: _startDate,
      ),
      now: _clock(),
    );
    if (!_errors.isValid) {
      _notify();
      return null;
    }

    _submitting = true;
    _notify();
    final result = await _leagues.create(
      CreateLeagueInput(
        name: trimmedName,
        seasonName: trimmedSeason,
        startDate: LeagueValidators.leagueStartInstant(_startDate),
        isPublic: _isPublic,
      ),
    );
    _submitting = false;

    switch (result) {
      case Ok<League>(:final value):
        _notify();
        return value;
      case Err<League>(:final error):
        _bannerError = error;
        _notify();
        if (error case Conflict(kind: ConflictKind.accountRoleRequired)) {
          await accountRoles?.refresh();
        }
        return null;
    }
  }

  /// Clears the fields back to their defaults (today, private) and drops all errors.
  void reset() {
    _startDate = _dayOf(_clock());
    _isPublic = false;
    _errors = const CreateLeagueErrors();
    _bannerError = null;
    _notify();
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

DateTime _dayOf(DateTime value) => DateTime(value.year, value.month, value.day);
