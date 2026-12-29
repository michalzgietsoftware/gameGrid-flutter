import '../../domain/result.dart';
import '../../models/account_role.dart';
import '../account_role_service.dart';
import '../error_mapper.dart';
import '../supabase_provider.dart';

/// [AccountRoleService] on the S137 RPC `my_account_roles`, which answers a text array for the caller.
class SupabaseAccountRoleService implements AccountRoleService {
  SupabaseAccountRoleService({required this.provider});

  final SupabaseProvider provider;

  static const String _rpc = 'my_account_roles';

  @override
  Future<Result<Set<AccountRole>>> myRoles() async {
    try {
      final data = await provider.client.rpc(_rpc);
      final roles = (data as List? ?? const [])
          .map((wire) => AccountRole.fromWire(wire as String))
          .whereType<AccountRole>()
          .toSet();
      return Ok(roles);
    } catch (e, st) {
      return Err(provider.report(mapError(e, st)));
    }
  }
}
