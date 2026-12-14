import 'package:flutter_test/flutter_test.dart';
import 'package:game_grid/models/league.dart';
import 'package:game_grid/models/league_summary.dart';

Map<String, dynamic> _row({
  String? finishedAt,
  String? archivedAt,
  String status = 'PLANNED',
}) => {
  'id': 'league-1',
  'user_id': 'user-1',
  'name': 'Monday Cup',
  'season_name': '2026/27',
  'status': status,
  'start_date': '2027-01-10T18:00:00+00:00',
  'finished_at': finishedAt,
  'archived_at': archivedAt,
  'is_public': true,
  'created_at': '2026-12-06T10:00:00.123456+00:00',
  'updated_at': '2026-12-07T09:30:00+00:00',
  'version': 3,
};

void main() {
  group('LeagueStatus', () {
    test('parses the database values', () {
      expect(LeagueStatus.fromJson('PLANNED'), LeagueStatus.planned);
      expect(LeagueStatus.fromJson('STARTED'), LeagueStatus.started);
      expect(LeagueStatus.fromJson('FINISHED'), LeagueStatus.finished);
    });

    test('serialises to the database value', () {
      expect(LeagueStatus.planned.toJson(), 'PLANNED');
      expect(LeagueStatus.started.toJson(), 'STARTED');
      expect(LeagueStatus.finished.toJson(), 'FINISHED');
    });

    test('unknown or differently cased values throw, no fallback', () {
      expect(
        () => LeagueStatus.fromJson('CANCELLED'),
        throwsA(isA<FormatException>()),
      );
      expect(
        () => LeagueStatus.fromJson('planned'),
        throwsA(isA<FormatException>()),
      );
      expect(() => LeagueStatus.fromJson(''), throwsA(isA<FormatException>()));
    });
  });

  group('League', () {
    test('fromJson maps every column and keeps microseconds in timestamps', () {
      final league = League.fromJson(_row());

      expect(league.id, 'league-1');
      expect(league.userId, 'user-1');
      expect(league.name, 'Monday Cup');
      expect(league.seasonName, '2026/27');
      expect(league.status, LeagueStatus.planned);
      expect(league.startDate, DateTime.utc(2027, 1, 10, 18));
      expect(league.finishedAt, isNull);
      expect(league.archivedAt, isNull);
      expect(league.isPublic, isTrue);
      expect(league.createdAt, DateTime.utc(2026, 12, 6, 10, 0, 0, 123, 456));
      expect(league.updatedAt, DateTime.utc(2026, 12, 7, 9, 30));
      expect(league.version, 3);
    });

    test('fromJson reads nullable timestamps when present', () {
      final league = League.fromJson(
        _row(
          status: 'FINISHED',
          finishedAt: '2027-02-01T20:00:00+00:00',
          archivedAt: '2027-03-01T08:00:00Z',
        ),
      );

      expect(league.status, LeagueStatus.finished);
      expect(league.finishedAt, DateTime.utc(2027, 2, 1, 20));
      expect(league.archivedAt, DateTime.utc(2027, 3, 1, 8));
    });

    test('fromJson throws FormatException for an unknown status', () {
      expect(
        () => League.fromJson(_row(status: 'ARCHIVED')),
        throwsA(isA<FormatException>()),
      );
    });

    test('toJson then fromJson gives an equal league', () {
      final league = League.fromJson(
        _row(status: 'STARTED', archivedAt: '2027-03-01T08:00:00+00:00'),
      );

      final again = League.fromJson(league.toJson());

      expect(again, league);
      expect(again.hashCode, league.hashCode);
    });

    test('toJson uses the database column names and values', () {
      final json = League.fromJson(_row()).toJson();

      expect(json['user_id'], 'user-1');
      expect(json['season_name'], '2026/27');
      expect(json['status'], 'PLANNED');
      expect(json['is_public'], isTrue);
      expect(json['finished_at'], isNull);
      expect(json['created_at'], '2026-12-06T10:00:00.123456Z');
    });

    test('copyWith changes only the given fields', () {
      final league = League.fromJson(_row());

      final started = league.copyWith(status: LeagueStatus.started, version: 4);

      expect(started.status, LeagueStatus.started);
      expect(started.version, 4);
      expect(started.name, league.name);
      expect(started.startDate, league.startDate);
      expect(started, isNot(league));
      expect(league.copyWith(), league);
    });

    test('equality compares every field', () {
      final league = League.fromJson(_row());

      expect(league.copyWith(name: 'Other'), isNot(league));
      expect(league.copyWith(isPublic: false), isNot(league));
      expect(league.copyWith(archivedAt: DateTime.utc(2027)), isNot(league));
    });
  });

  group('LeagueSummary', () {
    test('fromJson maps the list projection', () {
      final summary = LeagueSummary.fromJson({
        'id': 'league-1',
        'name': 'Monday Cup',
        'season_name': '2026/27',
        'created_at': '2026-12-06T10:00:00+00:00',
        'status': 'STARTED',
        'start_date': '2027-01-10T18:00:00+00:00',
        'is_public': false,
        'version': 5,
      });

      expect(summary.status, LeagueStatus.started);
      expect(summary.version, 5);
      expect(summary.seasonName, '2026/27');
      expect(summary.createdAt, DateTime.utc(2026, 12, 6, 10));
      expect(summary.isPublic, isFalse);
      expect(LeagueSummary.fromJson(summary.toJson()), summary);
    });
  });

  group('GroupedLeagues', () {
    LeagueSummary summary(String id, LeagueStatus status) => LeagueSummary(
      id: id,
      name: id,
      seasonName: '2026/27',
      createdAt: DateTime.utc(2026),
      status: status,
      startDate: DateTime.utc(2027),
      isPublic: false,
      version: 1,
    );

    test('groups by status and keeps the order inside each group', () {
      final grouped = GroupedLeagues.fromList([
        summary('a', LeagueStatus.planned),
        summary('b', LeagueStatus.finished),
        summary('c', LeagueStatus.planned),
      ]);

      expect(grouped.planned.map((l) => l.id), ['a', 'c']);
      expect(grouped.started, isEmpty);
      expect(grouped.finished.map((l) => l.id), ['b']);
    });

    test('an empty input gives three empty groups', () {
      const empty = GroupedLeagues(planned: [], started: [], finished: []);

      expect(GroupedLeagues.fromList(const []), empty);
    });
  });
}
