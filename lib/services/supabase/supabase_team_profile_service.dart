import '../../domain/app_error.dart';
import '../../domain/result.dart';
import '../../models/team_profile.dart';
import '../error_mapper.dart';
import '../supabase_provider.dart';
import '../team_profile_service.dart';

/// [TeamProfileService] on top of PostgREST (`team_profiles`, `team_managers`).
///
/// The caller id comes from [currentUserId]; with no user every method returns Unauthenticated without
/// a query. Reads embed the caller's `team_managers` row, which gives `myRole`. RLS (S92) limits every
/// call to the managers of a team, and the database triggers enforce the limit and the last owner.
class SupabaseTeamProfileService implements TeamProfileService {
  SupabaseTeamProfileService({
    required this.provider,
    required this.currentUserId,
  });

  final SupabaseProvider provider;

  /// The signed-in user's id, or null when there is no session (typically `AuthService.currentUser`).
  final String? Function() currentUserId;

  static const String _table = 'team_profiles';
  static const String _managers = 'team_managers';

  /// The columns read for a profile, plus the managers embed that carries the caller's role.
  static const String _columns =
      'id,name,city,description,logo_url,is_public,team_managers(user_id,role)';

  @override
  Future<Result<List<TeamProfile>>> myTeams() async {
    final me = currentUserId();
    if (me == null) return const Err(Unauthenticated());
    try {
      final rows = await provider.client
          .from(_table)
          .select(
            'id,name,city,description,logo_url,is_public,'
            '$_managers!inner(user_id,role)',
          )
          .eq('$_managers.user_id', me)
          .order('name', ascending: true);
      return Ok(rows.map((row) => _toProfile(row, me)).toList());
    } catch (e, st) {
      return Err(provider.report(mapError(e, st)));
    }
  }

  @override
  Future<Result<TeamProfile>> create({
    required String name,
    String? city,
    String? description,
    required String declarationVersion,
  }) async {
    final me = currentUserId();
    if (me == null) return const Err(Unauthenticated());
    try {
      // created_by is not sent: its column default is auth.uid(), and the insert policy checks it.
      final row = await provider.client
          .from(_table)
          .insert({
            'name': name,
            'city': city,
            'description': description,
            'declaration_version': declarationVersion,
          })
          .select(_columns)
          .single();
      return Ok(_toProfile(row, me));
    } catch (e, st) {
      return Err(provider.report(mapError(e, st)));
    }
  }

  @override
  Future<Result<TeamProfile>> update(
    String id, {
    String? name,
    String? city,
    String? description,
    bool? isPublic,
    bool clearCity = false,
    bool clearDescription = false,
  }) async {
    final me = currentUserId();
    if (me == null) return const Err(Unauthenticated());
    final hasField =
        name != null ||
        city != null ||
        description != null ||
        isPublic != null ||
        clearCity ||
        clearDescription;
    if (!hasField) return const Err(Validation({}, null));
    try {
      final values = <String, Object?>{
        'name': ?name,
        if (clearCity) 'city': null else 'city': ?city,
        if (clearDescription)
          'description': null
        else
          'description': ?description,
        'is_public': ?isPublic,
      };
      // single() answers PGRST116 when RLS hides the row or it is missing; mapError turns it into NotFound.
      final row = await provider.client
          .from(_table)
          .update(values)
          .eq('id', id)
          .select(_columns)
          .single();
      return Ok(_toProfile(row, me));
    } catch (e, st) {
      if (isInvalidUuid(e)) return const Err(NotFound());
      return Err(provider.report(mapError(e, st)));
    }
  }

  @override
  Future<Result<void>> delete(String id) async {
    if (currentUserId() == null) return const Err(Unauthenticated());
    try {
      final rows = await provider.client
          .from(_table)
          .delete()
          .eq('id', id)
          .select('id');
      return rows.isEmpty ? const Err(NotFound()) : const Ok<void>(null);
    } catch (e, st) {
      if (isInvalidUuid(e)) return const Err(NotFound());
      return Err(provider.report(mapError(e, st)));
    }
  }

  @override
  Future<Result<void>> leave(String id) async {
    final me = currentUserId();
    if (me == null) return const Err(Unauthenticated());
    try {
      // RLS (team_managers_delete_own) limits the delete to the caller's own row; the trigger refuses
      // the last owner with last_team_owner (42501), which mapError reports as Conflict(lastTeamOwner).
      final rows = await provider.client
          .from(_managers)
          .delete()
          .eq('team_profile_id', id)
          .eq('user_id', me)
          .select('team_profile_id');
      return rows.isEmpty ? const Err(NotFound()) : const Ok<void>(null);
    } catch (e, st) {
      if (isInvalidUuid(e)) return const Err(NotFound());
      return Err(provider.report(mapError(e, st)));
    }
  }
}

/// Flattens a profile row: the `team_managers` embed is replaced by the caller's own role.
TeamProfile _toProfile(Map<String, dynamic> row, String me) {
  final managers = (row['team_managers'] as List<dynamic>? ?? const [])
      .cast<Map<String, dynamic>>();
  final mine = managers.where((m) => m['user_id'] == me).toList();
  final flat = Map<String, dynamic>.from(row)..remove('team_managers');
  return TeamProfile.fromJson({
    ...flat,
    'my_role': mine.isEmpty ? null : mine.first['role'],
  });
}
