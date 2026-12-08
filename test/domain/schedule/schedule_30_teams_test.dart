import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:game_grid/domain/result.dart';
import 'package:game_grid/domain/schedule/match_pair.dart';
import 'package:game_grid/domain/schedule/round_robin.dart';
import 'package:game_grid/domain/schedule/schedule_dates.dart';
import 'package:game_grid/domain/schedule/schedule_options_window.dart';
import 'package:game_grid/domain/schedule/schedule_window.dart';
import 'package:game_grid/models/schedule_options.dart';
import 'package:game_grid/services/schedule_service.dart';
import 'package:game_grid/services/supabase/supabase_schedule_service.dart';
import 'package:game_grid/services/supabase_provider.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../helpers/stub_http_server.dart';

/// The largest league the app accepts (30 teams, 870 matches) through the same pipeline as the
/// app: double round robin, then weekly dates, then the RPC payload built by
/// [SupabaseScheduleService] against the loopback stub server.
final DateTime _now = DateTime.utc(2026, 12, 7, 12);

/// Two years of Saturdays and Sundays at 60-minute slots: 210 playing days, peak 5 per day, so the
/// 870 matches fit (90 minutes would not, see S84).
final ScheduleOptions _options = ScheduleOptions(
  startDay: DateTime(2027, 1, 2),
  endDay: DateTime(2028, 12, 31),
  weekdays: {DateTime.saturday, DateTime.sunday},
  slotMinutes: 60,
);

List<String> _teamIds(int count) => [
  for (var i = 1; i <= count; i++) 't${i.toString().padLeft(2, '0')}',
];

void main() {
  group('domain pipeline for 30 teams', () {
    late List<String> teams;
    late List<MatchPair> pairs;
    late List<DateTime> dates;

    setUpAll(() {
      teams = _teamIds(30);
      pairs = generateDoubleRoundRobin(teams);
      dates = assignScheduledDates(pairs.length, now: _now);
    });

    test('870 matches', () {
      expect(pairs, hasLength(870));
      expect(dates, hasLength(870));
    });

    test('every ordered pair exactly once, no team plays itself', () {
      for (final pair in pairs) {
        expect(pair.homeTeamId, isNot(pair.awayTeamId));
      }
      final ordered = {
        for (final p in pairs) '${p.homeTeamId}>${p.awayTeamId}',
      };
      expect(ordered, hasLength(870));
      // Every ordered pair of distinct teams is present: 30 * 29 = 870.
      final expected = {
        for (final h in teams)
          for (final a in teams)
            if (h != a) '$h>$a',
      };
      expect(ordered, expected);
    });

    test(
      'scheduled dates strictly increasing, unique, 18:00 UTC, 7 days apart',
      () {
        for (var i = 0; i < dates.length; i++) {
          expect(dates[i].isUtc, isTrue);
          expect(dates[i].hour, 18);
          expect(dates[i].minute, 0);
          if (i > 0) {
            expect(dates[i].isAfter(dates[i - 1]), isTrue, reason: 'index $i');
            expect(
              dates[i].difference(dates[i - 1]),
              const Duration(days: 7),
              reason: 'index $i',
            );
          }
        }
        expect(dates.toSet(), hasLength(870));
      },
    );

    test('generation and dates together take under 200 ms', () {
      final watch = Stopwatch()..start();
      final p = generateDoubleRoundRobin(teams);
      assignScheduledDates(p.length, now: _now);
      watch.stop();
      expect(watch.elapsed, lessThan(const Duration(milliseconds: 200)));
    });

    test('documents the real-world span: last of 870 weekly matches is '
        '869 weeks after the first (about 16.7 years)', () {
      final span = dates.last.difference(dates.first);
      expect(span.inDays, 869 * 7);
      expect(span.inDays, 6083);
      // 6083 / 365.25 = 16.65 years: a 30-team double round robin on one weekly
      // slot does not fit a single season.
      expect(span.inDays / 365.25, closeTo(16.65, 0.01));
    });
  });

  group('SupabaseScheduleService payload for 30 teams', () {
    late StubHttpServer server;
    late SupabaseClient client;
    late ScheduleService service;

    setUp(() async {
      server = StubHttpServer();
      await server.start();
      client = SupabaseClient(server.url, 'anon-key');
      service = SupabaseScheduleService(
        provider: SupabaseProvider(client: client),
      );
    });

    tearDown(() async {
      await client.dispose();
      await server.stop();
    });

    test(
      'RPC p_matches has 870 rows, JSON under 1 MB, dates from the window',
      () async {
        server.queue.addAll([
          StubReply(200, [
            {'id': 'league-30'},
          ]),
          StubReply(200, [
            for (final id in _teamIds(30)) {'id': id},
          ]),
          StubReply(200, <Object>[]),
          StubReply(200, [
            {'success': true, 'matches_created': 870, 'error_message': null},
          ]),
        ]);

        final result = await service.generate('league-30', options: _options);
        expect(result, isA<Ok<int>>());

        final rpc = server.requests.last;
        expect(rpc.path, '/rest/v1/rpc/generate_league_schedule');
        final body = rpc.body as Map<String, dynamic>;
        final rows = [
          for (final row in body['p_matches'] as List)
            row as Map<String, dynamic>,
        ];
        expect(rows, hasLength(870));

        // The payload encodes fine; report its size (about 96 KB measured on this run).
        final encoded = utf8.encode(jsonEncode(body));
        // ignore: avoid_print
        print('30-team RPC body: ${encoded.length} bytes');
        expect(encoded.length, lessThan(1024 * 1024));

        final expectedDates = assignMatchDates(870, scheduleWindowOf(_options));
        for (var i = 0; i < rows.length; i++) {
          expect(
            rows[i]['scheduled_at'],
            expectedDates[i].toUtc().toIso8601String(),
          );
        }

        final ordered = {
          for (final r in rows) '${r['home_team_id']}>${r['away_team_id']}',
        };
        expect(ordered, hasLength(870));
        for (final r in rows) {
          expect(r['home_team_id'], isNot(r['away_team_id']));
        }
      },
    );
  });

  group('smoke sizes', () {
    test('4 teams -> 12 matches', () {
      expect(generateDoubleRoundRobin(_teamIds(4)), hasLength(12));
    });

    test('6 teams -> 30 matches', () {
      expect(generateDoubleRoundRobin(_teamIds(6)), hasLength(30));
    });
  });
}
