import 'dart:async';

import 'package:game_grid/domain/app_error.dart';
import 'package:game_grid/domain/result.dart';
import 'package:game_grid/models/account_role.dart';
import 'package:game_grid/models/admin_audit_entry.dart';
import 'package:game_grid/models/admin_user.dart';
import 'package:game_grid/services/admin_service.dart';

import 'fake_supabase_helpers.dart';

/// Scriptable [AdminService] for controller and page tests (S143).
///
/// [users] and [entries] are what the server holds: [searchUsers] filters [users] by e-mail or name
/// (case-insensitive) and pages them; [auditEntries] pages [entries]. [setUserRole] changes the stored roles
/// of the user in [users] and answers the change. Set [searchError], [roleError] or [auditError] to make that
/// call fail. Every call is recorded in [recorder] (`searchUsers`: query, limit, offset; `setUserRole`: user id,
/// role, on; `auditEntries`: limit, offset; `sendPasswordReset`: user id; `changeEmail`: user id, e-mail;
/// `updateFullName`: user id, name). S144: [accountError] makes the three account actions fail; the actions
/// change [users] like the server (`changeEmail` confirms the address, `updateFullName` trims the name), and
/// [accountGate], when set, holds each of them until it completes (to look at the busy state).
class FakeAdminService implements AdminService {
  FakeAdminService({
    List<AdminUser>? users,
    List<AdminAuditEntry>? entries,
    CallRecorder? recorder,
  }) : users = users ?? [],
       entries = entries ?? [],
       recorder = recorder ?? CallRecorder();

  final CallRecorder recorder;
  List<AdminUser> users;
  List<AdminAuditEntry> entries;
  AppError? searchError;
  AppError? roleError;
  AppError? auditError;
  AppError? accountError;
  Completer<void>? accountGate;

  @override
  Future<Result<List<AdminUser>>> searchUsers(
    String query, {
    int limit = 50,
    int offset = 0,
  }) async {
    recorder.record('searchUsers', [query, limit, offset]);
    if (searchError != null) return Err(searchError!);
    final q = query.trim().toLowerCase();
    final matches =
        users
            .where(
              (u) =>
                  q.isEmpty ||
                  u.email.toLowerCase().contains(q) ||
                  (u.fullName ?? '').toLowerCase().contains(q),
            )
            .toList()
          ..sort((a, b) => a.email.compareTo(b.email));
    return Ok(matches.skip(offset).take(limit).toList());
  }

  @override
  Future<Result<RoleChange>> setUserRole(
    String userId,
    AccountRole role, {
    required bool on,
  }) async {
    recorder.record('setUserRole', [userId, role, on]);
    if (roleError != null) return Err(roleError!);
    final index = users.indexWhere((u) => u.userId == userId);
    if (index < 0) return const Err(NotFound());
    final held = users[index].roles.contains(role);
    users[index] = users[index].withRoles({
      for (final r in users[index].roles)
        if (r != role) r,
      if (on) role,
    });
    if (on == held) return const Ok(RoleChange.unchanged);
    return Ok(on ? RoleChange.granted : RoleChange.revoked);
  }

  @override
  Future<Result<List<AdminAuditEntry>>> auditEntries({
    int limit = 50,
    int offset = 0,
  }) async {
    recorder.record('auditEntries', [limit, offset]);
    if (auditError != null) return Err(auditError!);
    return Ok(entries.skip(offset).take(limit).toList());
  }

  @override
  Future<Result<void>> sendPasswordReset(String userId) async {
    recorder.record('sendPasswordReset', [userId]);
    await accountGate?.future;
    if (accountError != null) return Err(accountError!);
    if (!users.any((u) => u.userId == userId)) return const Err(NotFound());
    return const Ok<void>(null);
  }

  @override
  Future<Result<void>> changeEmail(String userId, String email) async {
    recorder.record('changeEmail', [userId, email]);
    await accountGate?.future;
    if (accountError != null) return Err(accountError!);
    final index = users.indexWhere((u) => u.userId == userId);
    if (index < 0) return const Err(NotFound());
    users[index] = users[index].withEmail(email);
    return const Ok<void>(null);
  }

  @override
  Future<Result<void>> updateFullName(String userId, String fullName) async {
    recorder.record('updateFullName', [userId, fullName]);
    await accountGate?.future;
    if (accountError != null) return Err(accountError!);
    final index = users.indexWhere((u) => u.userId == userId);
    if (index < 0) return const Err(NotFound());
    users[index] = users[index].withFullName(fullName.trim());
    return const Ok<void>(null);
  }
}
