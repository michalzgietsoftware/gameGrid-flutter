import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:game_grid/controllers/league_start_date_controller.dart';
import 'package:game_grid/domain/app_error.dart';
import 'package:game_grid/domain/feature_flags.dart';
import 'package:game_grid/domain/league_rules.dart';
import 'package:game_grid/domain/result.dart';
import 'package:game_grid/models/league.dart';

import '../fakes/fake_league_service.dart';

final _now = DateTime(2027, 4, 1, 9);
const _lifecycleOn = FeatureFlags.allOn();

League _league({
  String id = 'league-1',
  LeagueStatus status = LeagueStatus.planned,
}) => League(
  id: id,
  userId: 'user-1',
  name: 'Cup $id',
  seasonName: '2027',
  status: status,
  startDate: DateTime(2027, 3, 1, 18).toUtc(),
  isPublic: false,
  createdAt: DateTime.utc(2026, 1, 1),
  updatedAt: DateTime.utc(2026, 1, 1),
  version: 1,
);

LeagueStartDateController _controller(FakeLeagueService leagues) =>
    LeagueStartDateController(
      leagues,
      LeagueRules(_lifecycleOn),
      clock: () => _now,
    );

void main() {
  group('LeagueStartDateController.updateStartDate (S132)', () {
    test('saves the day at 18:00 local time and returns the league', () async {
      final leagues = FakeLeagueService(leagues: [_league()]);
      final controller = _controller(leagues);

      final result = await controller.updateStartDate(
        _league(),
        DateTime(2027, 5, 10),
      );

      final saved = (result as Ok<League>).value;
      expect(saved.startDate, DateTime(2027, 5, 10, 18));
      expect(leagues.leagues.single.startDate, DateTime(2027, 5, 10, 18));
      expect(leagues.recorder.countOf('updateStartDate'), 1);
      expect(controller.isSaving, isFalse);
    });

    test('a STARTED league is refused before any service call', () async {
      final leagues = FakeLeagueService(
        leagues: [_league(status: LeagueStatus.started)],
      );

      final result = await _controller(leagues).updateStartDate(
        _league(status: LeagueStatus.started),
        DateTime(2027, 5, 10),
      );

      expect(
        (result as Err<League>).error,
        isA<Conflict>().having(
          (e) => e.kind,
          'kind',
          ConflictKind.leagueStateForbidsStartDateChange,
        ),
      );
      expect(leagues.recorder.countOf('updateStartDate'), 0);
    });

    test('a past day is a validation error and makes no call', () async {
      final leagues = FakeLeagueService(leagues: [_league()]);

      final result = await _controller(leagues)
          .updateStartDate(_league(), DateTime(2027, 3, 31));

      final error = (result as Err<League>).error;
      expect(error, isA<Validation>());
      expect((error as Validation).fieldErrors, {'startDate': 'startDatePast'});
      expect(leagues.recorder.countOf('updateStartDate'), 0);
    });

    test('today is a valid day', () async {
      final leagues = FakeLeagueService(leagues: [_league()]);

      final result = await _controller(leagues)
          .updateStartDate(_league(), DateTime(2027, 4, 1));

      expect(result, isA<Ok<League>>());
    });

    test('a conflict from the service (database guard) is passed on', () async {
      final leagues = FakeLeagueService(leagues: [_league()])
        ..updateStartDateError = const Conflict(
          ConflictKind.leagueStateForbidsStartDateChange,
        );

      final result = await _controller(leagues)
          .updateStartDate(_league(), DateTime(2027, 5, 10));

      expect(
        (result as Err<League>).error,
        isA<Conflict>().having(
          (e) => e.kind,
          'kind',
          ConflictKind.leagueStateForbidsStartDateChange,
        ),
      );
    });

    test('a second save while one is in flight returns at once', () async {
      final gate = Completer<void>();
      final leagues = FakeLeagueService(leagues: [_league()]);
      final controller = _controller(leagues);
      leagues.updateStartDateGate = gate;

      final first = controller.updateStartDate(
        _league(),
        DateTime(2027, 5, 10),
      );
      await Future<void>.delayed(Duration.zero);
      expect(controller.isSaving, isTrue);

      final second = await controller.updateStartDate(
        _league(),
        DateTime(2027, 5, 11),
      );
      expect(
        (second as Err<League>).error,
        isA<Conflict>().having(
          (e) => e.kind,
          'kind',
          ConflictKind.businessRuleViolation,
        ),
      );

      gate.complete();
      expect(await first, isA<Ok<League>>());
      expect(leagues.recorder.countOf('updateStartDate'), 1);
      expect(controller.isSaving, isFalse);
    });
  });
}
