import 'package:flutter/foundation.dart';

import '../domain/result.dart';
import '../models/statistics_grant.dart';
import '../services/statistics_access_service.dart';
import 'base_controller.dart';

/// The profile's "Statistics I can read" list (S112): the grants of the signed-in user.
///
/// [load] reads `my_statistics_grants` and is the retry of [ViewState.error]. [remove] revokes one of the
/// user's own grants (the grantee may revoke their own grant, S110) and drops the row on success.
class MyStatisticsGrantsController extends ChangeNotifier
    with LoadableController {
  MyStatisticsGrantsController(this._access);

  final StatisticsAccessService _access;
  List<MyStatisticsGrant> _grants = const [];

  /// The grants, in the order the database returns them (grant time).
  List<MyStatisticsGrant> get grants => List.unmodifiable(_grants);

  /// First read, or retry after an error. Shows [ViewState.loading].
  Future<void> load() => run(() async {
    final result = await _access.myGrants();
    switch (result) {
      case Err<List<MyStatisticsGrant>>(:final error):
        return Err<void>(error);
      case Ok<List<MyStatisticsGrant>>(:final value):
        _grants = value;
        return const Ok<void>(null);
    }
  });

  /// Revokes [grant]. Returns the service result; the caller shows a failure.
  Future<Result<void>> remove(MyStatisticsGrant grant) async {
    final result = await _access.revoke(grant.id);
    if (result is Ok<void>) {
      _grants = [
        for (final item in _grants)
          if (item.id != grant.id) item,
      ];
      notifyListeners();
    }
    return result;
  }
}
