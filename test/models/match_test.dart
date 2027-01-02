import 'package:flutter_test/flutter_test.dart';
import 'package:game_grid/models/match.dart';
import 'package:game_grid/models/set_scores.dart';

Map<String, dynamic> _matchJson({
  Object? homeScore,
  Object? awayScore,
  Object? setScores,
  String status = 'FINISHED',
  String scheduledAt = '2026-12-07T10:30:00+00:00',
}) => {
  'id': 'm-1',
  'scheduled_at': scheduledAt,
  'status': status,
  'home_score': homeScore,
  'away_score': awayScore,
  'set_scores': setScores,
  'started_at': null,
  'stats_status': 'none',
  'home_team': {'id': 't-1', 'name': 'Red Hawks', 'logo_url': null},
  'away_team': {
    'id': 't-2',
    'name': 'Blue Foxes',
    'logo_url': 'https://cdn.example/fox.png',
  },
};

Map<String, dynamic> _setsJson(List<Map<String, int>> sets) => {'sets': sets};

void main() {
  group('Match.fromJson', () {
    test('reads the row, the embedded teams and the set scores', () {
      final match = Match.fromJson(
        _matchJson(
          homeScore: 2,
          awayScore: 1,
          setScores: _setsJson([
            {'home': 25, 'away': 20},
            {'home': 18, 'away': 25},
            {'home': 25, 'away': 18},
          ]),
        ),
      );

      expect(match.id, 'm-1');
      expect(match.status, MatchStatus.finished);
      expect(match.scheduledAt, DateTime.utc(2026, 12, 7, 10, 30));
      expect(match.scheduledAt.isUtc, isTrue);
      expect(match.homeScore, 2);
      expect(match.awayScore, 1);
      expect(match.homeTeam.id, 't-1');
      expect(match.homeTeam.name, 'Red Hawks');
      expect(match.homeTeam.logoUrl, isNull);
      expect(match.awayTeam.name, 'Blue Foxes');
      expect(match.awayTeam.logoUrl, 'https://cdn.example/fox.png');
      expect(match.setScores, isNotNull);
      expect(match.setScores!.sets, const [
        SetScore(home: 25, away: 20),
        SetScore(home: 18, away: 25),
        SetScore(home: 25, away: 18),
      ]);
    });

    test(
      'a scheduled match without a result has null scores and set scores',
      () {
        final match = Match.fromJson(_matchJson(status: 'SCHEDULED'));

        expect(match.status, MatchStatus.scheduled);
        expect(match.homeScore, isNull);
        expect(match.awayScore, isNull);
        expect(match.setScores, isNull);
      },
    );

    test('null set_scores is null, not an empty list', () {
      final match = Match.fromJson(
        _matchJson(homeScore: 2, awayScore: 0, setScores: null),
      );

      expect(match.setScores, isNull);
    });

    test('set_scores without a sets key reads as no sets', () {
      final match = Match.fromJson(
        _matchJson(homeScore: 0, awayScore: 0, setScores: <String, dynamic>{}),
      );

      expect(match.setScores, isNotNull);
      expect(match.setScores!.sets, isEmpty);
    });

    test('an unknown status throws FormatException', () {
      expect(
        () => Match.fromJson(_matchJson(status: 'POSTPONED')),
        throwsFormatException,
      );
    });

    test('a missing embedded team throws (the select is strict)', () {
      final json = _matchJson()..remove('away_team');

      expect(() => Match.fromJson(json), throwsA(isA<TypeError>()));
    });

    test('stage_id is read, written back and null by default', () {
      expect(Match.fromJson(_matchJson()).stageId, isNull);
      final json = _matchJson()..['stage_id'] = 'stage-1';
      final match = Match.fromJson(json);
      expect(match.stageId, 'stage-1');
      expect(match.toJson()['stage_id'], 'stage-1');
    });

    test('toJson writes the columns back (round trip)', () {
      final original = Match.fromJson(
        _matchJson(
          homeScore: 2,
          awayScore: 1,
          setScores: _setsJson([
            {'home': 25, 'away': 20},
          ]),
        ),
      );

      final json = original.toJson();

      expect(json['scheduled_at'], '2026-12-07T10:30:00.000Z');
      expect(json['status'], 'FINISHED');
      expect(
        json['set_scores'],
        _setsJson([
          {'home': 25, 'away': 20},
        ]),
      );
      expect(Match.fromJson(json).toJson(), json);
    });
  });

  group('MatchStatus', () {
    test('maps the database values', () {
      expect(MatchStatus.fromJson('SCHEDULED'), MatchStatus.scheduled);
      expect(MatchStatus.fromJson('FINISHED'), MatchStatus.finished);
      expect(MatchStatus.scheduled.toJson(), 'SCHEDULED');
    });
  });

  group('SetScores', () {
    test('round trips the jsonb shape', () {
      final scores = SetScores.fromJson(
        _setsJson([
          {'home': 25, 'away': 23},
          {'home': 0, 'away': 99},
        ]),
      );

      expect(scores.sets.last, const SetScore(home: 0, away: 99));
      expect(
        scores.toJson(),
        _setsJson([
          {'home': 25, 'away': 23},
          {'home': 0, 'away': 99},
        ]),
      );
      expect(scores, SetScores.fromJson(scores.toJson()));
    });
  });
}
