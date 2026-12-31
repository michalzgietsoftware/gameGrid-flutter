import 'dart:async';

import 'package:flutter/material.dart' show DateTimeRange;
import 'package:flutter_test/flutter_test.dart';
import 'package:game_grid/controllers/base_controller.dart';
import 'package:game_grid/controllers/schedule_list_controller.dart';
import 'package:game_grid/domain/app_error.dart';
import 'package:game_grid/domain/result.dart';
import 'package:game_grid/domain/result_policy.dart';
import 'package:game_grid/models/match.dart';
import 'package:game_grid/models/result_proposal.dart';
import 'package:game_grid/models/match_detail.dart';
import 'package:game_grid/models/result_input.dart';
import 'package:game_grid/services/match_service.dart';

import '../fakes/fake_match_service.dart';

/// A match at a local wall-clock time, stored as UTC like the service returns it. Building it with
/// the local constructor keeps the tests independent of the machine's timezone.
Match _match(String id, DateTime local, {MatchStatus? status}) => Match(
  id: id,
  scheduledAt: local.toUtc(),
  status: status ?? MatchStatus.scheduled,
  homeTeam: const MatchTeam(id: 't1', name: 'Red Hawks'),
  awayTeam: const MatchTeam(id: 't2', name: 'Blue Foxes'),
);

DateTime _day(int day) => DateTime(2026, 12, day);

DateTimeRange _range(DateTime start, DateTime end) =>
    DateTimeRange(start: start, end: end);

/// Matches on 6, 7 and 8 December, with a late and an early one on the 8th.
List<Match> _schedule() => [
  _match('a', DateTime(2026, 12, 6, 18)),
  _match('b', DateTime(2026, 12, 7, 9)),
  _match('c', DateTime(2026, 12, 7, 20)),
  _match('d', DateTime(2026, 12, 8, 0, 30)),
  _match('e', DateTime(2026, 12, 8, 23, 59)),
];

Future<ScheduleListController> _loaded(List<Match> matches) async {
  final controller = ScheduleListController(
    FakeMatchService(matches: matches),
    'league-1',
  );
  await controller.load();
  return controller;
}

List<String> _ids(List<Match> matches) => [for (final m in matches) m.id];

/// Holds each listByLeague call until the test completes it, so the order of answers can be chosen.
class _HeldMatchService implements MatchService {
  final List<Completer<Result<List<Match>>>> calls = [];

  @override
  Future<Result<List<Match>>> listByLeague(
    String leagueId, {
    MatchStatus? status,
  }) {
    final call = Completer<Result<List<Match>>>();
    calls.add(call);
    return call.future;
  }

  @override
  Future<Result<MatchDetail>> getDetail(String matchId) =>
      throw UnimplementedError('match detail is not used by this test');

  @override
  Future<Result<Match>> submitResult(
    String leagueId,
    String matchId,
    ResultInput input, {
    bool allowOverwrite = kAllowResultOverwrite,
  }) => throw UnimplementedError('result entry is not used by this test');

  @override
  Future<Result<Match>> correctResult(
    String leagueId,
    String matchId,
    ResultInput input, {
    required String reason,
  }) => throw UnimplementedError('result correction is not used by this test');

  @override
  Future<Result<Match>> recordWalkover(String matchId, String winnerTeamId) =>
      throw UnimplementedError('walkover is not used by this test');

  @override
  Future<Result<Match>> clearWalkover(
    String matchId, {
    required String reason,
  }) => throw UnimplementedError('walkover is not used by this test');

  @override
  Future<Result<int>> setsToWin(String matchId) =>
      throw UnimplementedError('match rules are not used by this test');

  @override
  Future<Result<ResultProposal?>> proposalFor(String matchId) async =>
      const Ok<ResultProposal?>(null);

  @override
  Future<Result<void>> approveProposal(String matchId) async =>
      const Ok<void>(null);

  @override
  Future<Result<void>> rejectProposal(String matchId, {String? reason}) async =>
      const Ok<void>(null);

  @override
  Future<Result<Set<String>>> pendingProposalMatchIds(String leagueId) async =>
      const Ok<Set<String>>(<String>{});
}

void main() {
  group('overlapping loads', () {
    test(
      'an older load answering last does not replace the newer data',
      () async {
        final service = _HeldMatchService();
        final controller = ScheduleListController(service, 'league-1');

        final older = controller.load();
        final newer = controller.load();
        service.calls[1].complete(
          Ok([_match('new', DateTime(2026, 12, 9, 10))]),
        );
        await newer;
        service.calls[0].complete(
          Ok([_match('old', DateTime(2026, 12, 6, 10))]),
        );
        await older;

        expect(_ids(controller.all), ['new']);
        expect(controller.fullRange, _range(_day(9), _day(10)));
        expect(controller.state, ViewState.ready);
      },
    );

    test(
      'an older load answering first is superseded by the newer one',
      () async {
        final service = _HeldMatchService();
        final controller = ScheduleListController(service, 'league-1');

        final older = controller.load();
        final newer = controller.load();
        service.calls[0].complete(
          Ok([_match('old', DateTime(2026, 12, 6, 10))]),
        );
        await older;
        service.calls[1].complete(
          Ok([_match('new', DateTime(2026, 12, 9, 10))]),
        );
        await newer;

        expect(_ids(controller.all), ['new']);
      },
    );
  });

  group('load', () {
    test('fetches the league matches and becomes ready', () async {
      final service = FakeMatchService(matches: _schedule());
      final controller = ScheduleListController(service, 'league-1');

      await controller.load();

      expect(controller.state, ViewState.ready);
      expect(controller.all, hasLength(5));
      expect(service.recorder.countOf('listByLeague'), 1);
      expect(service.recorder.calls.first.args, ['league-1', null]);
    });

    test(
      'a failed load is the error state and the retry loads again',
      () async {
        final service = FakeMatchService(matches: _schedule())
          ..listError = const Network();
        final controller = ScheduleListController(service, 'league-1');

        await controller.load();

        expect(controller.state, ViewState.error);
        expect(controller.error, isA<Network>());
        expect(controller.all, isEmpty);

        service.listError = null;
        await controller.load();

        expect(controller.state, ViewState.ready);
        expect(controller.all, hasLength(5));
      },
    );

    test('no matches: no ranges and nothing visible', () async {
      final controller = await _loaded([]);

      expect(controller.state, ViewState.ready);
      expect(controller.fullRange, isNull);
      expect(controller.filter, isNull);
      expect(controller.visible, isEmpty);
    });
  });

  group('default range', () {
    test('runs from the first match day to the day after the last', () async {
      final controller = await _loaded(_schedule());

      expect(controller.fullRange, _range(_day(6), _day(9)));
      expect(controller.filter, controller.fullRange);
    });

    test('sorts by day, so the input order does not matter', () async {
      final controller = await _loaded(_schedule().reversed.toList());

      expect(controller.fullRange, _range(_day(6), _day(9)));
    });

    test('a single match on one day spans that day and the next', () async {
      final controller = await _loaded([
        _match('x', DateTime(2026, 12, 7, 10)),
      ]);

      expect(controller.fullRange, _range(_day(7), _day(8)));
    });

    test('the default filter shows every match', () async {
      final controller = await _loaded(_schedule());

      expect(_ids(controller.visible), ['a', 'b', 'c', 'd', 'e']);
    });
  });

  group('filtering', () {
    test(
      'setFilter keeps the matches of the chosen days, both ends included',
      () async {
        final controller = await _loaded(_schedule());

        controller.setFilter(_range(_day(7), _day(7)));

        expect(_ids(controller.visible), ['b', 'c']);
      },
    );

    test(
      'the range is by day, so the time of the chosen dates is ignored',
      () async {
        final controller = await _loaded(_schedule());

        controller.setFilter(
          _range(DateTime(2026, 12, 7, 9), DateTime(2026, 12, 7, 18)),
        );

        expect(controller.filter, _range(_day(7), _day(7)));
        expect(_ids(controller.visible), ['b', 'c']);
      },
    );

    test('a range on days without matches shows nothing', () async {
      final controller = await _loaded([
        _match('a', DateTime(2026, 12, 6, 18)),
        _match('b', DateTime(2026, 12, 9, 18)),
      ]);

      controller.setFilter(_range(_day(7), _day(8)));

      expect(controller.visible, isEmpty);
      expect(controller.all, hasLength(2));
    });

    test('setFilter notifies the listeners', () async {
      final controller = await _loaded(_schedule());
      var notified = 0;
      controller.addListener(() => notified++);

      controller.setFilter(_range(_day(6), _day(6)));

      expect(notified, 1);
    });

    test('a reload resets the filter to the new full range', () async {
      final service = FakeMatchService(matches: _schedule());
      final controller = ScheduleListController(service, 'league-1');
      await controller.load();
      controller.setFilter(_range(_day(7), _day(7)));

      service.matches.add(_match('f', DateTime(2026, 12, 12, 10)));
      await controller.load();

      expect(controller.filter, _range(_day(6), _day(13)));
      expect(controller.visible, hasLength(6));
    });
  });

  group('boundaries', () {
    test(
      'a match at 23:59 on the last day is visible with the default range',
      () async {
        final controller = await _loaded(_schedule());

        expect(controller.visible.map((m) => m.id), contains('e'));
      },
    );

    test(
      'a match at 23:59 on the chosen end day is inside the range',
      () async {
        final controller = await _loaded(_schedule());

        controller.setFilter(_range(_day(6), _day(8)));

        expect(controller.visible.map((m) => m.id), contains('e'));
      },
    );

    test(
      'a match just after midnight belongs to the next day, not the chosen one',
      () async {
        final controller = await _loaded(_schedule());

        controller.setFilter(_range(_day(7), _day(7)));

        expect(controller.visible.map((m) => m.id), isNot(contains('d')));
      },
    );

    test('the local day decides, not the UTC day', () async {
      // 00:30 local on 8 December: on a UTC+1 or UTC+2 machine this is still 7 December in UTC.
      // The filter for 7 December must not show it.
      final controller = await _loaded([
        _match('early', DateTime(2026, 12, 8, 0, 30)),
      ]);

      controller.setFilter(_range(_day(7), _day(7)));
      expect(controller.visible, isEmpty);

      controller.setFilter(_range(_day(8), _day(8)));
      expect(_ids(controller.visible), ['early']);
    });

    test(
      'a match at 23:30 local on the 7th is on the 7th, whatever its UTC day',
      () async {
        // 23:30 local on 7 December is 8 December in UTC on machines west of UTC+0.
        final controller = await _loaded([
          _match('late', DateTime(2026, 12, 7, 23, 30)),
        ]);

        controller.setFilter(_range(_day(7), _day(7)));
        expect(_ids(controller.visible), ['late']);

        controller.setFilter(_range(_day(8), _day(8)));
        expect(controller.visible, isEmpty);
      },
    );
  });

  group('clearFilter (S41)', () {
    test('drops the chosen range: filter is the full range again', () async {
      final service = FakeMatchService(matches: _schedule());
      final controller = ScheduleListController(service, 'league-1');
      addTearDown(controller.dispose);
      await controller.load();
      final full = controller.fullRange;
      controller.setFilter(_range(_day(7), _day(7)));

      controller.clearFilter();

      expect(controller.filter, full);
      expect(_ids(controller.visible), ['a', 'b', 'c', 'd', 'e']);
    });

    test('notifies once, and not when no range was chosen', () async {
      final service = FakeMatchService(matches: _schedule());
      final controller = ScheduleListController(service, 'league-1');
      addTearDown(controller.dispose);
      await controller.load();
      var notified = 0;
      controller.addListener(() => notified++);

      controller.clearFilter();
      expect(notified, 0);

      controller.setFilter(_range(_day(7), _day(7)));
      expect(notified, 1);
      controller.clearFilter();
      expect(notified, 2);
    });

    test('a silent refresh after clearFilter recomputes the range', () async {
      final service = FakeMatchService(matches: _schedule());
      final controller = ScheduleListController(service, 'league-1');
      addTearDown(controller.dispose);
      await controller.load();
      controller.setFilter(_range(_day(7), _day(7)));
      service.matches
        ..clear()
        ..add(_match('x', DateTime(2027, 1, 10, 12)));

      controller.clearFilter();
      await controller.refresh();

      expect(_ids(controller.visible), ['x']);
      expect(controller.filter!.start, DateTime(2027, 1, 10));
    });
  });

  group('refresh (S36 iteration 2)', () {
    test('reloads without the loading state and keeps the filter', () async {
      final service = FakeMatchService(matches: _schedule());
      final controller = ScheduleListController(service, 'league-1');
      addTearDown(controller.dispose);
      await controller.load();
      controller.setFilter(_range(_day(7), _day(7)));
      service.matches.add(_match('f', DateTime(2026, 12, 7, 21)));

      final pending = controller.refresh();
      expect(controller.state, ViewState.ready);
      await pending;

      expect(controller.all, hasLength(6));
      expect(controller.filter!.start, _day(7));
      expect(_ids(controller.visible), containsAll(['b', 'c', 'f']));
    });

    test('a failed refresh keeps the list and the state', () async {
      final service = FakeMatchService(matches: _schedule());
      final controller = ScheduleListController(service, 'league-1');
      addTearDown(controller.dispose);
      await controller.load();

      service.listError = const Network();
      await controller.refresh();

      expect(controller.state, ViewState.ready);
      expect(controller.error, isNull);
      expect(controller.all, hasLength(5));
    });

    test('refresh is a no-op while a load is in flight', () async {
      final service = _HeldMatchService();
      final controller = ScheduleListController(service, 'league-1');
      addTearDown(controller.dispose);
      final load = controller.load();

      await controller.refresh();
      expect(service.calls, hasLength(1));

      service.calls[0].complete(Ok([_match('old', DateTime(2026, 12, 6, 10))]));
      await load;
      expect(_ids(controller.all), ['old']);
    });

    test(
      'a refresh that answers after a newer load started does not replace it',
      () async {
        final service = _HeldMatchService();
        final controller = ScheduleListController(service, 'league-1');
        addTearDown(controller.dispose);
        final refresh = controller.refresh();
        final load = controller.load();

        service.calls[0].complete(
          Ok([_match('refreshed', DateTime(2026, 12, 9, 10))]),
        );
        await refresh;
        service.calls[1].complete(
          Ok([_match('loaded', DateTime(2026, 12, 6, 10))]),
        );
        await load;

        expect(_ids(controller.all), ['loaded']);
      },
    );

    test('a failed refresh does not stop a load started after it', () async {
      final service = _HeldMatchService();
      final controller = ScheduleListController(service, 'league-1');
      addTearDown(controller.dispose);
      final refresh = controller.refresh();
      final load = controller.load();

      service.calls[0].complete(const Err(Network()));
      await refresh;
      service.calls[1].complete(
        Ok([_match('loaded', DateTime(2026, 12, 6, 10))]),
      );
      await load;

      expect(controller.state, ViewState.ready);
      expect(_ids(controller.all), ['loaded']);
    });
  });
}
