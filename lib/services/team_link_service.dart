import '../domain/result.dart';
import '../models/team_link_request.dart';
import '../models/team_profile_suggestion.dart';

/// Outcome of [TeamLinkService.requestLink]: the request id and its status. [TeamLinkStatus.accepted]
/// means the entry is linked at once (the team has no manager); [TeamLinkStatus.pending] means a
/// manager has to answer first (S90 D2).
class TeamLinkResult {
  const TeamLinkResult({required this.requestId, required this.status});

  final String requestId;
  final TeamLinkStatus status;

  /// True when the entry is linked already (no manager to wait for).
  bool get isLinked => status == TeamLinkStatus.accepted;

  @override
  bool operator ==(Object other) =>
      other is TeamLinkResult &&
      other.requestId == requestId &&
      other.status == status;

  @override
  int get hashCode => Object.hash(requestId, status);

  @override
  String toString() => 'TeamLinkResult($requestId, ${status.wire})';
}

/// Team links between league entries and team profiles (S94, league side S98).
///
/// Every method returns a [Result]. The database decides every rule: the RPCs check the caller's role
/// (league owner or admin of the entry, manager of the profile) and the link state, and RLS limits what
/// the reads return. Implemented by `supabase/supabase_team_link_service.dart`; tests use
/// `test/fakes/fake_team_link_service.dart`.
abstract class TeamLinkService {
  /// Team profiles whose name matches [query], best match first, at most [limit] (1 to 20 on the server).
  /// Fewer than 3 trimmed characters give an empty list without the server deciding it (the controller
  /// does not call then).
  Future<Result<List<TeamProfileSuggestion>>> search(
    String query, {
    int limit = 10,
  });

  /// Links the league entry [teamId] to [teamProfileId] (league owner or admin). A team with managers
  /// gets a pending request; a team without managers is linked at once. Refusals: `Conflict` for an
  /// entry already linked (`teamAlreadyLinked`), a pending request (`linkRequestPending`) or a profile
  /// that does not exist (`teamProfileNotFound`); `Forbidden` for a caller who is not an admin.
  Future<Result<TeamLinkResult>> requestLink({
    required String teamId,
    required String teamProfileId,
  });

  /// Pending requests for the teams the signed-in user manages, newest first (the manager inbox).
  /// The league side of a request is read from the embeds; it may be null (see [TeamLinkRequest]).
  Future<Result<List<TeamLinkRequest>>> incomingRequests();

  /// Pending requests of the entries of [leagueId], newest first (the league's Teams tab, S98).
  Future<Result<List<TeamLinkRequest>>> pendingForLeague(String leagueId);

  /// Accepts (the entry is linked) or declines a pending request (manager of the profile). A request
  /// that is not pending is `Conflict(linkRequestNotPending)`.
  Future<Result<void>> respond(String requestId, {required bool accept});

  /// Cancels a pending request (league owner or admin). A request that is not pending is
  /// `Conflict(linkRequestNotPending)`.
  Future<Result<void>> revoke(String requestId);

  /// Removes the link of an entry. Allowed for the league owner or admin and for a manager of the linked
  /// profile, in every league status. An unlinked entry is `Conflict(teamNotLinked)`.
  Future<Result<void>> unlink(String teamId);
}
