import '../../domain/app_error.dart';
import '../../domain/result.dart';
import '../../models/team_person.dart';
import '../error_mapper.dart';
import '../supabase_provider.dart';
import '../team_roster_service.dart';

/// [TeamRosterService] on top of PostgREST (`team_people`, S93).
///
/// Reads and writes name every column explicitly. A write sends only the granted columns: never
/// `id`, `public_consent_by`, `created_at` or `updated_at` (the database refuses them for clients).
/// The consent attestation is sent as a time and a text version; the trigger stamps the attester.
class SupabaseTeamRosterService implements TeamRosterService {
  SupabaseTeamRosterService({required this.provider, DateTime Function()? now})
    : _now = now ?? DateTime.now;

  final SupabaseProvider provider;
  final DateTime Function() _now;

  static const String _table = 'team_people';

  static const String _columns =
      'id,team_profile_id,first_name,last_name,alias,height_cm,gender,birth_year,'
      'is_minor,roles,jersey_number,position,public_consent_at,public_consent_by,'
      'consent_text_version,created_at,updated_at';

  @override
  Future<Result<List<TeamPerson>>> list(String teamProfileId) async {
    try {
      final rows = await provider.client
          .from(_table)
          .select(_columns)
          .eq('team_profile_id', teamProfileId)
          .order('last_name', ascending: true)
          .order('first_name', ascending: true);
      return Ok(rows.map(TeamPerson.fromJson).toList());
    } catch (e, st) {
      if (isInvalidUuid(e)) return const Err(NotFound());
      return Err(provider.report(mapError(e, st)));
    }
  }

  @override
  Future<Result<TeamPerson>> add(
    String teamProfileId,
    TeamPersonInput input,
  ) async {
    try {
      final row = await provider.client
          .from(_table)
          .insert({'team_profile_id': teamProfileId, ..._writeValues(input)})
          .select(_columns)
          .single();
      return Ok(TeamPerson.fromJson(row));
    } catch (e, st) {
      if (isInvalidUuid(e)) return const Err(NotFound());
      return Err(provider.report(mapError(e, st)));
    }
  }

  @override
  Future<Result<TeamPerson>> update(
    TeamPerson current,
    TeamPersonInput input,
  ) async {
    try {
      // single() answers PGRST116 when RLS hides the row or it is missing; mapError turns it into NotFound.
      final row = await provider.client
          .from(_table)
          .update(_writeValues(input, current: current))
          .eq('id', current.id)
          .select(_columns)
          .single();
      return Ok(TeamPerson.fromJson(row));
    } catch (e, st) {
      if (isInvalidUuid(e)) return const Err(NotFound());
      return Err(provider.report(mapError(e, st)));
    }
  }

  @override
  Future<Result<void>> delete(String personId) async {
    try {
      final rows = await provider.client
          .from(_table)
          .delete()
          .eq('id', personId)
          .select('id');
      return rows.isEmpty ? const Err(NotFound()) : const Ok<void>(null);
    } catch (e, st) {
      if (isInvalidUuid(e)) return const Err(NotFound());
      return Err(provider.report(mapError(e, st)));
    }
  }

  /// The granted columns of [input]. Consent keys follow the rule of [TeamRosterService.update]: a
  /// withdrawal sends both null; a grant or a changed version sends the server time and the version;
  /// an unchanged consent (when [current] has the same version) sends neither key. Without [current]
  /// (an add) a consent is a grant.
  Map<String, Object?> _writeValues(
    TeamPersonInput input, {
    TeamPerson? current,
  }) {
    final values = <String, Object?>{
      'first_name': input.firstName,
      'last_name': input.lastName,
      'alias': input.alias,
      'height_cm': input.heightCm,
      'gender': input.gender?.wire,
      'birth_year': input.birthYear,
      'is_minor': input.isMinor,
      'roles': [for (final role in input.roles) role.wire],
      'jersey_number': input.jerseyNumber,
      'position': input.position?.wire,
    };
    if (!input.publicConsent) {
      values['public_consent_at'] = null;
      values['consent_text_version'] = null;
    } else if (!_isUnchangedConsent(current, input)) {
      values['public_consent_at'] = _now().toUtc().toIso8601String();
      values['consent_text_version'] = input.consentTextVersion;
    }
    return values;
  }

  static bool _isUnchangedConsent(TeamPerson? current, TeamPersonInput input) =>
      current != null &&
      current.publicConsentAt != null &&
      current.consentTextVersion == input.consentTextVersion;
}
