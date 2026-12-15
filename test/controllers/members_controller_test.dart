import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:game_grid/controllers/base_controller.dart';
import 'package:game_grid/controllers/members_controller.dart';
import 'package:game_grid/domain/app_error.dart';
import 'package:game_grid/domain/result.dart';
import 'package:game_grid/models/league_member.dart';

import '../fakes/fake_league_member_service.dart';

const _league = 'l1';

LeagueMember _m(String id, LeagueRole role) =>
    LeagueMember(userId: id, role: role, fullName: id);

FakeLeagueMemberService _service({Map<String, String>? accounts}) =>
    FakeLeagueMemberService(
      membersByLeague: {
        _league: [_m('owner', LeagueRole.owner), _m('ann', LeagueRole.viewer)],
      },
      userIdsByEmail: accounts ?? {'bob@example.com': 'bob'},
    );

void main() {
  test(
    'idle before load, then load fills the members ordered as served',
    () async {
      final service = _service();
      final c = MembersController(
        service,
        _league,
        callerRole: LeagueRole.owner,
      );
      expect(c.state, ViewState.idle);
      await c.load();
      expect(c.state, ViewState.ready);
      expect(c.members.map((m) => m.userId), ['owner', 'ann']);
      expect(
        () => c.members.add(_m('x', LeagueRole.viewer)),
        throwsUnsupportedError,
      );
    },
  );

  test('load error is kept and retry loads again', () async {
    final service = _service()..listError = const NotFound();
    final c = MembersController(service, _league, callerRole: LeagueRole.owner);
    await c.load();
    expect(c.error, isA<NotFound>());
    expect(c.members, isEmpty);
    service.listError = null;
    await c.load();
    expect(c.state, ViewState.ready);
    expect(c.members, hasLength(2));
  });

  test(
    'add with an unknown address returns userNotFound and keeps the list',
    () async {
      final service = _service();
      final c = MembersController(
        service,
        _league,
        callerRole: LeagueRole.owner,
      );
      await c.load();
      final result = await c.add('nobody@example.com', LeagueRole.admin);
      expect(result, isA<Err<void>>());
      expect((result as Err).error, isA<Conflict>());
      expect(c.members, hasLength(2));
      expect(c.refreshError, isNull);
    },
  );

  test(
    'add trims the address, sends the role and reloads on success',
    () async {
      final service = _service();
      final c = MembersController(
        service,
        _league,
        callerRole: LeagueRole.owner,
      );
      await c.load();
      final result = await c.add('  Bob@Example.com ', LeagueRole.admin);
      expect(result, isA<Ok<void>>());
      expect(service.recorder.countOf('addByEmail'), 1);
      expect(c.members.map((m) => m.userId), contains('bob'));
      expect(
        c.members.firstWhere((m) => m.userId == 'bob').role,
        LeagueRole.admin,
      );
      // list was called for the load and once more for the reload
      expect(service.recorder.countOf('list'), 2);
    },
  );

  test(
    'changeRole on success reloads; the owner row refusal keeps the list',
    () async {
      final service = _service();
      final c = MembersController(
        service,
        _league,
        callerRole: LeagueRole.owner,
      );
      await c.load();

      final refused = await c.changeRole('owner', LeagueRole.admin);
      expect(
        (refused as Err).error,
        const Conflict(ConflictKind.ownerRowLocked),
      );
      expect(c.members.first.role, LeagueRole.owner);

      final ok = await c.changeRole('ann', LeagueRole.admin);
      expect(ok, isA<Ok<void>>());
      expect(
        c.members.firstWhere((m) => m.userId == 'ann').role,
        LeagueRole.admin,
      );
    },
  );

  test('remove on success drops the member', () async {
    final service = _service();
    final c = MembersController(service, _league, callerRole: LeagueRole.owner);
    await c.load();
    await c.remove('ann');
    expect(c.members.map((m) => m.userId), ['owner']);
  });

  test('a failed reload after a change keeps the list and sets refreshError', () async {
    final service = _service();
    final c = MembersController(service, _league, callerRole: LeagueRole.owner);
    await c.load();
    final gate = _FailingListAfterRemove(service);
    final c2 = MembersController(gate, _league, callerRole: LeagueRole.owner);
    await c2.load();
    await c2.remove('ann');
    // The removal went through, the reload failed: the list on screen is kept.
    expect(c2.members, hasLength(2));
    expect(c2.refreshError, isA<Unknown>());
    expect(c2.state, ViewState.ready);
  });

  test(
    'a second change for a member in flight is refused without a call',
    () async {
      final service = _SlowRoleService();
      final c = MembersController(
        service,
        _league,
        callerRole: LeagueRole.owner,
      );
      final first = c.changeRole('ann', LeagueRole.admin);
      expect(c.isBusy('ann'), isTrue);
      final second = await c.changeRole('ann', LeagueRole.viewer);
      expect(
        (second as Err).error,
        const Conflict(ConflictKind.businessRuleViolation),
      );
      expect(service.calls, 1);
      service.release();
      await first;
      expect(c.isBusy('ann'), isFalse);
    },
  );

  test('no notify after dispose', () async {
    final service = _service();
    final c = MembersController(service, _league, callerRole: LeagueRole.owner);
    c.dispose();
    await c.load();
    await c.add('bob@example.com', LeagueRole.viewer);
    // reaching here without an exception is the assertion
    expect(true, isTrue);
  });
}

/// Lets the change succeed and makes the reload fail.
class _FailingListAfterRemove extends FakeLeagueMemberService {
  _FailingListAfterRemove(FakeLeagueMemberService base)
    : super(membersByLeague: base.membersByLeague);

  bool _removed = false;

  @override
  Future<Result<List<LeagueMember>>> list(String leagueId) async {
    if (_removed) return const Err(Unknown('down'));
    return super.list(leagueId);
  }

  @override
  Future<Result<void>> remove(String leagueId, String userId) async {
    final r = await super.remove(leagueId, userId);
    _removed = true;
    return r;
  }
}

/// A changeRole that waits until [release] is called.
class _SlowRoleService extends FakeLeagueMemberService {
  _SlowRoleService()
    : super(
        membersByLeague: {
          _league: [
            _m('owner', LeagueRole.owner),
            _m('ann', LeagueRole.viewer),
          ],
        },
      );

  int calls = 0;
  final _gate = Completer<void>();

  void release() => _gate.complete();

  @override
  Future<Result<void>> changeRole(
    String leagueId,
    String userId,
    LeagueRole role,
  ) async {
    calls++;
    await _gate.future;
    return super.changeRole(leagueId, userId, role);
  }
}
