import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:game_grid/controllers/base_controller.dart';
import 'package:game_grid/controllers/link_requests_controller.dart';
import 'package:game_grid/domain/app_error.dart';
import 'package:game_grid/domain/result.dart';
import 'package:game_grid/models/team_link_request.dart';

import '../fakes/fake_team_link_service.dart';

TeamLinkRequest _request(String id, {String teamId = 't1'}) => TeamLinkRequest(
  id: id,
  teamId: teamId,
  teamProfileId: 'p1',
  status: TeamLinkStatus.pending,
  teamName: 'Bears',
  leagueName: 'Summer Cup',
);

/// Holds the answer to a request until the test completes [gate].
class _GatedLinks extends FakeTeamLinkService {
  Completer<void>? gate;

  @override
  Future<Result<void>> respond(String requestId, {required bool accept}) async {
    await gate?.future;
    return super.respond(requestId, accept: accept);
  }
}

void main() {
  group('LinkRequestsController', () {
    test('load shows loading then ready with the pending requests', () async {
      final links = FakeTeamLinkService(
        requests: [
          _request('r1'),
          _request('r2', teamId: 't2'),
        ],
      );
      final controller = LinkRequestsController(links);
      final states = <ViewState>[];
      controller.addListener(() => states.add(controller.state));

      await controller.load();

      expect(states, [ViewState.loading, ViewState.ready]);
      expect(controller.requests.map((r) => r.id), ['r1', 'r2']);
      expect(links.recorder.countOf('incomingRequests'), 1);
      controller.dispose();
    });

    test('requests is unmodifiable', () async {
      final controller = LinkRequestsController(
        FakeTeamLinkService(requests: [_request('r1')]),
      );
      await controller.load();

      expect(() => controller.requests.clear(), throwsUnsupportedError);
      controller.dispose();
    });

    test('load error is kept and retry recovers', () async {
      final links = FakeTeamLinkService(requests: [_request('r1')])
        ..incomingError = const Network();
      final controller = LinkRequestsController(links);

      await controller.load();
      expect(controller.state, ViewState.error);
      expect(controller.error, isA<Network>());
      expect(controller.requests, isEmpty);

      links.incomingError = null;
      await controller.load();
      expect(controller.state, ViewState.ready);
      expect(controller.requests.single.id, 'r1');
      controller.dispose();
    });

    test('accept removes the request and sends accept true', () async {
      final links = FakeTeamLinkService(
        requests: [_request('r1'), _request('r2')],
      );
      final controller = LinkRequestsController(links);
      await controller.load();

      final result = await controller.respond(
        controller.requests.first,
        accept: true,
      );

      expect(result, isA<Ok<void>>());
      expect(links.recorder.calls.last.method, 'respond');
      expect(links.recorder.calls.last.args, ['r1', true]);
      expect(controller.requests.map((r) => r.id), ['r2']);
      expect(links.recorder.countOf('incomingRequests'), 1);
      controller.dispose();
    });

    test('decline sends accept false and removes the request', () async {
      final links = FakeTeamLinkService(requests: [_request('r1')]);
      final controller = LinkRequestsController(links);
      await controller.load();

      await controller.respond(controller.requests.single, accept: false);

      expect(links.recorder.calls.last.args, ['r1', false]);
      expect(controller.requests, isEmpty);
      controller.dispose();
    });

    test('a failed answer keeps the list and returns the error', () async {
      final links = FakeTeamLinkService(requests: [_request('r1')])
        ..respondError = const Conflict(ConflictKind.linkRequestNotPending);
      final controller = LinkRequestsController(links);
      await controller.load();

      final result = await controller.respond(
        controller.requests.single,
        accept: true,
      );

      final error = (result as Err<void>).error;
      expect(error, isA<Conflict>());
      expect((error as Conflict).kind, ConflictKind.linkRequestNotPending);
      expect(controller.requests.map((r) => r.id), ['r1']);
      expect(controller.isResponding('r1'), isFalse);
      controller.dispose();
    });

    test('isResponding is true while the answer is in flight', () async {
      final links = _GatedLinks()..gate = Completer<void>();
      links.requests.add(_request('r1'));
      final controller = LinkRequestsController(links);
      await controller.load();
      final request = controller.requests.single;

      final pending = controller.respond(request, accept: true);
      expect(controller.isResponding('r1'), isTrue);
      expect(controller.isResponding('r2'), isFalse);

      links.gate!.complete();
      await pending;
      expect(controller.isResponding('r1'), isFalse);
      controller.dispose();
    });

    test('a second answer for the same request in flight is refused', () async {
      final links = _GatedLinks()..gate = Completer<void>();
      links.requests.add(_request('r1'));
      final controller = LinkRequestsController(links);
      await controller.load();
      final request = controller.requests.single;

      final first = controller.respond(request, accept: true);
      final second = await controller.respond(request, accept: false);

      expect(second, isA<Err<void>>());
      links.gate!.complete();
      expect(await first, isA<Ok<void>>());
      expect(links.recorder.countOf('respond'), 1);
      controller.dispose();
    });

    test('no notify after dispose', () async {
      final links = _GatedLinks()..gate = Completer<void>();
      links.requests.add(_request('r1'));
      final controller = LinkRequestsController(links);
      await controller.load();
      final pending = controller.respond(
        controller.requests.single,
        accept: true,
      );

      controller.dispose();
      links.gate!.complete();

      expect(await pending, isA<Ok<void>>());
    });
  });
}
