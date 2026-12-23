import 'package:flutter/foundation.dart';

import '../domain/result.dart';
import '../models/staff_link.dart';
import '../services/team_roster_service.dart';
import 'base_controller.dart';

/// The profile's "My statistician roles" list (S109): the statistician links of the signed-in user.
///
/// [load] reads `my_staff_links` and is the retry of [ViewState.error]. [leave] removes one link and the
/// role at once (S108 `unlink_staff`), then refreshes the list. A failed leave keeps the
/// list and returns the error for the page to show.
class StatisticianRolesController extends ChangeNotifier
    with LoadableController {
  StatisticianRolesController(this._roster);

  final TeamRosterService _roster;
  List<StaffLink> _links = const [];

  /// The links, in the order the database returns them (link time).
  List<StaffLink> get links => List.unmodifiable(_links);

  /// First read, or retry after an error. Shows [ViewState.loading].
  Future<void> load() => run(() async {
    final result = await _roster.myStaffLinks();
    switch (result) {
      case Err<List<StaffLink>>(:final error):
        return Err<void>(error);
      case Ok<List<StaffLink>>(:final value):
        _links = value;
        return const Ok<void>(null);
    }
  });

  /// Leaves the role of [link]. Returns the service result; the caller shows a failure.
  Future<Result<void>> leave(StaffLink link) async {
    final result = await _roster.unlinkStaff(link.personId);
    if (result is Ok<void>) {
      // A failed refresh keeps the list as it was; the link is already gone on the server.
      final refreshed = await _roster.myStaffLinks();
      if (refreshed case Ok<List<StaffLink>>(:final value)) {
        _links = value;
        notifyListeners();
      }
    }
    return result;
  }
}
