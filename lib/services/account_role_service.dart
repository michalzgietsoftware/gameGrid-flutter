import '../domain/result.dart';
import '../models/account_role.dart';

/// Account roles of the signed-in user (S138, on `my_account_roles` from S137).
///
/// The database answers for the caller only. Implemented by `supabase/supabase_account_role_service.dart`;
/// tests use `test/fakes/fake_account_role_service.dart`.
abstract interface class AccountRoleService {
  /// The account roles of the signed-in user; empty when none. Roles this app does not know are skipped.
  Future<Result<Set<AccountRole>>> myRoles();
}
