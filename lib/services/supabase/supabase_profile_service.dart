import '../../domain/app_error.dart';
import '../../domain/result.dart';
import '../error_mapper.dart';
import '../profile_service.dart';
import '../supabase_provider.dart';

/// [ProfileService] on top of PostgREST (`from('profiles')`).
///
/// The caller id comes from [currentUserId]; with no user the call returns Unauthenticated without a
/// query. The update is scoped to the caller's own id, and RLS (`profiles_update`) is the boundary.
class SupabaseProfileService implements ProfileService {
  SupabaseProfileService({required this.provider, required this.currentUserId});

  final SupabaseProvider provider;

  /// The signed-in user's id, or null when there is no session (typically `AuthService.currentUser`).
  final String? Function() currentUserId;

  /// The languages the outbox has templates for (migration 20261214170000, check constraint).
  static const Set<String> _locales = {'en', 'pl'};

  @override
  Future<Result<void>> setPreferredLocale(String languageCode) async {
    final me = currentUserId();
    if (me == null) return const Err(Unauthenticated());
    if (!_locales.contains(languageCode)) {
      return const Err(Validation({'languageCode': 'unsupported'}, null));
    }
    try {
      await provider.client
          .from('profiles')
          .update({'preferred_locale': languageCode})
          .eq('id', me);
      return const Ok<void>(null);
    } catch (e, st) {
      return Err(provider.report(mapError(e, st)));
    }
  }
}
