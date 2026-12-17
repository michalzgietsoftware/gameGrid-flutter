import 'package:game_grid/domain/app_error.dart';
import 'package:game_grid/domain/result.dart';
import 'package:game_grid/models/team_person.dart';
import 'package:game_grid/services/team_roster_service.dart';

import 'fake_supabase_helpers.dart';

/// In-memory [TeamRosterService] with the roster cap ([cap], default 40, `Conflict(teamRosterFull)`),
/// an unknown person id is NotFound, and a write stores the editable fields only. Like the database,
/// it does not check the row rules (`roster_rules.dart` does that before the write).
///
/// Set the `*Error` fields to make a method fail with that [AppError]. Every call is recorded.
class FakeTeamRosterService implements TeamRosterService {
  FakeTeamRosterService({List<TeamPerson>? people, this.cap = 40})
    : people = people ?? <TeamPerson>[];

  final CallRecorder recorder = CallRecorder();

  /// Every person, of every team profile.
  final List<TeamPerson> people;

  /// Maximum people per team (S93).
  final int cap;

  int _nextId = 1;

  AppError? listError;
  AppError? addError;
  AppError? updateError;
  AppError? deleteError;

  @override
  Future<Result<List<TeamPerson>>> list(String teamProfileId) async {
    recorder.record('list', [teamProfileId]);
    if (listError != null) return Err(listError!);
    final rows = people.where((p) => p.teamProfileId == teamProfileId).toList()
      ..sort((a, b) {
        final byLast = a.lastName.compareTo(b.lastName);
        return byLast != 0 ? byLast : a.firstName.compareTo(b.firstName);
      });
    return Ok(rows);
  }

  @override
  Future<Result<TeamPerson>> add(
    String teamProfileId,
    TeamPersonInput input,
  ) async {
    recorder.record('add', [teamProfileId]);
    if (addError != null) return Err(addError!);
    final count = people.where((p) => p.teamProfileId == teamProfileId).length;
    if (count >= cap) return const Err(Conflict(ConflictKind.teamRosterFull));
    final person = _build(
      id: 'person-${_nextId++}',
      teamProfileId: teamProfileId,
      input: input,
    );
    people.add(person);
    return Ok(person);
  }

  @override
  Future<Result<TeamPerson>> update(
    TeamPerson current,
    TeamPersonInput input,
  ) async {
    recorder.record('update', [current.id]);
    if (updateError != null) return Err(updateError!);
    final index = people.indexWhere((p) => p.id == current.id);
    if (index == -1) return const Err(NotFound());
    final stored = people[index];
    // Unchanged consent keeps the stored attestation, as the database trigger does.
    final unchanged =
        stored.publicConsentAt != null &&
        stored.consentTextVersion == input.consentTextVersion &&
        input.publicConsent;
    final updated = _build(
      id: stored.id,
      teamProfileId: stored.teamProfileId,
      input: input,
      keptConsentAt: unchanged ? stored.publicConsentAt : null,
    );
    people[index] = updated;
    return Ok(updated);
  }

  @override
  Future<Result<void>> delete(String personId) async {
    recorder.record('delete', [personId]);
    if (deleteError != null) return Err(deleteError!);
    final index = people.indexWhere((p) => p.id == personId);
    if (index == -1) return const Err(NotFound());
    people.removeAt(index);
    return const Ok<void>(null);
  }

  /// The stored row for [input]; consent is stamped with a fixed time, as the trigger would.
  TeamPerson _build({
    required String id,
    required String teamProfileId,
    required TeamPersonInput input,
    DateTime? keptConsentAt,
  }) {
    final consent = input.publicConsent;
    return TeamPerson(
      id: id,
      teamProfileId: teamProfileId,
      firstName: input.firstName,
      lastName: input.lastName,
      alias: input.alias,
      heightCm: input.heightCm,
      gender: input.gender,
      birthYear: input.birthYear,
      isMinor: input.isMinor,
      roles: input.roles,
      jerseyNumber: input.jerseyNumber,
      position: input.position,
      publicConsentAt: !consent
          ? null
          : (keptConsentAt ?? DateTime.utc(2026, 12, 17, 9)),
      consentTextVersion: consent ? input.consentTextVersion : null,
    );
  }
}
