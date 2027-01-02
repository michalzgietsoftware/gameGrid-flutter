import 'package:game_grid/domain/app_error.dart';
import 'package:game_grid/domain/result.dart';
import 'package:game_grid/models/team.dart';
import 'package:game_grid/models/team_link_request.dart';
import 'package:game_grid/models/team_profile_suggestion.dart';
import 'package:game_grid/services/team_link_service.dart';

import 'fake_supabase_helpers.dart';
import 'fake_team_service.dart';

/// Scriptable [TeamLinkService] for controller and page tests (S98).
///
/// [suggestions] is the catalogue of [search]: a query matches the suggestions whose name contains it
/// (case-insensitive), at most `limit` of them. [searchDelays] makes the search for a query wait, so a
/// slow older response can arrive after a newer one (stale-response tests). [requests] is what the
/// inbox and [pendingForLeague] return (pending ones only). Set an `*Error` field to make that method
/// fail with the error. A successful [respond] or [revoke] removes the request from [requests], so a
/// test can assert the server state with a later read. [declined] is what [declinedForLeague] returns.
/// [addTeamWithLinkRequest] adds the entry to [teams] (a refused call adds nothing), as the S140 RPC does;
/// a revoke of an added entry removes it, and [requestLink] on a declined entry renews it. Every call is
/// recorded in [recorder].
class FakeTeamLinkService implements TeamLinkService {
  FakeTeamLinkService({
    List<TeamProfileSuggestion>? suggestions,
    List<TeamLinkRequest>? requests,
    this.teams,
    CallRecorder? recorder,
  }) : suggestions = suggestions ?? <TeamProfileSuggestion>[],
       requests = requests ?? <TeamLinkRequest>[],
       recorder = recorder ?? CallRecorder();

  final CallRecorder recorder;

  /// The team service the links apply to, or null. A linked-at-once request sets the entry's
  /// `teamProfileId` there, as the server does; a pending one adds a request to [requests].
  final FakeTeamService? teams;

  /// The profiles [search] finds.
  final List<TeamProfileSuggestion> suggestions;

  /// The requests the inbox and [pendingForLeague] return.
  final List<TeamLinkRequest> requests;

  /// The declined requests [declinedForLeague] returns (S140).
  final List<TeamLinkRequest> declined = <TeamLinkRequest>[];

  /// Extra wait before [search] answers for a query (keyed by the query as sent, untrimmed).
  final Map<String, Duration> searchDelays = {};

  /// Status of the next [requestLink] answer: pending (a manager has to answer) or accepted (linked).
  TeamLinkStatus nextLinkStatus = TeamLinkStatus.pending;

  /// The profile ids [managesTeam] answers true for (the signed-in user manages them, S165).
  final Set<String> managedProfileIds = <String>{};

  /// Extra wait before [managesTeam] answers (S165: a double tap while the check is in flight).
  Duration? managesDelay;

  AppError? searchError;
  AppError? managesError;
  AppError? requestLinkError;
  AppError? incomingError;
  AppError? pendingError;
  AppError? respondError;
  AppError? revokeError;
  AppError? unlinkError;
  AppError? addWithLinkError;
  AppError? declinedError;

  int _nextRequest = 1;
  int _nextTeam = 1;

  @override
  Future<Result<List<TeamProfileSuggestion>>> search(
    String query, {
    int limit = 10,
  }) async {
    recorder.record('search', [query, limit]);
    final delay = searchDelays[query];
    if (delay != null) await Future<void>.delayed(delay);
    if (searchError != null) return Err(searchError!);
    final needle = query.trim().toLowerCase();
    final found = suggestions
        .where((s) => s.name.toLowerCase().contains(needle))
        .take(limit)
        .toList();
    return Ok(found);
  }

  @override
  Future<Result<bool>> managesTeam(String teamProfileId) async {
    recorder.record('managesTeam', [teamProfileId]);
    final delay = managesDelay;
    if (delay != null) await Future<void>.delayed(delay);
    if (managesError != null) return Err(managesError!);
    return Ok(managedProfileIds.contains(teamProfileId));
  }

  @override
  Future<Result<TeamLinkResult>> addTeamWithLinkRequest({
    required String leagueId,
    required String name,
    required String teamProfileId,
  }) async {
    recorder.record('addTeamWithLinkRequest', [leagueId, name, teamProfileId]);
    if (addWithLinkError != null) return Err(addWithLinkError!);
    final entries = teams;
    if (entries != null &&
        entries.teams.any((t) => t.leagueId == leagueId && t.name == name)) {
      return const Err(Conflict(ConflictKind.duplicateTeamName));
    }
    final teamId = 'team-${_nextTeam++}';
    entries?.teams.add(
      Team(
        id: teamId,
        leagueId: leagueId,
        name: name,
        // The server clears the flag when the team has no manager and the request is accepted at once.
        addedForLink: nextLinkStatus != TeamLinkStatus.accepted,
      ),
    );
    return _linkRequest(teamId, teamProfileId);
  }

  @override
  Future<Result<List<TeamLinkRequest>>> declinedForLeague(
    String leagueId,
  ) async {
    recorder.record('declinedForLeague', [leagueId]);
    if (declinedError != null) return Err(declinedError!);
    return Ok(List.of(declined));
  }

  @override
  Future<Result<TeamLinkResult>> requestLink({
    required String teamId,
    required String teamProfileId,
  }) async {
    recorder.record('requestLink', [teamId, teamProfileId]);
    if (requestLinkError != null) return Err(requestLinkError!);
    final entries = teams;
    if (entries != null) {
      final declinedHere = declined.where((r) => r.teamId == teamId);
      if (declinedHere.isNotEmpty) {
        declined.removeWhere((r) => r.teamId == teamId);
        entries.markDeclined(teamId, declined: false);
      }
    }
    return _linkRequest(teamId, teamProfileId);
  }

  Result<TeamLinkResult> _linkRequest(String teamId, String teamProfileId) {
    final id = 'request-${_nextRequest++}';
    final status = nextLinkStatus;
    if (status == TeamLinkStatus.accepted) {
      teams?.linkProfile(teamId, teamProfileId);
    } else {
      requests.add(
        TeamLinkRequest(
          id: id,
          teamId: teamId,
          teamProfileId: teamProfileId,
          status: TeamLinkStatus.pending,
        ),
      );
    }
    return Ok(TeamLinkResult(requestId: id, status: status));
  }

  @override
  Future<Result<List<TeamLinkRequest>>> incomingRequests() async {
    recorder.record('incomingRequests');
    if (incomingError != null) return Err(incomingError!);
    return Ok(_pending());
  }

  @override
  Future<Result<List<TeamLinkRequest>>> pendingForLeague(
    String leagueId,
  ) async {
    recorder.record('pendingForLeague', [leagueId]);
    if (pendingError != null) return Err(pendingError!);
    return Ok(_pending());
  }

  @override
  Future<Result<void>> respond(String requestId, {required bool accept}) async {
    recorder.record('respond', [requestId, accept]);
    if (respondError != null) return Err(respondError!);
    _resolve(requestId);
    return const Ok<void>(null);
  }

  @override
  Future<Result<void>> revoke(String requestId) async {
    recorder.record('revoke', [requestId]);
    if (revokeError != null) return Err(revokeError!);
    final request = requests.where((r) => r.id == requestId).firstOrNull;
    _resolve(requestId);
    final entries = teams;
    if (request != null && entries != null) {
      final added = entries.teams.where((t) => t.id == request.teamId);
      if (added.isNotEmpty && added.single.addedForLink) {
        entries.removeTeam(request.teamId);
      }
    }
    return const Ok<void>(null);
  }

  @override
  Future<Result<void>> unlink(String teamId) async {
    recorder.record('unlink', [teamId]);
    if (unlinkError != null) return Err(unlinkError!);
    return const Ok<void>(null);
  }

  List<TeamLinkRequest> _pending() =>
      requests.where((r) => r.status == TeamLinkStatus.pending).toList();

  /// A successful respond or revoke takes the request out of [requests], as the server does, so a
  /// later inbox or league read no longer returns it.
  void _resolve(String requestId) =>
      requests.removeWhere((r) => r.id == requestId);
}
