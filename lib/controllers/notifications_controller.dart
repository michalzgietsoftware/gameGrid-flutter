import 'package:flutter/foundation.dart';

import '../domain/app_error.dart';
import '../domain/result.dart';
import '../models/account_role.dart';
import '../models/invitation_answer.dart';
import '../models/match_referee.dart';
import '../models/my_league_invitation.dart';
import '../models/my_referee_assignment.dart';
import '../models/team_link_request.dart';
import '../services/invitation_accept_service.dart';
import '../services/match_referee_service.dart';
import '../services/team_link_service.dart';
import 'account_roles_controller.dart';
import 'base_controller.dart';

/// One answer that waits for the signed-in user (S141): a league request, a referee assignment or (S142) a
/// league invitation. Sealed: a new source is one more subtype, and the dashboard section switches over
/// the subtypes.
sealed class PendingItem {
  const PendingItem();

  /// The key of the item: the request id, the match id or the invitation id.
  String get id;

  /// The sort key, newest first.
  DateTime get createdAt;
}

/// A league request for a team the user manages (S98).
final class TeamLinkItem extends PendingItem {
  const TeamLinkItem(this.request);

  final TeamLinkRequest request;

  @override
  String get id => request.id;

  /// Requests without a creation time (the row did not carry it) sort last.
  @override
  DateTime get createdAt =>
      request.createdAt ?? DateTime.fromMillisecondsSinceEpoch(0, isUtc: true);
}

/// A pending referee assignment of the user (S106). The `my_referee_assignments` read has no creation
/// time, so the match time stands in for it in the sort (see the S141 Backtrack).
final class RefereeAssignmentItem extends PendingItem {
  const RefereeAssignmentItem(this.assignment);

  final MyRefereeAssignment assignment;

  @override
  String get id => assignment.matchId;

  @override
  DateTime get createdAt => assignment.scheduledAt;
}

/// A pending league invitation of the user (S142): accepted or declined in the app, or through the e-mail
/// link as before. Its sort key is the invitation's creation time.
final class LeagueInvitationItem extends PendingItem {
  const LeagueInvitationItem(this.invitation);

  final MyLeagueInvitation invitation;

  @override
  String get id => invitation.id;

  @override
  DateTime get createdAt => invitation.createdAt;
}

/// The pending answers of the dashboard Notifications section (S141, S142): the league requests of the
/// teams the user manages, the pending league invitations of the user, and the pending referee assignments
/// (only with the referee role; without it the assignment read is not called). Each of the three sources
/// is read on its own (S171): when one fails, [error] holds its error and [items] still holds what the
/// other sources returned.
///
/// [load] is the first read and the retry (it shows [ViewState.loading]); [refresh] reads again in the
/// background. [accept] and [decline] answer one item through its service: on success the item leaves
/// [items]; a refused answer keeps it and returns the error. One answer per item is in flight at a time;
/// a second one returns `Conflict(businessRuleViolation)` without a call. The section it belongs to is
/// refreshed by the page, not here.
class NotificationsController extends ChangeNotifier with LoadableController {
  NotificationsController(
    this._links,
    this._referees,
    this._roles,
    this._invitations,
  );

  final TeamLinkService _links;
  final MatchRefereeService _referees;
  final AccountRolesController _roles;
  final InvitationAcceptService _invitations;

  List<PendingItem> _itemList = const [];

  /// True when the last read failed in any source; cleared by the next read that fully succeeds.
  bool _failed = false;

  /// Item ids with an answer in flight.
  final Set<String> _busy = {};

  /// The pending items of the last read, newest first: those of every source that answered.
  List<PendingItem> get items => List.unmodifiable(_itemList);

  /// True while an answer to the item [id] is in flight.
  bool isBusy(String id) => _busy.contains(id);

  /// True once a read answered (success or error): the page decides on the no-roles state from it.
  bool get settled => state == ViewState.ready || state == ViewState.error;

  /// The section shows when something waits for an answer or the last read failed (no empty state). It
  /// stays while a retry runs after a failure, so the Retry button does not vanish under the user.
  bool get showSection => _itemList.isNotEmpty || _failed;

  /// First read, or retry after an error. Shows [ViewState.loading].
  Future<void> load() => run(_fetch);

  /// Reads again without the loading state (pull to refresh).
  Future<void> refresh() => run(_fetch, showLoading: false);

  /// Accepts [item]: a league request links the entry, a league invitation joins the league, a referee
  /// assignment is confirmed.
  Future<Result<void>> accept(PendingItem item) => _answer(item, accept: true);

  /// Declines [item]: a league request, a league invitation or a referee assignment is declined.
  Future<Result<void>> decline(PendingItem item) =>
      _answer(item, accept: false);

  Future<Result<void>> _answer(PendingItem item, {required bool accept}) async {
    if (!_busy.add(item.id)) {
      return const Err(Conflict(ConflictKind.businessRuleViolation));
    }
    notifyListeners();
    try {
      final result = switch (item) {
        TeamLinkItem(:final request) => await _links.respond(
          request.id,
          accept: accept,
        ),
        RefereeAssignmentItem(:final assignment) => await _referees.respond(
          assignment.matchId,
          accept: accept,
        ),
        LeagueInvitationItem(:final invitation) => await _respondInvitation(
          invitation.id,
          accept: accept,
        ),
      };
      if (result is Ok<void>) {
        _itemList = _itemList
            .where((i) => i.id != item.id)
            .toList(growable: false);
      }
      return result;
    } finally {
      _busy.remove(item.id);
      notifyListeners();
    }
  }

  /// The invitation answer without its payload: the item leaves the list on success.
  Future<Result<void>> _respondInvitation(
    String invitationId, {
    required bool accept,
  }) async {
    final result = await _invitations.respond(invitationId, accept: accept);
    return switch (result) {
      Ok<InvitationAnswer>() => const Ok<void>(null),
      Err<InvitationAnswer>(:final error) => Err<void>(error),
    };
  }

  Future<Result<void>> _fetch() async {
    final result = await _read();
    _failed = result is Err<void>;
    return result;
  }

  /// Reads every source on its own: the items of a source that answered stay, the first error of a failed
  /// source is returned (so [state] is [ViewState.error] and [error] is set) next to those items.
  Future<Result<void>> _read() async {
    AppError? firstError;
    void keep(AppError error) => firstError ??= error;

    var links = const <TeamLinkRequest>[];
    switch (await _links.incomingRequests()) {
      case Ok<List<TeamLinkRequest>>(:final value):
        links = value;
      case Err<List<TeamLinkRequest>>(:final error):
        keep(error);
    }
    var assignments = const <MyRefereeAssignment>[];
    // Only the referee role reads the assignments; the database would refuse another user anyway.
    if (_roles.has(AccountRole.referee)) {
      switch (await _referees.myAssignments()) {
        case Ok<List<MyRefereeAssignment>>(:final value):
          assignments = value;
        case Err<List<MyRefereeAssignment>>(:final error):
          keep(error);
      }
    }
    var invitations = const <MyLeagueInvitation>[];
    switch (await _invitations.myInvitations()) {
      case Ok<List<MyLeagueInvitation>>(:final value):
        invitations = value;
      case Err<List<MyLeagueInvitation>>(:final error):
        keep(error);
    }
    _itemList = <PendingItem>[
      for (final request in links) TeamLinkItem(request),
      for (final invitation in invitations) LeagueInvitationItem(invitation),
      for (final assignment in assignments)
        if (assignment.status == RefereeStatus.pending)
          RefereeAssignmentItem(assignment),
    ]..sort((a, b) => b.createdAt.compareTo(a.createdAt));
    final error = firstError;
    return error == null ? const Ok<void>(null) : Err<void>(error);
  }
}
