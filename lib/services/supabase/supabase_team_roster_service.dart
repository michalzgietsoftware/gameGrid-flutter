import '../../domain/app_error.dart';
import '../../domain/result.dart';
import '../../models/staff_link.dart';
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
      'consent_text_version,created_at,updated_at,user_id';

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
  // S108 statistician links: RPCs only. The account id, the token and the consent stay in the database
  // except for the link the caller asked for.

  @override
  Future<Result<void>> linkSelf(
    String personId,
    String declarationVersion,
  ) async {
    try {
      await provider.client.rpc(
        'link_staff_self',
        params: {
          'p_person_id': personId,
          'p_declaration_version': declarationVersion,
        },
      );
      return const Ok<void>(null);
    } catch (e, st) {
      if (isInvalidUuid(e)) return const Err(NotFound());
      return Err(provider.report(mapStaffLinkRpcError(e, st)));
    }
  }

  @override
  Future<Result<ClaimLink>> createStaffLink(String personId) async {
    try {
      final data = await provider.client.rpc(
        'create_staff_link',
        params: {'p_person_id': personId},
      );
      return Ok(ClaimLink.fromJson(_firstObject(data)));
    } catch (e, st) {
      if (isInvalidUuid(e)) return const Err(NotFound());
      return Err(provider.report(mapStaffLinkRpcError(e, st)));
    }
  }

  @override
  Future<Result<String>> claimStaffLink(
    String token,
    String declarationVersion,
  ) async {
    try {
      final data = await provider.client.rpc(
        'claim_staff_link',
        params: {'p_token': token, 'p_declaration_version': declarationVersion},
      );
      return _teamNameOf(data, 'claim_staff_link');
    } catch (e, st) {
      return Err(provider.report(mapStaffLinkRpcError(e, st)));
    }
  }

  @override
  Future<Result<String>> peekStaffLink(String token) async {
    try {
      final data = await provider.client.rpc(
        'peek_staff_link',
        params: {'p_token': token},
      );
      return _teamNameOf(data, 'peek_staff_link');
    } catch (e, st) {
      return Err(provider.report(mapStaffLinkRpcError(e, st)));
    }
  }

  /// The team name of a `{team_name}` answer, or the refusal of a `{error}` answer (the claim and the
  /// preview return both as values, so the failed attempt they record survives).
  Result<String> _teamNameOf(Object? data, String rpc) {
    final json = _firstObject(data);
    final refusal = json['error'];
    if (refusal is String) {
      final kind = staffClaimConflictFor(refusal);
      if (kind != null) return Err(provider.report(Conflict(kind)));
      return Err(provider.report(Unknown('$rpc answer with an unknown error')));
    }
    final name = json['team_name'];
    if (name is! String) {
      return Err(provider.report(Unknown('$rpc answer without team_name')));
    }
    return Ok(name);
  }

  @override
  Future<Result<void>> unlinkStaff(String personId) async {
    try {
      await provider.client.rpc(
        'unlink_staff',
        params: {'p_person_id': personId},
      );
      return const Ok<void>(null);
    } catch (e, st) {
      if (isInvalidUuid(e)) return const Err(NotFound());
      return Err(provider.report(mapStaffLinkRpcError(e, st)));
    }
  }

  @override
  Future<Result<List<StaffLink>>> myStaffLinks() async {
    try {
      final data = await provider.client.rpc('my_staff_links');
      final rows = data as List<dynamic>;
      return Ok([
        for (final row in rows)
          StaffLink.fromJson(Map<String, dynamic>.from(row as Map)),
      ]);
    } catch (e, st) {
      return Err(provider.report(mapStaffLinkRpcError(e, st)));
    }
  }

  /// The first row of a function that returns one object or a list of one (PostgREST shapes both).
  static Map<String, dynamic> _firstObject(Object? data) {
    if (data is List) return Map<String, dynamic>.from(data.first as Map);
    return Map<String, dynamic>.from(data as Map);
  }
}
