import 'package:supabase_flutter/supabase_flutter.dart';

import '../../domain/app_error.dart';
import '../../domain/result.dart';
import '../../models/account_role.dart';
import '../../models/admin_audit_entry.dart';
import '../../models/admin_user.dart';
import '../admin_service.dart';
import '../error_mapper.dart';
import '../supabase_provider.dart';

/// [AdminService] on the S143 RPCs `admin_search_users`, `admin_set_user_role` and `admin_audit_entries`, and
/// the S144 account actions: the RPC `admin_update_full_name` and the Edge Function `admin-account`.
class SupabaseAdminService implements AdminService {
  SupabaseAdminService({required this.provider});

  final SupabaseProvider provider;

  @override
  Future<Result<List<AdminUser>>> searchUsers(
    String query, {
    int limit = 50,
    int offset = 0,
  }) async {
    try {
      final data = await provider.client.rpc(
        'admin_search_users',
        params: {'p_query': query, 'p_limit': limit, 'p_offset': offset},
      );
      return Ok([
        for (final row in data as List)
          AdminUser.fromJson(Map<String, dynamic>.from(row as Map)),
      ]);
    } catch (e, st) {
      return Err(provider.report(mapAdminRpcError(e, st)));
    }
  }

  @override
  Future<Result<RoleChange>> setUserRole(
    String userId,
    AccountRole role, {
    required bool on,
  }) async {
    try {
      final data = await provider.client.rpc(
        'admin_set_user_role',
        params: {'p_user_id': userId, 'p_role': role.wire, 'p_on': on},
      );
      return switch (data) {
        'granted' => const Ok(RoleChange.granted),
        'revoked' => const Ok(RoleChange.revoked),
        'unchanged' => const Ok(RoleChange.unchanged),
        // The user is gone (deleted since the search): a row that is not there.
        'no_user' => Err(provider.report(const NotFound())),
        _ => Err(provider.report(Unknown(data))),
      };
    } catch (e, st) {
      return Err(provider.report(mapAdminRpcError(e, st)));
    }
  }

  @override
  Future<Result<List<AdminAuditEntry>>> auditEntries({
    int limit = 50,
    int offset = 0,
  }) async {
    try {
      final data = await provider.client.rpc(
        'admin_audit_entries',
        params: {'p_limit': limit, 'p_offset': offset},
      );
      return Ok([
        for (final row in data as List)
          AdminAuditEntry.fromJson(Map<String, dynamic>.from(row as Map)),
      ]);
    } catch (e, st) {
      return Err(provider.report(mapAdminRpcError(e, st)));
    }
  }

  static const String _function = 'admin-account';

  @override
  Future<Result<void>> sendPasswordReset(String userId) =>
      _invoke({'action': 'send_password_reset', 'user_id': userId});

  @override
  Future<Result<void>> changeEmail(String userId, String email) =>
      _invoke({'action': 'change_email', 'user_id': userId, 'email': email});

  /// Calls the Edge Function; the caller's token travels with the call (`functions.invoke`). The function
  /// answers 204; `invoke` throws a [FunctionException] for every non-2xx answer, which is mapped below.
  Future<Result<void>> _invoke(Map<String, dynamic> body) async {
    try {
      await provider.client.functions.invoke(_function, body: body);
      return const Ok<void>(null);
    } on FunctionException catch (e, st) {
      return Err(provider.report(mapAdminAccountFunctionError(e, st)));
    } catch (e, st) {
      return Err(provider.report(mapError(e, st)));
    }
  }

  @override
  Future<Result<void>> updateFullName(String userId, String fullName) async {
    try {
      await provider.client.rpc(
        'admin_update_full_name',
        params: {'p_user_id': userId, 'p_full_name': fullName},
      );
      return const Ok<void>(null);
    } catch (e, st) {
      return Err(provider.report(mapAdminRpcError(e, st)));
    }
  }
}
