import 'package:flutter_test/flutter_test.dart';
import 'package:game_grid/domain/validators/league_validators.dart';

final _now = DateTime(2026, 12, 7, 15, 30);
final _today = DateTime(2026, 12, 7);

CreateLeagueErrors _check({
  String name = 'Summer League',
  String season = '2027',
  DateTime? startDate,
  DateTime? now,
}) => LeagueValidators.createLeague(
  CreateLeagueDraft(
    name: name,
    seasonName: season,
    startDate: startDate ?? _today,
  ),
  now: now ?? _now,
);

void main() {
  group('name and season', () {
    test('a normal value is valid', () {
      expect(_check().isValid, isTrue);
    });

    test('empty and blank are required', () {
      expect(_check(name: '').name, LeagueFieldCode.required);
      expect(_check(name: '   ').name, LeagueFieldCode.required);
      expect(_check(season: '').seasonName, LeagueFieldCode.required);
      expect(_check(season: ' \t ').seasonName, LeagueFieldCode.required);
    });

    test('100 characters are accepted', () {
      final errors = _check(name: 'a' * 100, season: 'b' * 100);
      expect(errors.name, isNull);
      expect(errors.seasonName, isNull);
    });

    test('101 characters are rejected as too long', () {
      final errors = _check(name: 'a' * 101, season: 'b' * 101);
      expect(errors.name, LeagueFieldCode.tooLong);
      expect(errors.seasonName, LeagueFieldCode.tooLong);
    });

    test('the length counts the trimmed value', () {
      final padded = '  ${'a' * 100}  ';
      expect(_check(name: padded).name, isNull);
      expect(_check(name: '  ${'a' * 101}  ').name, LeagueFieldCode.tooLong);
    });
  });

  group('start date', () {
    test('today is accepted', () {
      expect(_check(startDate: _today).startDate, isNull);
    });

    test('a later day is accepted', () {
      expect(_check(startDate: DateTime(2027, 1, 15)).startDate, isNull);
    });

    test('yesterday is rejected with the injected now', () {
      expect(
        _check(startDate: DateTime(2026, 12, 6)).startDate,
        LeagueFieldCode.startDatePast,
      );
    });

    test('compares calendar days: today at 00:00 is still today at 23:59', () {
      final lateNow = DateTime(2026, 12, 7, 23, 59);
      expect(_check(startDate: _today, now: lateNow).startDate, isNull);
      expect(
        _check(
          startDate: DateTime(2026, 12, 6, 23, 59),
          now: lateNow,
        ).startDate,
        LeagueFieldCode.startDatePast,
      );
    });

    test('no date chosen is required', () {
      final errors = LeagueValidators.createLeague(
        const CreateLeagueDraft(name: 'L', seasonName: 'S', startDate: null),
        now: _now,
      );
      expect(errors.startDate, LeagueFieldCode.required);
      expect(errors.isValid, isFalse);
    });
  });

  group('leagueStartInstant', () {
    test('keeps the calendar day and sets 18:00 local time', () {
      final instant = LeagueValidators.leagueStartInstant(
        DateTime(2027, 6, 1, 9, 45),
      );
      expect(instant.year, 2027);
      expect(instant.month, 6);
      expect(instant.day, 1);
      expect(instant.hour, 18);
      expect(instant.minute, 0);
      expect(instant.second, 0);
      expect(instant.isUtc, isFalse);
    });

    test(
      'the UTC instant is 18:00 of that day in the local zone (DST days)',
      () {
        // Days around the spring and autumn changes of most European zones.
        for (final day in [
          DateTime(2027, 3, 28),
          DateTime(2027, 10, 31),
          DateTime(2027, 7, 15),
        ]) {
          expect(
            LeagueValidators.leagueStartInstant(day).toUtc(),
            DateTime(day.year, day.month, day.day, 18).toUtc(),
            reason: 'day $day',
          );
        }
      },
    );

    test('the ISO string sent is the UTC form of the instant', () {
      final instant = LeagueValidators.leagueStartInstant(
        DateTime(2027, 7, 15),
      );
      expect(
        instant.toUtc().toIso8601String(),
        DateTime(2027, 7, 15, 18).toUtc().toIso8601String(),
      );
      expect(instant.toUtc().toIso8601String().endsWith('Z'), isTrue);
    });
  });

  group('name control characters (S126)', () {
    test('a newline, a carriage return, a tab and DEL are refused', () {
      for (final bad in ['Sum\nmer', 'Sum\rmer', 'Sum\tmer', 'Sum\u007fmer']) {
        expect(
          _check(name: bad).name,
          LeagueFieldCode.controlCharacter,
          reason: bad,
        );
      }
    });

    test('U+0001 and U+001F are refused', () {
      expect(_check(name: 'a\u0001b').name, LeagueFieldCode.controlCharacter);
      expect(_check(name: 'a\u001fb').name, LeagueFieldCode.controlCharacter);
    });

    test(
      'a control character at either end is refused (checked before trimming)',
      () {
        expect(_check(name: 'Summer\t').name, LeagueFieldCode.controlCharacter);
        expect(_check(name: '\nSummer').name, LeagueFieldCode.controlCharacter);
      },
    );

    test('a name of only tabs and line breaks is blank, so required', () {
      expect(_check(name: '\t\n').name, LeagueFieldCode.required);
    });

    test('spaces, Polish letters, emoji and punctuation are accepted', () {
      expect(_check(name: 'Liga  Łódzka & Co. (2026)').name, isNull);
      expect(_check(name: '🏐 Liga Pól').name, isNull);
    });

    test('season name is not checked for control characters', () {
      expect(_check(season: 'Spring\n2027').seasonName, isNull);
    });
  });
}
