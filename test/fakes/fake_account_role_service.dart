import 'package:game_grid/domain/app_error.dart';
import 'package:game_grid/domain/result.dart';
import 'package:game_grid/models/account_role.dart';
import 'package:game_grid/services/account_role_service.dart';

import 'fake_supabase_helpers.dart';

/// Scriptable [AccountRoleService] for controller and page tests (S138).
///
/// [roles] is what [myRoles] answers for the signed-in user; the owner's grants are simulated by changing it.
/// Set [error] to make [myRoles] fail. Every call is recorded in [recorder].
class FakeAccountRoleService implements AccountRoleService {
  FakeAccountRoleService({Set<AccountRole>? roles, CallRecorder? recorder})
    : roles = roles ?? <AccountRole>{},
      recorder = recorder ?? CallRecorder();

  final CallRecorder recorder;

  /// The roles of the signed-in user.
  Set<AccountRole> roles;

  /// The error [myRoles] returns instead of the roles, or null.
  AppError? error;

  @override
  Future<Result<Set<AccountRole>>> myRoles() async {
    recorder.record('myRoles');
    if (error != null) return Err(error!);
    return Ok(Set.of(roles));
  }
}
