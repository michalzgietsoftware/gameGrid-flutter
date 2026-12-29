import 'package:flutter/foundation.dart';

import '../domain/app_error.dart';
import '../domain/result.dart';
import '../models/account_role.dart';
import '../models/league_summary.dart';
import '../models/match_referee.dart';
import '../models/my_referee_assignment.dart';
import '../models/staff_link.dart';
import '../models/team_profile.dart';
import '../services/league_service.dart';
import '../services/match_referee_service.dart';
import '../services/team_profile_service.dart';
import '../services/team_roster_service.dart';
import 'account_roles_controller.dart';
import 'base_controller.dart';

/// The sections of the dashboard, in display order (S139, S141). [notifications] (S141) is read by
/// NotificationsController and shown by the page only while something waits; this controller never
/// reads or shows it. A new section goes at the top of the enum.
enum DashboardSection { notifications, teams, leagues, refereeing, statistics }

/// Dashboard sections (S139): which sections show, from the account roles and each section's data.
///
/// Each section loads on its own: [load] reads all four in parallel, [retry] reads one again, and a
/// failed read sets that section's [errorOf] and keeps its data. A section with an error stays visible
/// (with its error and Retry), the others render. [visible] is in the fixed [DashboardSection] order.
/// A held role unlocks its section (an empty section then shows its empty state). The teams and leagues
/// sections also show with content and no role; a section with neither is left out.
/// [noRoles] is true once every section has answered and none is visible.
///
/// The leagues section only decides its visibility here (the league list itself is the dashboard
/// league controller's). [respond] answers a pending referee assignment and reads the list again.
/// [refreshSection] reads one section again without its loading state (the page calls it after an answer
/// in the Notifications section).
class DashboardSectionsController extends ChangeNotifier
    with LoadableController {
  DashboardSectionsController(
    this._roles,
    this._teams,
    this._leagues,
    this._referees,
    this._roster,
  );

  final AccountRolesController _roles;
  final TeamProfileService _teams;
  final LeagueService _leagues;
  final MatchRefereeService _referees;
  final TeamRosterService _roster;

  /// The sections this controller reads (all but notifications).
  static const List<DashboardSection> dataSections = [
    DashboardSection.teams,
    DashboardSection.leagues,
    DashboardSection.refereeing,
    DashboardSection.statistics,
  ];

  /// The summaries show at most this many rows; the full pages show the rest.
  static const int teamsPreviewLimit = 6;
  static const int assignmentsPreviewLimit = 5;

  List<TeamProfile> _teamList = const [];
  int _leagueCount = 0;
  List<MyRefereeAssignment> _assignments = const [];
  List<StaffLink> _links = const [];

  final Map<DashboardSection, ViewState> _states = {
    for (final section in DashboardSection.values) section: ViewState.idle,
  };
  final Map<DashboardSection, AppError?> _errors = {};

  /// Sections that answered at least once (success or error).
  final Set<DashboardSection> _settled = {};
  final Set<String> _busy = <String>{};

  /// The teams of the last successful read, ordered by name.
  List<TeamProfile> get teams => List.unmodifiable(_teamList);

  /// The first teams for the summary.
  List<TeamProfile> get teamsPreview =>
      _teamList.take(teamsPreviewLimit).toList(growable: false);

  /// Number of leagues the user is in (any status except archived).
  int get leagueCount => _leagueCount;

  /// Pending assignments first, then confirmed ones, in the order the server gives them, at most
  /// [assignmentsPreviewLimit].
  List<MyRefereeAssignment> get assignmentsPreview => [
    ..._assignments.where((a) => a.status == RefereeStatus.pending),
    ..._assignments.where((a) => a.status == RefereeStatus.confirmed),
  ].take(assignmentsPreviewLimit).toList(growable: false);

  /// The statistician links of the user (one per team).
  List<StaffLink> get statisticsLinks => List.unmodifiable(_links);

  /// The read state of [section]: loading on the first read, then ready or error.
  ViewState stateOf(DashboardSection section) => _states[section]!;

  /// The error of the last read of [section], or null. Data of the section stays in place.
  AppError? errorOf(DashboardSection section) => _errors[section];

  /// True while a referee answer for [matchId] is in flight.
  bool isBusy(String matchId) => _busy.contains(matchId);

  /// The sections to show, in display order.
  List<DashboardSection> get visible => [
    for (final section in DashboardSection.values)
      if (_isVisible(section)) section,
  ];

  /// True once every section has answered and none is visible: the page shows the no-roles state.
  bool get noRoles => _settled.length == dataSections.length && visible.isEmpty;

  /// First read of all sections. Shows [ViewState.loading] and never fails as a whole.
  Future<void> load() => run(() async {
    await Future.wait([for (final section in dataSections) _read(section)]);
    return const Ok<void>(null);
  });

  /// Reads all sections again without their loading state (pull to refresh).
  Future<void> refresh() async {
    await Future.wait([
      for (final section in dataSections) _read(section, showLoading: false),
    ]);
  }

  /// Reads one section again (its Retry).
  Future<void> retry(DashboardSection section) => _read(section);

  /// Reads one section again without its loading state: after an answer in another section (S141).
  Future<void> refreshSection(DashboardSection section) =>
      _read(section, showLoading: false);

  /// Accepts ([accept] true) or declines a pending assignment of [matchId]. A second answer for the same
  /// match while one is in flight returns `Conflict(businessRuleViolation)` without a call.
  Future<Result<void>> respond(String matchId, {required bool accept}) async {
    if (_busy.contains(matchId)) {
      return const Err(Conflict(ConflictKind.businessRuleViolation));
    }
    _busy.add(matchId);
    notifyListeners();
    final result = await _referees.respond(matchId, accept: accept);
    _busy.remove(matchId);
    if (result is Ok<void>) {
      await _read(DashboardSection.refereeing, showLoading: false);
    } else {
      notifyListeners();
    }
    return result;
  }

  /// A held role unlocks its section (referee, statistician, team owner, organizer). Without the role,
  /// data unlocks the teams and leagues sections only: the referee and statistician sections need the
  /// role. A failed read keeps its section visible with the error.
  bool _isVisible(DashboardSection section) {
    if (_errors[section] != null) return true;
    return switch (section) {
      // The page decides on its own (pending items), never this controller.
      DashboardSection.notifications => false,
      DashboardSection.teams =>
        _roles.has(AccountRole.teamOwner) || _teamList.isNotEmpty,
      DashboardSection.leagues =>
        _roles.has(AccountRole.organizer) || _leagueCount > 0,
      DashboardSection.refereeing => _roles.has(AccountRole.referee),
      DashboardSection.statistics => _roles.has(AccountRole.statistician),
    };
  }

  Future<void> _read(
    DashboardSection section, {
    bool showLoading = true,
  }) async {
    if (showLoading) _setState(section, ViewState.loading, null);
    final error = await _fetch(section);
    _settled.add(section);
    _setState(
      section,
      error == null ? ViewState.ready : ViewState.error,
      error,
    );
  }

  /// Reads one section into its data field; returns the error of a failed read, or null.
  Future<AppError?> _fetch(DashboardSection section) async {
    switch (section) {
      case DashboardSection.teams:
        final result = await _teams.myTeams();
        if (result case Ok<List<TeamProfile>>(:final value)) _teamList = value;
        return _errorOf(result);
      case DashboardSection.leagues:
        final result = await _leagues.listMine();
        if (result case Ok<GroupedLeagues>(:final value)) {
          _leagueCount =
              value.planned.length +
              value.started.length +
              value.finished.length;
        }
        return _errorOf(result);
      case DashboardSection.refereeing:
        final result = await _referees.myAssignments();
        if (result case Ok<List<MyRefereeAssignment>>(:final value)) {
          _assignments = value;
        }
        return _errorOf(result);
      case DashboardSection.statistics:
        final result = await _roster.myStaffLinks();
        if (result case Ok<List<StaffLink>>(:final value)) _links = value;
        return _errorOf(result);
      // Read by NotificationsController (S141); no read here.
      case DashboardSection.notifications:
        return null;
    }
  }

  void _setState(DashboardSection section, ViewState state, AppError? error) {
    _states[section] = state;
    _errors[section] = error;
    notifyListeners();
  }

  static AppError? _errorOf<T>(Result<T> result) => switch (result) {
    Err<T>(:final error) => error,
    Ok<T>() => null,
  };
}
