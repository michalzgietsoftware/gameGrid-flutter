import '../domain/result.dart';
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
}
