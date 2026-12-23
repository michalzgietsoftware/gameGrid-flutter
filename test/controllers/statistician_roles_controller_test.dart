import 'package:flutter_test/flutter_test.dart';

import 'package:game_grid/controllers/base_controller.dart';
import 'package:game_grid/controllers/statistician_roles_controller.dart';
import 'package:game_grid/domain/app_error.dart';
import 'package:game_grid/domain/result.dart';
import 'package:game_grid/models/staff_link.dart';

import '../fakes/fake_team_roster_service.dart';

final _link = StaffLink(
  personId: 'person-1',
  teamProfileId: 'team-1',
  teamName: 'Aces',
  linkedAt: DateTime.utc(2026, 12, 20, 10),
  isActive: true,
);

final _second = StaffLink(
  personId: 'person-2',
  teamProfileId: 'team-2',
  teamName: 'Wolves',
  linkedAt: DateTime.utc(2026, 12, 21, 10),
  isActive: false,
);

void main() {
  late FakeTeamRosterService roster;
  late StatisticianRolesController controller;

  setUp(() {
    roster = FakeTeamRosterService()..staffLinks = [_link, _second];
    controller = StatisticianRolesController(roster);
  });

  tearDown(() => controller.dispose());

  test('load reads the caller links', () async {
    await controller.load();

    expect(controller.state, ViewState.ready);
    expect(controller.links, [_link, _second]);
  });

  test('a failed load is the error state with the error', () async {
    roster.myLinksError = const Network();

    await controller.load();

    expect(controller.state, ViewState.error);
    expect(controller.error, isA<Network>());
  });

  test('leave removes the link and the role at once, then refreshes', () async {
    await controller.load();

    final result = await controller.leave(_link);

    expect(result, isA<Ok<void>>());
    expect(roster.recorder.countOf('unlinkStaff'), 1);
    expect(controller.links, [_second]);
  });

  test('a failed leave keeps the list and returns the error', () async {
    await controller.load();
    roster.unlinkError = const Forbidden();

    final result = await controller.leave(_link);

    expect(result, isA<Err<void>>());
    expect(controller.links, [_link, _second]);
  });
}
