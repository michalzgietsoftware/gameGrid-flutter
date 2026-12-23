import 'package:flutter_test/flutter_test.dart';
import 'package:game_grid/controllers/base_controller.dart';
import 'package:game_grid/controllers/my_statistics_grants_controller.dart';
import 'package:game_grid/domain/app_error.dart';
import 'package:game_grid/domain/result.dart';
import 'package:game_grid/models/statistics_grant.dart';

import '../fakes/fake_statistics_access_service.dart';

MyStatisticsGrant _mine(String id, String team, {String? label}) =>
    MyStatisticsGrant(
      id: id,
      teamProfileId: 'tp-$id',
      teamName: team,
      matchId: label == null ? null : 'm-$id',
      matchLabel: label,
      grantedAt: DateTime.utc(2027, 1, 2, 10),
    );

void main() {
  test('load lists the own grants; a failed load keeps the error', () async {
    final service = FakeStatisticsAccessService(
      myGrants: [
        _mine('1', 'Aces'),
        _mine('2', 'Wolves', label: 'A - B'),
      ],
    );
    final controller = MyStatisticsGrantsController(service);

    await controller.load();
    expect(controller.state, ViewState.ready);
    expect(controller.grants.map((g) => g.teamName), ['Aces', 'Wolves']);

    service.myGrantsError = const Network();
    await controller.load();
    expect(controller.state, ViewState.error);
    controller.dispose();
  });

  test('remove revokes the grant and drops it; a failure keeps it', () async {
    final service = FakeStatisticsAccessService(
      myGrants: [_mine('1', 'Aces'), _mine('2', 'Wolves')],
    );
    final controller = MyStatisticsGrantsController(service);
    await controller.load();

    service.revokeError = const Forbidden();
    expect(await controller.remove(controller.grants.first), isA<Err<void>>());
    expect(controller.grants, hasLength(2));

    service.revokeError = null;
    expect(await controller.remove(controller.grants.first), isA<Ok<void>>());
    expect(controller.grants.map((g) => g.id), ['2']);
    expect(service.recorder.calls.last.args, ['1']);
    controller.dispose();
  });
}
