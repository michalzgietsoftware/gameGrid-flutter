import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:game_grid/controllers/match_detail_controller.dart';
import 'package:game_grid/controllers/match_live_controller.dart';
import 'package:game_grid/domain/app_error.dart';
import 'package:game_grid/domain/match_display_status.dart';
import 'package:game_grid/domain/result.dart';
import 'package:game_grid/models/match.dart';
import 'package:game_grid/models/match_detail.dart';
import 'package:game_grid/models/referee_invite.dart';

import '../fakes/fake_match_live_service.dart';
import '../fakes/fake_match_service.dart';

const _owner = 'owner';
const _siteUrl = 'https://gamegrid.example';
const _token = 'abcDEF123_-xyzABC0987';

MatchDetail _detail({
  MatchStatus status = MatchStatus.scheduled,
  DateTime? startedAt,
  String ownerId = _owner,
}) => MatchDetail(
  match: Match(
    id: 'm1',
    scheduledAt: DateTime.utc(2026, 12, 7, 10, 30),
    status: status,
    homeTeam: const MatchTeam(id: 't1', name: 'Red Hawks'),
    awayTeam: const MatchTeam(id: 't2', name: 'Blue Foxes'),
    startedAt: startedAt,
  ),
  league: LeagueInfo(
    id: 'l1',
    name: 'Summer Cup',
    seasonName: '2027',
    ownerId: ownerId,
    isPublic: true,
  ),
);

final _liveDetail = _detail(startedAt: DateTime.utc(2026, 12, 7, 10, 31));

/// Replaces the timer of the controller. The last scheduled tick is run with [fire].
class _FakeScheduler {
  final List<_FakeTimer> timers = [];
  Duration? interval;
  void Function()? _onTick;

  Timer call(Duration duration, void Function() onTick) {
    interval = duration;
    _onTick = onTick;
    final timer = _FakeTimer();
    timers.add(timer);
    return timer;
  }

  void fire() => _onTick!();

  _FakeTimer get last => timers.last;
}

class _FakeTimer implements Timer {
  bool cancelled = false;

  @override
  void cancel() => cancelled = true;

  @override
  bool get isActive => !cancelled;

  @override
  int get tick => 0;
}

/// Lets the microtasks of the controller finish.
Future<void> settle() => Future<void>.delayed(Duration.zero);

class _Harness {
  _Harness({
    MatchDetail? detail,
    String siteUrl = _siteUrl,
    String viewer = _owner,
  }) : matches = FakeMatchService()..detailResult = Ok(detail ?? _detail()) {
    detailController = MatchDetailController(
      matches,
      'm1',
      currentUserId: () => viewer,
    );
    controller = MatchLiveController(
      live,
      detailController,
      siteUrl: siteUrl,
      schedule: scheduler.call,
    );
  }

  final FakeMatchService matches;
  final FakeMatchLiveService live = FakeMatchLiveService();
  final _FakeScheduler scheduler = _FakeScheduler();
  late MatchDetailController detailController;
  late MatchLiveController controller;

  Future<void> loadAndPoll() async {
    await detailController.load();
    controller.startLivePolling();
    await settle();
  }

  void dispose() {
    controller.dispose();
    detailController.dispose();
  }
}

void main() {
  group('MatchLiveController status and QR rule (S86)', () {
    test(
      'display status follows the loaded match; null before the load',
      () async {
        final h = _Harness(detail: _liveDetail);
        expect(h.controller.displayStatus, isNull);

        await h.detailController.load();
        expect(h.controller.displayStatus, MatchDisplayStatus.live);
        h.dispose();
      },
    );

    test(
      'the referee QR is offered to the owner while scheduled only',
      () async {
        final scheduled = _Harness();
        await scheduled.detailController.load();
        expect(scheduled.controller.showRefereeQr, isTrue);
        expect(scheduled.controller.canShowRefereeQr, isTrue);
        scheduled.dispose();

        final live = _Harness(detail: _liveDetail);
        await live.detailController.load();
        expect(live.controller.showRefereeQr, isFalse);
        live.dispose();

        final other = _Harness(viewer: 'someone-else');
        await other.detailController.load();
        expect(other.controller.showRefereeQr, isFalse);
        other.dispose();
      },
    );

    test('no SITE_URL means no referee code, even for the owner', () async {
      final h = _Harness(siteUrl: '');
      await h.detailController.load();

      expect(h.controller.showRefereeQr, isTrue);
      expect(h.controller.canShowRefereeQr, isFalse);
      await h.controller.showRefereeQrCode();
      expect(h.live.recorder.countOf('createRefereeInvite'), 0);
      h.dispose();
    });
  });

  group('showRefereeQrCode', () {
    test('creates the invite and builds the v2 URL from it', () async {
      final h = _Harness();
      await h.detailController.load();

      await h.controller.showRefereeQrCode();

      expect(h.live.recorder.calls.single.method, 'createRefereeInvite');
      expect(h.live.recorder.calls.single.args, ['m1']);
      expect(h.controller.invite?.token, _token);
      expect(h.controller.refereeQrData, '$_siteUrl/referee/m1#t=$_token&v=2');
      expect(h.controller.inviteError, isNull);
      h.dispose();
    });

    test('a failure is kept in inviteError and no URL is built', () async {
      final h = _Harness();
      await h.detailController.load();
      h.live.inviteResult = const Err(
        Conflict(ConflictKind.matchAlreadyStarted),
      );

      await h.controller.showRefereeQrCode();

      expect(h.controller.refereeQrData, isNull);
      expect(h.controller.invite, isNull);
      expect(
        h.controller.inviteError,
        isA<Conflict>().having(
          (e) => e.kind,
          'kind',
          ConflictKind.matchAlreadyStarted,
        ),
      );
      h.dispose();
    });

    test('a token outside base64url gives no URL and an error', () async {
      final h = _Harness();
      await h.detailController.load();
      h.live.inviteResult = Ok(
        RefereeInvite(
          token: 'bad token',
          expiresAt: DateTime.utc(2026, 12, 8, 18, 30),
        ),
      );

      await h.controller.showRefereeQrCode();

      expect(h.controller.refereeQrData, isNull);
      expect(h.controller.inviteError, isA<Unknown>());
      h.dispose();
    });

    test('a second call while one is in flight makes one request', () async {
      final h = _Harness();
      await h.detailController.load();
      h.live.inviteGate = Completer<void>();

      final first = h.controller.showRefereeQrCode();
      await h.controller.showRefereeQrCode();
      expect(h.controller.isCreatingInvite, isTrue);
      h.live.inviteGate!.complete();
      await first;

      expect(h.live.recorder.countOf('createRefereeInvite'), 1);
      expect(h.controller.isCreatingInvite, isFalse);
      h.dispose();
    });

    test('a non-owner or a live match makes no request', () async {
      final other = _Harness(viewer: 'someone-else');
      await other.detailController.load();
      await other.controller.showRefereeQrCode();
      expect(other.live.recorder.countOf('createRefereeInvite'), 0);
      other.dispose();

      final live = _Harness(detail: _liveDetail);
      await live.detailController.load();
      await live.controller.showRefereeQrCode();
      expect(live.live.recorder.countOf('createRefereeInvite'), 0);
      live.dispose();
    });
  });

  group('abortLive', () {
    test(
      'owner of a live match: clears the live row and refreshes the detail',
      () async {
        final h = _Harness(detail: _liveDetail);
        await h.detailController.load();
        h.controller.live.value = fakeLiveRow();

        final result = await h.controller.abortLive();

        expect(result, isA<Ok<void>>());
        expect(h.live.recorder.calls.single.method, 'abortLiveMatch');
        expect(h.controller.live.value, isNull);
        expect(
          h.matches.recorder.countOf('getDetail'),
          2,
          reason: 'load + refresh',
        );
        h.dispose();
      },
    );

    test('a non-owner gets Forbidden with no request', () async {
      final h = _Harness(detail: _liveDetail, viewer: 'someone-else');
      await h.detailController.load();

      final result = await h.controller.abortLive();

      expect(result, isA<Err<void>>());
      expect((result as Err<void>).error, isA<Forbidden>());
      expect(h.live.recorder.countOf('abortLiveMatch'), 0);
      h.dispose();
    });

    test(
      'a match that is not live gets matchNotStarted with no request',
      () async {
        final h = _Harness();
        await h.detailController.load();

        final result = await h.controller.abortLive();

        expect(
          (result as Err<void>).error,
          isA<Conflict>().having(
            (e) => e.kind,
            'kind',
            ConflictKind.matchNotStarted,
          ),
        );
        expect(h.live.recorder.countOf('abortLiveMatch'), 0);
        h.dispose();
      },
    );

    test(
      'a service failure is kept in abortError and the live state stays',
      () async {
        final h = _Harness(detail: _liveDetail);
        await h.detailController.load();
        h.live.abortResult = const Err(Network());

        await h.controller.abortLive();

        expect(h.controller.abortError, isA<Network>());
        expect(h.controller.isAborting, isFalse);
        h.dispose();
      },
    );
  });

  group('live polling (S86)', () {
    test('start refreshes at once and reads the live row while live', () async {
      final h = _Harness(detail: _liveDetail);
      h.live.liveResult = Ok(fakeLiveRow());
      await h.detailController.load();

      h.controller.startLivePolling();
      await settle();

      expect(h.scheduler.interval, const Duration(seconds: 10));
      expect(h.controller.isPolling, isTrue);
      expect(h.matches.recorder.countOf('getDetail'), 2);
      expect(h.live.recorder.countOf('getLive'), 1);
      expect(h.controller.live.value?.rev, 3);
      h.dispose();
    });

    test('a scheduled match reads no live row, only the detail', () async {
      final h = _Harness();
      await h.detailController.load();

      h.controller.startLivePolling();
      await settle();

      expect(h.live.recorder.countOf('getLive'), 0);
      expect(h.controller.live.value, isNull);
      h.dispose();
    });

    test(
      'each tick refreshes the detail, so a started match flips to live',
      () async {
        final h = _Harness();
        await h.detailController.load();
        h.controller.startLivePolling();
        await settle();
        expect(h.controller.displayStatus, MatchDisplayStatus.scheduled);

        h.matches.detailResult = Ok(_liveDetail);
        h.live.liveResult = Ok(fakeLiveRow());
        h.scheduler.fire();
        await settle();

        expect(h.controller.displayStatus, MatchDisplayStatus.live);
        expect(h.live.recorder.countOf('getLive'), 1);
        expect(h.controller.live.value, isNotNull);
        h.dispose();
      },
    );

    test('a tick that finds the match finished stops the timer', () async {
      final h = _Harness(detail: _liveDetail);
      await h.detailController.load();
      h.controller.startLivePolling();
      await settle();

      h.matches.detailResult = Ok(
        _detail(
          status: MatchStatus.finished,
          startedAt: DateTime.utc(2026, 12, 7, 10, 31),
        ),
      );
      h.scheduler.fire();
      await settle();

      expect(h.scheduler.last.cancelled, isTrue);
      expect(h.controller.isPolling, isFalse);
      expect(h.controller.live.value, isNull);
      h.dispose();
    });

    test('a tick while one is in flight starts no second request', () async {
      final h = _Harness(detail: _liveDetail);
      h.live.liveResult = Ok(fakeLiveRow());
      h.live.liveGate = Completer<void>();
      await h.detailController.load();
      h.controller.startLivePolling();
      await settle();
      expect(h.live.recorder.countOf('getLive'), 1);

      h.scheduler.fire();
      h.scheduler.fire();
      await settle();
      expect(
        h.live.recorder.countOf('getLive'),
        1,
        reason: 'the first tick is still waiting',
      );

      h.live.liveGate!.complete();
      await settle();
      h.scheduler.fire();
      await settle();
      expect(h.live.recorder.countOf('getLive'), 2);
      h.dispose();
    });

    test('a failed live read keeps the last row on screen', () async {
      final h = _Harness(detail: _liveDetail);
      h.live.liveResult = Ok(fakeLiveRow(rev: 3));
      await h.detailController.load();
      h.controller.startLivePolling();
      await settle();

      h.live.liveResult = const Err(Network());
      h.scheduler.fire();
      await settle();

      expect(h.controller.live.value?.rev, 3);
      h.dispose();
    });

    test(
      'stop cancels the timer, a second start after stop starts again',
      () async {
        final h = _Harness();
        await h.detailController.load();
        h.controller.startLivePolling();
        h.controller.startLivePolling();
        expect(
          h.scheduler.timers,
          hasLength(1),
          reason: 'a second start does nothing',
        );

        h.controller.stopLivePolling();
        expect(h.scheduler.last.cancelled, isTrue);
        expect(h.controller.isPolling, isFalse);

        h.controller.startLivePolling();
        expect(h.scheduler.timers, hasLength(2));
        h.dispose();
      },
    );

    test('no loaded match: start stops at once and reads nothing', () async {
      final h = _Harness();

      h.controller.startLivePolling();
      await settle();

      expect(h.controller.isPolling, isFalse);
      expect(h.matches.recorder.countOf('getDetail'), 0);
      expect(h.live.recorder.countOf('getLive'), 0);
      h.dispose();
    });

    test('dispose cancels the timer and later results are ignored', () async {
      final h = _Harness(detail: _liveDetail);
      h.live.liveGate = Completer<void>();
      h.live.liveResult = Ok(fakeLiveRow());
      await h.detailController.load();
      h.controller.startLivePolling();
      await settle();

      h.controller.dispose();
      h.live.liveGate!.complete();
      await settle();

      expect(h.scheduler.last.cancelled, isTrue);
      h.detailController.dispose();
    });
  });
}
