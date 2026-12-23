import '../domain/result.dart';
import '../models/staff_link.dart';
import '../models/team_person.dart';

/// The roster and staff of a team profile (S93): list, add, update and delete people.
///
/// Every method returns a [Result]. RLS is the boundary: only the managers of the team read and write
/// its rows. The rules of `roster_rules.dart` are not checked here; the database refuses a broken row
/// (`Unknown` for the check constraints, `Conflict` for the jersey, captain and cap errors). Implemented
/// by `supabase/supabase_team_roster_service.dart`; tests use `test/fakes/fake_team_roster_service.dart`.
abstract class TeamRosterService {
  /// The people of the team, ordered by last and first name.
  Future<Result<List<TeamPerson>>> list(String teamProfileId);

  /// Adds a person to the team. The roster cap is `Conflict(teamRosterFull)`.
  Future<Result<TeamPerson>> add(String teamProfileId, TeamPersonInput input);

  /// Replaces the editable fields of [current]. The team of a person cannot change.
  ///
  /// Consent is sent only when it changes: a new grant or a new text version stamps the time, withdrawal
  /// clears both fields, and an unchanged consent sends neither (so the database keeps the attester and
  /// the time of the first grant). [current] is the stored row the form loaded.
  Future<Result<TeamPerson>> update(TeamPerson current, TeamPersonInput input);

  /// Hard delete (GDPR erasure, S90 section 8). A person that does not exist is `NotFound`.
  Future<Result<void>> delete(String personId);

  /// The manager links their own account to a statistician entry ("This is me", S108 `link_staff_self`).
  /// [declarationVersion] is `StatisticianDeclaration.version`, the statement the account accepts.
  Future<Result<void>> linkSelf(String personId, String declarationVersion);

  /// The manager creates a single-use statistician link for the entry (S108 `create_staff_link`). Open
  /// links of the entry are revoked. The token in the result is shown once.
  Future<Result<ClaimLink>> createStaffLink(String personId);

  /// The team name of a statistician link, for the declaration, without claiming it (S109 iteration 2,
  /// `peek_staff_link`). Refusals are the same as [claimStaffLink]; a failed attempt is recorded.
  Future<Result<String>> peekStaffLink(String token);

  /// The signed-in user accepts a statistician link (S108 `claim_staff_link`) and returns the team name.
  /// An invalid, used, revoked or expired token, or the rate limit, is `Err(Conflict(claimInvalid))` or
  /// `Err(Conflict(claimRateLimited))`. [declarationVersion] is `StatisticianDeclaration.version`.
  Future<Result<String>> claimStaffLink(
    String token,
    String declarationVersion,
  );

  /// Leaves a statistician role: removes the link and the role at once (S108 `unlink_staff`). The
  /// account of the entry, or a manager of the team, may call it.
  Future<Result<void>> unlinkStaff(String personId);

  /// The statistician links of the signed-in user (S108 `my_staff_links`), one per entry.
  Future<Result<List<StaffLink>>> myStaffLinks();
}
