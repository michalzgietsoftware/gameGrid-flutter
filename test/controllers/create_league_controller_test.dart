import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:game_grid/controllers/create_league_controller.dart';
import 'package:game_grid/domain/app_error.dart';
import 'package:game_grid/domain/result.dart';
import 'package:game_grid/domain/validators/league_validators.dart';
import 'package:game_grid/models/league.dart';
import 'package:game_grid/services/league_service.dart';

import '../fakes/fake_account_role_service.dart';
import '../fakes/fake_league_service.dart';
import '../helpers/test_dependencies.dart';

/// Fixed "now": 7 Dec 2026 at 15:30 local.
final _now = DateTime(2026, 12, 7, 15, 30);

/// [FakeLeagueService] whose [create] waits for [gate] when one is set.
class _GatedLeagueService extends FakeLeagueService {
  Completer<Result<League>>? gate;

  @override
  Future<Result<League>> create(CreateLeagueInput input) {
    final pending = gate;
    if (pending == null) return super.create(input);
    recorder.record('create', [input]);
    return pending.future;
  }
}

CreateLeagueController _controller(LeagueService leagues) =>
    CreateLeagueController(leagues, () => _now);

void main() {
  group('CreateLeagueController', () {
    test('defaults: start date today (local midnight) and private', () {
      final c = _controller(FakeLeagueService());

      expect(c.startDate, DateTime(2026, 12, 7));
      expect(c.isPublic, isFalse);
      expect(c.fieldErrors.isValid, isTrue);
      expect(c.bannerError, isNull);
      expect(c.isSubmitting, isFalse);
    });

    test('success returns the league and sends trimmed values', () async {
      final fake = FakeLeagueService();
      final c = _controller(fake);

      final league = await c.submit(name: '  Summer  ', season: ' 2027 ');

      expect(league, isNotNull);
      expect(league!.name, 'Summer');
      expect(league.seasonName, '2027');
      expect(fake.recorder.countOf('create'), 1);
      expect(c.bannerError, isNull);
      expect(c.isSubmitting, isFalse);
    });

    test('the service receives the chosen day at 18:00 local, as the same UTC instant', () async {
      final fake = FakeLeagueService();
      final c = _controller(fake);
      c.setStartDate(DateTime(2027, 3, 28, 13, 20));
      c.setPublic(true);

      await c.submit(name: 'League', season: '2027');

      final input = fake.recorder.calls.single.args.single as CreateLeagueInput;
      expect(input.startDate.hour, 18);
      expect(input.startDate.toUtc(), DateTime(2027, 3, 28, 18).toUtc());
      expect(input.isPublic, isTrue);
    });

    test('failure sets the banner error and returns null', () async {
      final fake = FakeLeagueService()..createError = const Network();
      final c = _controller(fake);

      final league = await c.submit(name: 'League', season: '2027');

      expect(league, isNull);
      expect(c.bannerError, isA<Network>());
      expect(c.isSubmitting, isFalse);
    });

    test('a new submit clears the previous banner', () async {
      final fake = FakeLeagueService()..createError = const Unknown('x');
      final c = _controller(fake);
      await c.submit(name: 'League', season: '2027');
      expect(c.bannerError, isA<Unknown>());

      fake.createError = null;
      await c.submit(name: 'League', season: '2027');

      expect(c.bannerError, isNull);
    });

    test('invalid input sets field errors and makes no service call', () async {
      final fake = FakeLeagueService();
      final c = _controller(fake);
      c.setStartDate(DateTime(2026, 12, 6));

      final league = await c.submit(name: '   ', season: 'a' * 101);

      expect(league, isNull);
      expect(fake.recorder.countOf('create'), 0);
      expect(c.fieldErrors.name, LeagueFieldCode.required);
      expect(c.fieldErrors.seasonName, LeagueFieldCode.tooLong);
      expect(c.fieldErrors.startDate, LeagueFieldCode.startDatePast);
    });

    test('double submit while saving makes one call', () async {
      final fake = _GatedLeagueService();
      fake.gate = Completer<Result<League>>();
      final c = _controller(fake);

      final first = c.submit(name: 'League', season: '2027');
      expect(c.isSubmitting, isTrue);
      final second = await c.submit(name: 'League', season: '2027');

      expect(second, isNull);
      expect(fake.recorder.countOf('create'), 1);

      fake.gate!.complete(Ok(_league()));
      expect(await first, isNotNull);
      expect(c.isSubmitting, isFalse);
    });

    test('setStartDate keeps only the calendar day', () {
      final c = _controller(FakeLeagueService());
      c.setStartDate(DateTime(2027, 1, 2, 23, 59));
      expect(c.startDate, DateTime(2027, 1, 2));
    });

    test('reset restores the defaults and drops errors and banner', () async {
      final fake = FakeLeagueService()..createError = const Network();
      final c = _controller(fake);
      c.setStartDate(DateTime(2027, 5, 5));
      c.setPublic(true);
      await c.submit(name: '', season: '');
      expect(c.fieldErrors.isValid, isFalse);

      c.reset();

      expect(c.startDate, DateTime(2026, 12, 7));
      expect(c.isPublic, isFalse);
      expect(c.fieldErrors.isValid, isTrue);
      expect(c.bannerError, isNull);
    });

    test(
      'notifies and does not throw when a submit completes after dispose',
      () async {
        final fake = _GatedLeagueService();
        fake.gate = Completer<Result<League>>();
        final c = _controller(fake);
        var notified = 0;
        c.addListener(() => notified++);

        final pending = c.submit(name: 'League', season: '2027');
        final before = notified;
        c.dispose();
        fake.gate!.complete(Ok(_league()));

        expect(await pending, isNotNull);
        expect(notified, before, reason: 'no notify after dispose');
      },
    );

    test(
      'a control character in the name is refused with no service call (S126)',
      () async {
        final fake = FakeLeagueService();
        final c = _controller(fake);

        final league = await c.submit(name: 'Summer\nLeague', season: '2027');

        expect(league, isNull);
        expect(c.fieldErrors.name, LeagueFieldCode.controlCharacter);
        expect(fake.recorder.countOf('create'), 0);
      },
    );

    test('a trailing tab is refused, not silently trimmed (S126)', () async {
      final fake = FakeLeagueService();
      final c = _controller(fake);

      await c.submit(name: 'Summer\t', season: '2027');

      expect(c.fieldErrors.name, LeagueFieldCode.controlCharacter);
      expect(fake.recorder.countOf('create'), 0);
    });
  });

  group('field errors clear on change (S164)', () {
    test('typing into the name clears only the name error', () async {
      final c = _controller(FakeLeagueService());
      await c.submit(name: '   ', season: '');
      expect(c.fieldErrors.name, LeagueFieldCode.required);
      expect(c.fieldErrors.seasonName, LeagueFieldCode.required);

      c.nameChanged();

      expect(c.fieldErrors.name, isNull);
      expect(c.fieldErrors.seasonName, LeagueFieldCode.required);
    });

    test('changing the season clears only the season error', () async {
      final c = _controller(FakeLeagueService());
      await c.submit(name: '   ', season: '');

      c.seasonChanged();

      expect(c.fieldErrors.seasonName, isNull);
      expect(c.fieldErrors.name, LeagueFieldCode.required);
    });

    test('changing the start date clears only the start date error', () async {
      final c = _controller(FakeLeagueService());
      c.setStartDate(DateTime(2026, 12, 6));
      await c.submit(name: '   ', season: '');
      expect(c.fieldErrors.startDate, LeagueFieldCode.startDatePast);

      c.setStartDate(DateTime(2026, 12, 8));

      expect(c.fieldErrors.startDate, isNull);
      expect(c.fieldErrors.name, LeagueFieldCode.required);
      expect(c.fieldErrors.seasonName, LeagueFieldCode.required);
    });

    test('a change with no error is a no-op', () {
      final c = _controller(FakeLeagueService());
      var notified = 0;
      c.addListener(() => notified++);

      c.nameChanged();
      c.seasonChanged();

      expect(c.fieldErrors.isValid, isTrue);
      expect(notified, 0);
    });
  });

  group('a refused create for a missing account role (S138)', () {
    test('reads the account roles again', () async {
      final fake = FakeLeagueService()
        ..createError = const Conflict(ConflictKind.accountRoleRequired);
      final accountRoles = FakeAccountRoleService();
      final roles = signedInAccountRoles(accountRoles);
      await Future<void>.delayed(Duration.zero);
      final c = CreateLeagueController(fake, () => _now, accountRoles: roles);

      final league = await c.submit(name: 'League', season: '2027');

      expect(league, isNull);
      expect(c.bannerError, const Conflict(ConflictKind.accountRoleRequired));
      // One read when the user signed in, one after the refusal.
      expect(accountRoles.recorder.countOf('myRoles'), 2);
    });

    test('another failure does not read the roles again', () async {
      final fake = FakeLeagueService()..createError = const Network();
      final accountRoles = FakeAccountRoleService();
      final roles = signedInAccountRoles(accountRoles);
      await Future<void>.delayed(Duration.zero);
      final c = CreateLeagueController(fake, () => _now, accountRoles: roles);

      await c.submit(name: 'League', season: '2027');

      expect(accountRoles.recorder.countOf('myRoles'), 1);
    });
  });
}

League _league() => League(
  id: 'league-1',
  userId: 'user-1',
  name: 'League',
  seasonName: '2027',
  status: LeagueStatus.planned,
  startDate: DateTime.utc(2027, 3, 28, 18),
  isPublic: false,
  createdAt: DateTime.utc(2026, 12, 7),
  updatedAt: DateTime.utc(2026, 12, 7),
  version: 1,
);
