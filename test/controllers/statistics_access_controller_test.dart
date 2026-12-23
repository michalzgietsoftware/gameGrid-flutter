import 'package:flutter_test/flutter_test.dart';
import 'package:game_grid/controllers/base_controller.dart';
import 'package:game_grid/controllers/statistics_access_controller.dart';
import 'package:game_grid/domain/app_error.dart';
import 'package:game_grid/domain/result.dart';
import 'package:game_grid/models/statistics_grant.dart';

import '../fakes/fake_statistics_access_service.dart';
import '../helpers/app_error_matchers.dart';

const _owner = 'u-owner';
const _manager = 'u-manager';
const _stat = 'u-stat';

StatisticsGrant _grant(String id, String name, {String? matchId}) =>
    StatisticsGrant(
      id: id,
      userDisplayName: name,
      matchId: matchId,
      grantedAt: DateTime.utc(2027, 1, 2, 10),
    );

FakeStatisticsAccessService _service({
  List<StatisticsGrant>? grants,
  List<ImplicitStatisticsReader>? readers,
  List<StatisticsMatch>? matches,
  Map<String, ({String userId, String? name})>? registered,
}) => FakeStatisticsAccessService(
  grants: grants,
  implicitReaders:
      readers ??
      const [
        ImplicitStatisticsReader(
          userId: _owner,
          userDisplayName: 'Olga',
          viaRole: 'owner',
        ),
        ImplicitStatisticsReader(
          userId: _manager,
          userDisplayName: 'Max',
          viaRole: 'manager',
        ),
      ],
  matches: matches,
  registered: registered,
);

void main() {
  test(
    'load reads grants, readers and matches; labels filled from the matches',
    () async {
      final service = _service(
        grants: [
          _grant('g1', 'Ann', matchId: 'm1'),
          _grant('g2', 'Ben'),
        ],
        matches: const [
          StatisticsMatch(
            id: 'm1',
            leagueName: 'Summer',
            label: 'Aces - Wolves',
            status: 'SCHEDULED',
          ),
        ],
      );
      final controller = StatisticsAccessController('tp-1', service);

      await controller.load();

      expect(controller.state, ViewState.ready);
      expect(controller.grants.map((g) => g.matchLabel), [
        'Aces - Wolves',
        null,
      ]);
      expect(controller.implicitReaders.map((r) => r.userId), [
        _owner,
        _manager,
      ]);
      expect(controller.matches.single.label, 'Aces - Wolves');
      controller.dispose();
    },
  );

  test('a user with two roles is listed once', () async {
    final service = _service(
      readers: const [
        ImplicitStatisticsReader(
          userId: _stat,
          userDisplayName: 'Sam',
          viaRole: 'manager',
        ),
        ImplicitStatisticsReader(
          userId: _stat,
          userDisplayName: 'Sam',
          viaRole: 'statistician',
        ),
      ],
    );
    final controller = StatisticsAccessController('tp-1', service);

    await controller.load();

    expect(controller.implicitReaders, hasLength(1));
    controller.dispose();
  });

  test('canManage is true for the owner and a statistician, false for a plain manager', () async {
    for (final (me, expected) in [
      (_owner, true),
      (_stat, true),
      (_manager, false),
      (null, false),
    ]) {
      final service = _service(
        readers: const [
          ImplicitStatisticsReader(
            userId: _owner,
            userDisplayName: 'Olga',
            viaRole: 'owner',
          ),
          ImplicitStatisticsReader(
            userId: _manager,
            userDisplayName: 'Max',
            viaRole: 'manager',
          ),
          ImplicitStatisticsReader(
            userId: _stat,
            userDisplayName: 'Sam',
            viaRole: 'statistician',
          ),
        ],
      );
      final controller = StatisticsAccessController(
        'tp-1',
        service,
        currentUserId: me,
      );
      await controller.load();
      expect(controller.canManage, expected, reason: 'user $me');
      controller.dispose();
    }
  });

  test('load error is kept and load is the retry', () async {
    final service = _service()..listError = const Network();
    final controller = StatisticsAccessController('tp-1', service);

    await controller.load();
    expect(controller.state, ViewState.error);
    expect(controller.error, isA<Network>());

    service.listError = null;
    await controller.load();
    expect(controller.state, ViewState.ready);
    controller.dispose();
  });

  test('add by trimmed email appends the grant with its label', () async {
    final service = _service(
      registered: {'ann@test.io': (userId: 'u-ann', name: 'Ann')},
      matches: const [
        StatisticsMatch(
          id: 'm1',
          leagueName: 'Summer',
          label: 'Aces - Wolves',
          status: 'SCHEDULED',
        ),
      ],
    );
    final controller = StatisticsAccessController('tp-1', service);
    await controller.load();

    final result = await controller.add(email: '  ANN@test.io ', matchId: 'm1');

    expect(result, isA<Ok<void>>());
    expect(service.recorder.calls.last.args[1], 'ANN@test.io'.trim());
    expect(controller.grants.single.userDisplayName, 'Ann');
    expect(controller.grants.single.matchLabel, 'Aces - Wolves');
    controller.dispose();
  });

  test('an unknown address and an existing role keep the list', () async {
    final service = _service(registered: {});
    final controller = StatisticsAccessController('tp-1', service);
    await controller.load();

    final unknown = await controller.add(email: 'nobody@test.io');
    expect(
      (unknown as Err<void>).error,
      isConflict(ConflictKind.statsUserNotFound),
    );
    expect(controller.grants, isEmpty);

    service.registered['max@test.io'] = (userId: _manager, name: 'Max');
    final role = await controller.add(email: 'max@test.io');
    expect(
      (role as Err<void>).error,
      isConflict(ConflictKind.statsAlreadyHasAccess),
    );
    expect(controller.grants, isEmpty);
    controller.dispose();
  });

  test('remove drops the grant on success and keeps it on failure', () async {
    final service = _service(
      grants: [_grant('g1', 'Ann'), _grant('g2', 'Ben')],
    );
    final controller = StatisticsAccessController('tp-1', service);
    await controller.load();

    service.revokeError = const Forbidden();
    expect(await controller.remove('g1'), isA<Err<void>>());
    expect(controller.grants, hasLength(2));

    service.revokeError = null;
    expect(await controller.remove('g1'), isA<Ok<void>>());
    expect(controller.grants.map((g) => g.id), ['g2']);
    controller.dispose();
  });

  test('no notify after dispose', () async {
    final service = _service(
      registered: {'ann@test.io': (userId: 'u', name: 'Ann')},
    );
    final controller = StatisticsAccessController('tp-1', service);
    await controller.load();
    controller.dispose();
    expect(() => controller.add(email: 'ann@test.io'), returnsNormally);
  });
}
