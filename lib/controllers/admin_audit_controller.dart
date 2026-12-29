import 'package:flutter/foundation.dart';

import '../domain/app_error.dart';
import '../domain/result.dart';
import '../models/admin_audit_entry.dart';
import '../services/admin_service.dart';
import 'base_controller.dart';

/// The Activity tab of the admin panel (S143, decision 0024): the admin audit log, newest first.
///
/// [load] reads the first page (and is the retry); [loadMore] appends the next page while the last page
/// was full.
class AdminAuditController extends ChangeNotifier with LoadableController {
  AdminAuditController(this._service, {this.pageSize = 50});

  final AdminService _service;

  /// Rows per page; a page with this many rows means there may be more.
  final int pageSize;

  List<AdminAuditEntry> _entries = const [];
  bool _hasMore = false;
  bool _loadingMore = false;
  AppError? _loadMoreError;
  int _generation = 0;

  /// The entries read so far, newest first.
  List<AdminAuditEntry> get entries => List.unmodifiable(_entries);

  bool get hasMore => _hasMore;
  bool get loadingMore => _loadingMore;

  /// The error of the last [loadMore] that failed, or null. The list on screen stays.
  AppError? get loadMoreError => _loadMoreError;

  /// First read, or retry after an error. Shows [ViewState.loading].
  Future<void> load() {
    final generation = ++_generation;
    _loadingMore = false;
    _loadMoreError = null;
    return run(() async {
      final result = await _service.auditEntries(limit: pageSize);
      if (generation != _generation) return const Ok<void>(null);
      switch (result) {
        case Ok<List<AdminAuditEntry>>(:final value):
          _entries = value;
          _hasMore = value.length >= pageSize;
          return const Ok<void>(null);
        case Err<List<AdminAuditEntry>>(:final error):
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
    final result = await _service.auditEntries(
      limit: pageSize,
      offset: _entries.length,
    );
    if (generation != _generation) return;
    _loadingMore = false;
    switch (result) {
      case Ok<List<AdminAuditEntry>>(:final value):
        final known = {for (final entry in _entries) entry.id};
        _entries = [
          ..._entries,
          for (final entry in value)
            if (!known.contains(entry.id)) entry,
        ];
        _hasMore = value.length >= pageSize;
      case Err<List<AdminAuditEntry>>(:final error):
        _loadMoreError = error;
    }
    notifyListeners();
  }
}
