import 'dart:async';

import 'package:flutter/foundation.dart';

import '../domain/app_error.dart';
import '../domain/result.dart';
import '../models/account_role.dart';
import '../models/admin_user.dart';
import '../services/admin_service.dart';
import 'base_controller.dart';

/// The account actions of the admin panel (S144), each with its own busy state.
enum AdminAction { sendReset, changeEmail, updateName }

/// The Users tab of the admin panel (S143, decision 0024): search the accounts, page the result, pick one
/// and grant or revoke its account roles.
///
/// [setQuery] searches the first page after the debounce; [load] searches at once (first read and retry).
/// An older search that answers late is dropped. [loadMore] appends the next page while the last page was
/// full. [setRole] calls the service and, on success, shows the new roles in the row and in [selected]; a
/// refusal changes nothing and is returned for the page to show. The database is the boundary: every call
/// is refused unless the caller holds `platform_admin`.
///
/// S144: [sendPasswordReset], [changeEmail] and [updateFullName] act on [selected]. Each has a busy state
/// ([isActionBusy]); a second call of the same action while one is in flight is refused without a call. On success
/// the row and [selected] show the new name or e-mail; a refusal changes nothing and is returned for the dialog
/// to show.
class AdminUsersController extends ChangeNotifier with LoadableController {
  AdminUsersController(
    this._service, {
    this.debounce = const Duration(milliseconds: 300),
    this.pageSize = 50,
  });

  final AdminService _service;

  /// Quiet time after the last keystroke before [setQuery] searches.
  final Duration debounce;

  /// Rows per page; a page with this many rows means there may be more.
  final int pageSize;

  String _query = '';
  Timer? _timer;

  /// Bumped on every new search, so an answer of an older search is dropped.
  int _generation = 0;
  List<AdminUser> _users = const [];
  bool _hasMore = false;
  bool _loadingMore = false;
  AppError? _loadMoreError;
  AdminUser? _selected;
  final Set<(String, AccountRole)> _busy = {};
  final Set<(String, AdminAction)> _busyActions = {};

  /// The accounts of the pages read so far, by e-mail.
  List<AdminUser> get users => List.unmodifiable(_users);

  /// True when the last page was full, so "Load more" may bring more rows.
  bool get hasMore => _hasMore;

  /// True while [loadMore] is in flight.
  bool get loadingMore => _loadingMore;

  /// The error of the last [loadMore] that failed, or null. The list on screen stays.
  AppError? get loadMoreError => _loadMoreError;

  /// The query of the current result.
  String get query => _query;

  /// The account whose details are open, or null.
  AdminUser? get selected => _selected;

  void select(AdminUser? user) {
    _selected = user;
    notifyListeners();
  }

  /// True while a change of [role] for the selected account is in flight.
  bool isBusy(AccountRole role) {
    final id = _selected?.userId;
    return id != null && _busy.contains((id, role));
  }

  /// True while [action] for the selected account is in flight.
  bool isActionBusy(AdminAction action) {
    final id = _selected?.userId;
    return id != null && _busyActions.contains((id, action));
  }

  /// Sets the search text; searches the first page when the text has not changed for [debounce].
  void setQuery(String query) {
    if (query == _query) return;
    _query = query;
    _timer?.cancel();
    _timer = Timer(debounce, () => unawaited(load()));
  }

  /// Searches the first page of the current query at once. Shows [ViewState.loading].
  Future<void> load() {
    _timer?.cancel();
    final generation = ++_generation;
    _loadingMore = false;
    _loadMoreError = null;
    return run(() async {
      final result = await _service.searchUsers(_query.trim(), limit: pageSize);
      if (generation != _generation) return const Ok<void>(null);
      switch (result) {
        case Ok<List<AdminUser>>(:final value):
          _users = value;
          _hasMore = value.length >= pageSize;
          _selected = null;
          return const Ok<void>(null);
        case Err<List<AdminUser>>(:final error):
          return Err<void>(error);
      }
    });
  }

  /// Appends the next page. Does nothing without more rows or while a page is loading.
  Future<void> loadMore() async {
    if (!_hasMore || _loadingMore || state != ViewState.ready) return;
    final generation = _generation;
    _loadingMore = true;
    _loadMoreError = null;
    notifyListeners();
    final result = await _service.searchUsers(
      _query.trim(),
      limit: pageSize,
      offset: _users.length,
    );
    if (generation != _generation) return;
    _loadingMore = false;
    switch (result) {
      case Ok<List<AdminUser>>(:final value):
        final known = {for (final user in _users) user.userId};
        _users = [
          ..._users,
          for (final user in value)
            if (!known.contains(user.userId)) user,
        ];
        _hasMore = value.length >= pageSize;
      case Err<List<AdminUser>>(:final error):
        _loadMoreError = error;
    }
    notifyListeners();
  }

  /// Grants ([on] true) or revokes [role] for the selected account. On success the row and [selected]
  /// show the new roles. A second change of the same role while one is in flight returns
  /// `Conflict(businessRuleViolation)` without a call.
  Future<Result<RoleChange>> setRole(
    AccountRole role, {
    required bool on,
  }) async {
    final user = _selected;
    if (user == null) return const Err(NotFound());
    final key = (user.userId, role);
    if (_busy.contains(key)) {
      return const Err(Conflict(ConflictKind.businessRuleViolation));
    }
    _busy.add(key);
    notifyListeners();
    final result = await _service.setUserRole(user.userId, role, on: on);
    _busy.remove(key);
    if (result is Ok<RoleChange>) _applyRole(user.userId, role, on);
    notifyListeners();
    return result;
  }

  /// Sends the selected account a password reset link. Nothing in the row changes.
  Future<Result<void>> sendPasswordReset() => _act(
    AdminAction.sendReset,
    (user) => _service.sendPasswordReset(user.userId),
  );

  /// Changes the e-mail of the selected account (trimmed and lower-cased, as the server stores it). On success the
  /// row shows the new address as confirmed.
  Future<Result<void>> changeEmail(String email) {
    final normalised = email.trim().toLowerCase();
    return _act(
      AdminAction.changeEmail,
      (user) => _service.changeEmail(user.userId, normalised),
      onOk: (user) => user.withEmail(normalised),
    );
  }

  /// Changes the full name of the selected account (trimmed). On success the row shows the new name.
  Future<Result<void>> updateFullName(String name) {
    final trimmed = name.trim();
    return _act(
      AdminAction.updateName,
      (user) => _service.updateFullName(user.userId, trimmed),
      onOk: (user) => user.withFullName(trimmed),
    );
  }

  Future<Result<void>> _act(
    AdminAction action,
    Future<Result<void>> Function(AdminUser user) call, {
    AdminUser Function(AdminUser user)? onOk,
  }) async {
    final user = _selected;
    if (user == null) return const Err(NotFound());
    final key = (user.userId, action);
    if (_busyActions.contains(key)) {
      return const Err(Conflict(ConflictKind.businessRuleViolation));
    }
    _busyActions.add(key);
    notifyListeners();
    final result = await call(user);
    _busyActions.remove(key);
    if (result is Ok<void> && onOk != null) _replace(user.userId, onOk);
    notifyListeners();
    return result;
  }

  /// Replaces the account [userId] in the list and in [selected] with [change] applied to it.
  void _replace(String userId, AdminUser Function(AdminUser user) change) {
    _users = [
      for (final user in _users) user.userId == userId ? change(user) : user,
    ];
    final selected = _selected;
    if (selected != null && selected.userId == userId) {
      _selected = change(selected);
    }
  }

  /// Sets [role] on the account [userId] in the list and in [selected] (the stored roles now equal [on]).
  void _applyRole(String userId, AccountRole role, bool on) {
    AdminUser updated(AdminUser user) => user.withRoles({
      for (final r in user.roles)
        if (r != role) r,
      if (on) role,
    });
    _users = [
      for (final user in _users) user.userId == userId ? updated(user) : user,
    ];
    final selected = _selected;
    if (selected != null && selected.userId == userId) {
      _selected = updated(selected);
    }
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }
}
