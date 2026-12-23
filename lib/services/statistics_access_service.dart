import '../domain/result.dart';
import '../models/statistics_grant.dart';

/// Who reads the statistics of a team, and the grants of the signed-in user (S112 over the S110 RPCs).
///
/// Every method returns a [Result]. The RPCs check the caller: the team's managers and statisticians read
/// the list and the matches; the team's statisticians and owner grant; the grantee or the statisticians
/// and owner revoke. Implemented by `supabase/supabase_statistics_access_service.dart`; tests use
/// `test/fakes/fake_statistics_access_service.dart`.
abstract class StatisticsAccessService {
  /// The grants of the team (one row per user, match or team-wide).
  Future<Result<List<StatisticsGrant>>> list(String teamProfileId);

  /// The managers and statisticians of the team, who read without a grant (rows marked via role). A user
  /// with two roles appears once per role.
  Future<Result<List<ImplicitStatisticsReader>>> listImplicit(
    String teamProfileId,
  );

  /// Grants read access to the registered user with [email]: every match, or the one match [matchId].
  /// An unknown address is `Err(Conflict(statsUserNotFound))`; a person who already reads through a role
  /// or holds the grant is `Err(Conflict(statsAlreadyHasAccess))`.
  Future<Result<StatisticsGrant>> grant(
    String teamProfileId, {
    required String email,
    String? matchId,
  });

  /// Removes a grant (`revoke_statistics_access`).
  Future<Result<void>> revoke(String grantId);

  /// The grants of the signed-in user, with the team name and the match label.
  Future<Result<List<MyStatisticsGrant>>> myGrants();

  /// The matches of the league entries linked to the team, every status, for the one-match scope.
  Future<Result<List<StatisticsMatch>>> listMatches(String teamProfileId);
}
