import 'package:flutter/foundation.dart';

import '../domain/app_error.dart';
import '../domain/result.dart';
import '../domain/consent_texts.dart';
import '../domain/validators/team_validators.dart';
import '../models/account_role.dart';
import '../models/team_profile.dart';
import '../services/remote_config_service.dart';
import '../services/team_profile_service.dart';
import 'account_roles_controller.dart';
import 'base_controller.dart';

/// My teams page (S97): the team profiles the signed-in user manages, the team limit and the create
/// and delete actions.
///
/// [load] reads the limit (`max_teams_per_manager`, through [RemoteConfigService], with the seeded
/// default until it answers) and the teams; it shows [ViewState.loading] and is the retry. A successful
/// create or delete refreshes the list in the background. A failed mutation returns its [Err] and
/// leaves the list as it was. A delete by a manager who is not the owner returns `Err(NotFound)`
/// (RLS hides the row); the page shows its own message for it. A create at the limit returns
/// `Err(Conflict(teamLimitReached))`, the answer of the server when the limit was lowered meanwhile.
///
/// With [accountRoles] (S138) a create refused with Forbidden, while the loaded roles lack `team_owner`,
/// returns `Err(Conflict(accountRoleRequired))` and reads the roles again. The same refusal with the role
/// held (an unconfirmed e-mail, for example) stays Forbidden.
class MyTeamsController extends ChangeNotifier with LoadableController {
  MyTeamsController(this._teams, this._config, {this.accountRoles});

  final TeamProfileService _teams;
  final RemoteConfigService _config;

  /// The account roles of the signed-in user (S138), or null when the page does not check them.
  final AccountRolesController? accountRoles;

  List<TeamProfile> _teamList = const [];
  int _limit = RemoteConfigKeys.maxTeamsPerManagerDefault;
  AppError? _refreshError;

  /// The teams of the last successful fetch, ordered by name (the service orders them).
  List<TeamProfile> get teams => List.unmodifiable(_teamList);

  /// Teams one user may manage. Before the first [load] this is the seeded default.
  int get limit => _limit;

  /// True while the user manages fewer teams than [limit]. The page disables the create button otherwise.
  bool get canCreate => _teamList.length < _limit;

  /// The error of the last background refresh that failed, or null. The list stays on screen.
  AppError? get refreshError => _refreshError;

  /// First fetch, or retry after an error. Shows [ViewState.loading].
  Future<void> load() => run(() async {
    _limit = await _config.getInt(
      RemoteConfigKeys.maxTeamsPerManager,
      fallback: RemoteConfigKeys.maxTeamsPerManagerDefault,
    );
    return _fetch();
  });

  /// Creates a team with the current [TeamDeclaration.version]; the caller becomes its owner. Blank
  /// city and description are sent as null. An invalid name returns `Validation` with no call.
  Future<Result<TeamProfile>> create({
    required String name,
    String? city,
    String? description,
  }) async {
    final trimmedName = name.trim();
    final nameError = validateTeamName(trimmedName);
    if (nameError != null) {
      return Err(Validation({'name': nameError.name}, null));
    }
    final result = await _teams.create(
      name: trimmedName,
      city: _blankToNull(city),
      description: _blankToNull(description),
      declarationVersion: TeamDeclaration.version,
    );
    if (result is Ok<TeamProfile>) await _refresh();
    return _roleRefusal(result);
  }

  /// Forbidden without the `team_owner` role is the account role refusal of the insert policy (S137).
  Future<Result<TeamProfile>> _roleRefusal(Result<TeamProfile> result) async {
    final roles = accountRoles;
    if (result case Err<TeamProfile>(:final error) when error is Forbidden) {
      if (roles != null && roles.loaded && !roles.has(AccountRole.teamOwner)) {
        await roles.refresh();
        return const Err(Conflict(ConflictKind.accountRoleRequired));
      }
    }
    return result;
  }

  /// Deletes the team with its roster, then refreshes the list. Owner only: a manager gets
  /// `Err(NotFound)`, and the list is not changed.
  Future<Result<void>> delete(String id) async {
    final result = await _teams.delete(id);
    if (result is Ok<void>) await _refresh();
    return result;
  }

  Future<Result<void>> _fetch() async {
    final result = await _teams.myTeams();
    return switch (result) {
      Ok<List<TeamProfile>>(:final value) => _apply(value),
      Err<List<TeamProfile>>(:final error) => Err<void>(error),
    };
  }

  /// Background refresh after a mutation. Never enters [ViewState.loading]; on failure the list stays
  /// and [refreshError] is set.
  Future<void> _refresh() async {
    final result = await _teams.myTeams();
    switch (result) {
      case Ok<List<TeamProfile>>(:final value):
        _apply(value);
      case Err<List<TeamProfile>>(:final error):
        _refreshError = error;
    }
    notifyListeners();
  }

  Result<void> _apply(List<TeamProfile> value) {
    _teamList = value;
    _refreshError = null;
    return const Ok<void>(null);
  }

  static String? _blankToNull(String? value) {
    final trimmed = value?.trim();
    return trimmed == null || trimmed.isEmpty ? null : trimmed;
  }
}
