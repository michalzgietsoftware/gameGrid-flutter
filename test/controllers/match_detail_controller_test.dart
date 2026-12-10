import 'package:flutter_test/flutter_test.dart';
import 'package:game_grid/controllers/base_controller.dart';
import 'package:game_grid/controllers/match_detail_controller.dart';
import 'package:game_grid/domain/app_error.dart';
import 'package:game_grid/domain/result.dart';
import 'package:game_grid/models/match.dart';
import 'package:game_grid/models/match_detail.dart';

import '../fakes/fake_match_service.dart';

MatchDetail _detail({String ownerId = 'owner', bool isPublic = true}) =>
    MatchDetail(
      match: Match(
        id: 'm1',
        scheduledAt: DateTime.utc(2026, 12, 7, 9, 30),
        status: MatchStatus.scheduled,
        homeTeam: const MatchTeam(id: 't1', name: 'Red Hawks'),
        awayTeam: const MatchTeam(id: 't2', name: 'Blue Foxes'),
      ),
      league: LeagueInfo(
        id: 'l1',
        name: 'Summer Cup',
        seasonName: '2027',
        ownerId: ownerId,
        isPublic: isPublic,
      ),
    );

void main() {
  group('MatchDetailController', () {
    test('load fetches the match and ends ready', () async {
      final fake = FakeMatchService()..detailResult = Ok(_detail());
      final controller = MatchDetailController(
        fake,
        'm1',
        currentUserId: () => null,
      );

      expect(controller.detail, isNull);
      await controller.load();

      expect(controller.state, ViewState.ready);
      expect(controller.detail?.match.id, 'm1');
      expect(fake.recorder.calls.single.args, ['m1']);
      controller.dispose();
    });

    test('isOwner is true only for the league owner', () async {
      final fake = FakeMatchService()..detailResult = Ok(_detail());
      String? viewer = 'owner';
      final controller = MatchDetailController(
        fake,
        'm1',
        currentUserId: () => viewer,
      );
      expect(controller.isOwner, isFalse, reason: 'nothing loaded yet');

      await controller.load();
      expect(controller.isOwner, isTrue);

      viewer = 'someone-else';
      expect(controller.isOwner, isFalse);

      viewer = null;
      expect(controller.isOwner, isFalse, reason: 'signed-out visitor');
      controller.dispose();
    });

    test('NotFound (unknown or private league) sets isNotFound', () async {
      final fake = FakeMatchService()..detailResult = const Err(NotFound());
      final controller = MatchDetailController(
        fake,
        'm1',
        currentUserId: () => null,
      );

      await controller.load();

      expect(controller.state, ViewState.error);
      expect(controller.isNotFound, isTrue);
      expect(controller.error, isA<NotFound>());
      expect(controller.detail, isNull);
      expect(controller.isOwner, isFalse);
      controller.dispose();
    });

    test('a network error is kept and retry loads the match', () async {
      final fake = FakeMatchService()..detailResult = const Err(Network());
      final controller = MatchDetailController(
        fake,
        'm1',
        currentUserId: () => null,
      );

      await controller.load();
      expect(controller.state, ViewState.error);
      expect(controller.error, isA<Network>());
      expect(controller.isNotFound, isFalse);

      fake.detailResult = Ok(_detail());
      await controller.load();

      expect(controller.state, ViewState.ready);
      expect(controller.error, isNull);
      expect(controller.detail, isNotNull);
      expect(fake.recorder.countOf('getDetail'), 2);
      controller.dispose();
    });

    test('no notify after dispose', () async {
      final fake = FakeMatchService()..detailResult = Ok(_detail());
      final controller = MatchDetailController(
        fake,
        'm1',
        currentUserId: () => null,
      );
      var notified = 0;
      controller.addListener(() => notified++);
      final pending = controller.load();
      controller.dispose();
      await pending;

      expect(
        notified,
        1,
        reason: 'only the loading notification before dispose',
      );
    });
  });

  group('MatchDetailController.refresh (S86)', () {
    test(
      'a silent reload replaces the detail without a loading state',
      () async {
        final fake = FakeMatchService()..detailResult = Ok(_detail());
        final controller = MatchDetailController(
          fake,
          'm1',
          currentUserId: () => null,
        );
        await controller.load();
        final states = <ViewState>[];
        controller.addListener(() => states.add(controller.state));
        fake.detailResult = Ok(_detail(ownerId: 'other'));

        await controller.refresh();

        expect(controller.detail?.league.ownerId, 'other');
        expect(controller.state, ViewState.ready);
        expect(states, everyElement(ViewState.ready));
      },
    );

    test(
      'a failed reload keeps the loaded detail and the ready state',
      () async {
        final fake = FakeMatchService()..detailResult = Ok(_detail());
        final controller = MatchDetailController(
          fake,
          'm1',
          currentUserId: () => null,
        );
        await controller.load();
        fake.detailResult = const Err(Network());

        await controller.refresh();

        expect(controller.detail, isNotNull);
        expect(controller.state, ViewState.ready);
        expect(controller.error, isNull);
      },
    );
  });
}
