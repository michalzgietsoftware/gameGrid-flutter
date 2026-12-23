/// RLS matrix as the client sees it (S49): anon, a signed-in non-owner (user B) and the owner (user A)
/// against one public and one private league, plus the S86 referee RPCs. Runs against the local stack
/// only (tag `integration`, scripts/run_db_tests.sh).
///
/// The SQL side is proven by supabase/tests/rls_*.test.sql; this file proves the same behaviour through
/// PostgREST and the supabase client.
@Tags(['integration'])
library;

import 'package:flutter_test/flutter_test.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'db_test_support.dart';

/// Postgres `insufficient_privilege`: RLS WITH CHECK failures, missing grants and the S86 RPC refusals.
const String _forbidden = '42501';

/// Asserts that a write did not take effect: PostgREST refused it (42501), or RLS filtered every
/// row out so the call returned an empty list. Anything else fails the test.
Future<void> expectWriteRefused(
  Future<List<Map<String, dynamic>>> Function() write,
) async {
  try {
    final rows = await write();
    expect(
      rows,
      isEmpty,
      reason: 'RLS must filter out every row the write would touch',
    );
  } on PostgrestException catch (e) {
    expect(e.code, _forbidden);
  }
}

void main() {
  late DbTestEnv env;
  var setUpDone = false; // set last in setUpAll; tearDownAll skips cleanup when setUpAll failed
  late DbTestUser owner; // user A: owns both leagues
  late DbTestUser other; // user B: signed in, owns nothing here
  late SupabaseClient anon;

  late String publicLeagueId;
  late String publicHomeId;
  late String publicAwayId;
  late String publicMatchId;
  late String privateLeagueId;
  late String privateHomeId;
  late String privateAwayId;
  late String privateMatchId;

  setUpAll(() async {
    env = DbTestEnv.load();
    anon = env.newClient();
    owner = await createUser(env, 'owner');
    other = await createUser(env, 'other');

    publicLeagueId = await insertLeague(
      owner,
      name: 'S49 public $runTag',
      isPublic: true,
    );
    final publicTeams = await insertTeams(owner, publicLeagueId, [
      'Pub A',
      'Pub B',
    ]);
    publicHomeId = publicTeams[0];
    publicAwayId = publicTeams[1];
    publicMatchId = await insertMatch(
      owner,
      publicLeagueId,
      publicHomeId,
      publicAwayId,
    );

    privateLeagueId = await insertLeague(
      owner,
      name: 'S49 private $runTag',
      isPublic: false,
    );
    final privateTeams = await insertTeams(owner, privateLeagueId, [
      'Priv A',
      'Priv B',
    ]);
    privateHomeId = privateTeams[0];
    privateAwayId = privateTeams[1];
    privateMatchId = await insertMatch(
      owner,
      privateLeagueId,
      privateHomeId,
      privateAwayId,
    );
    setUpDone = true;
  });

  tearDownAll(() async {
    // Only the rows created above; RLS would hide anything else anyway. Skipped when setUpAll failed.
    if (setUpDone) {
      await removeLeagues(owner, [publicLeagueId, privateLeagueId]);
      await deleteProfile(other);
      await deleteProfile(owner);
    }
  });

  group('anonymous client', () {
    test('reads public league, teams and matches', () async {
      final league = await anon
          .from('leagues')
          .select('id')
          .eq('id', publicLeagueId);
      final teams = await anon
          .from('teams')
          .select('id')
          .eq('league_id', publicLeagueId);
      final matches = await anon
          .from('matches')
          .select('id')
          .eq('league_id', publicLeagueId);
      expect(league, hasLength(1));
      expect(teams, hasLength(2));
      expect(matches, hasLength(1));
    });

    test('reads nothing of a private league', () async {
      expect(
        await anon.from('leagues').select('id').eq('id', privateLeagueId),
        isEmpty,
      );
      expect(
        await anon.from('teams').select('id').eq('league_id', privateLeagueId),
        isEmpty,
      );
      expect(
        await anon
            .from('matches')
            .select('id')
            .eq('league_id', privateLeagueId),
        isEmpty,
      );
    });

    test(
      'league_standings of a private league returns no rows (client smoke)',
      () async {
        final rows = await anon
            .from('league_standings')
            .select('team_id')
            .eq('league_id', privateLeagueId);
        expect(rows, isEmpty);
      },
    );

    test('match_live of a private match returns no rows (S86)', () async {
      // The live row of the private match is created by the referee flow below in the other group;
      // here the match is not started, so this also proves the empty case is not an error.
      final rows = await anon
          .from('match_live')
          .select('match_id')
          .eq('match_id', privateMatchId);
      expect(rows, isEmpty);
    });

    test('cannot insert, update or delete anything', () async {
      // Refused, but not always by RLS: the audit trigger (handle_audit_fields) raises P0001 for an
      // unauthenticated insert before the policy check runs. The point is the refusal and no row.
      await expectLater(
        anon.from('leagues').insert({
          'name': 'anon attempt',
          'season_name': 's49',
          'user_id': owner.id,
          'start_date': DateTime.now().toUtc().toIso8601String(),
        }),
        throwsA(isA<PostgrestException>()),
      );
      expect(
        await owner.client
            .from('leagues')
            .select('id')
            .eq('name', 'anon attempt'),
        isEmpty,
      );
      await expectLater(
        anon.from('teams').insert({
          'league_id': publicLeagueId,
          'name': 'anon team',
        }),
        throwsA(
          isA<PostgrestException>().having((e) => e.code, 'code', _forbidden),
        ),
      );
      await expectWriteRefused(
        () => anon
            .from('leagues')
            .update({'name': 'anon rename'})
            .eq('id', publicLeagueId)
            .select(),
      );
      await expectWriteRefused(
        () => anon.from('matches').delete().eq('id', publicMatchId).select(),
      );
      await expectWriteRefused(
        () => anon
            .from('teams')
            .update({'name': 'anon rename'})
            .eq('league_id', publicLeagueId)
            .select(),
      );

      final stillThere = await owner.client
          .from('leagues')
          .select('name')
          .eq('id', publicLeagueId)
          .single();
      expect(stillThere['name'], 'S49 public $runTag');
      expect(
        await owner.client.from('matches').select('id').eq('id', publicMatchId),
        hasLength(1),
      );
    });

    test('cannot create a referee invite (S86)', () async {
      await expectLater(
        anon.rpc(
          'create_referee_invite',
          params: {'p_match_id': privateMatchId},
        ),
        throwsA(
          isA<PostgrestException>().having((e) => e.code, 'code', _forbidden),
        ),
      );
    });
  });

  group('signed-in non-owner (user B)', () {
    test('sees the public league rows of user A', () async {
      final league = await other.client
          .from('leagues')
          .select('id')
          .eq('id', publicLeagueId);
      final teams = await other.client
          .from('teams')
          .select('id')
          .eq('league_id', publicLeagueId);
      final matches = await other.client
          .from('matches')
          .select('id')
          .eq('league_id', publicLeagueId);
      expect(league, hasLength(1));
      expect(teams, hasLength(2));
      expect(matches, hasLength(1));
    });

    test('does not see the private league', () async {
      expect(
        await other.client
            .from('leagues')
            .select('id')
            .eq('id', privateLeagueId),
        isEmpty,
      );
      expect(
        await other.client
            .from('matches')
            .select('id')
            .eq('league_id', privateLeagueId),
        isEmpty,
      );
    });

    test('cannot update or delete the public league', () async {
      await expectWriteRefused(
        () => other.client
            .from('leagues')
            .update({'name': 'B rename'})
            .eq('id', publicLeagueId)
            .select(),
      );
      await expectWriteRefused(
        () => other.client
            .from('leagues')
            .delete()
            .eq('id', publicLeagueId)
            .select(),
      );
      final row = await owner.client
          .from('leagues')
          .select('name')
          .eq('id', publicLeagueId)
          .single();
      expect(row['name'], 'S49 public $runTag');
    });

    test('cannot insert a team into the public league', () async {
      await expectLater(
        other.client.from('teams').insert({
          'league_id': publicLeagueId,
          'name': 'B team',
        }),
        throwsA(
          isA<PostgrestException>().having((e) => e.code, 'code', _forbidden),
        ),
      );
      expect(
        await owner.client
            .from('teams')
            .select('id')
            .eq('league_id', publicLeagueId),
        hasLength(2),
      );
    });

    test('cannot update the score of a public match', () async {
      await expectWriteRefused(
        () => other.client
            .from('matches')
            .update({'home_score': 3, 'away_score': 0, 'status': 'FINISHED'})
            .eq('id', publicMatchId)
            .select(),
      );
      final row = await owner.client
          .from('matches')
          .select('status')
          .eq('id', publicMatchId)
          .single();
      expect(row['status'], 'SCHEDULED');
    });

    test('owner sanity: user A can update own league', () async {
      final rows = await owner.client
          .from('leagues')
          .update({'name': 'S49 public $runTag'})
          .eq('id', publicLeagueId)
          .select();
      expect(rows, hasLength(1));
    });
  });

  group('referee claim flow (S86)', () {
    late String token;

    test(
      'a non-owner cannot create a referee invite for the private match',
      () async {
        await expectLater(
          other.client.rpc(
            'create_referee_invite',
            params: {'p_match_id': privateMatchId},
          ),
          throwsA(
            isA<PostgrestException>().having((e) => e.code, 'code', _forbidden),
          ),
        );
      },
    );

    test(
      'the owner creates an invite, user B claims it and reads the live state',
      () async {
        final invite = await owner.client.rpc(
          'create_referee_invite',
          params: {'p_match_id': privateMatchId},
        ) as Map<String, dynamic>;
        token = invite['token'] as String;
        expect(token, isNotEmpty);

        // S63: a claim needs the referee role, which the user declares in the profile first
        await other.client.rpc(
          'set_referee_capability',
          params: {'p_on': true},
        );

        final header = await other.client.rpc(
          'claim_match_referee',
          params: {'p_match_id': privateMatchId, 'p_token': token},
        ) as Map<String, dynamic>;
        expect(
          header.containsKey('error'),
          isFalse,
          reason: 'valid token must be claimed',
        );
        expect(header['match_id'], privateMatchId);

        // Before start_match there is no live row yet.
        expect(
          await other.client
              .from('match_live')
              .select('match_id')
              .eq('match_id', privateMatchId),
          isEmpty,
        );

        await other.client.rpc(
          'start_match',
          params: {'p_match_id': privateMatchId, 'p_home_is_team_a': true},
        );

        final live = await other.client
            .from('match_live')
            .select('match_id,rev,current_set')
            .eq('match_id', privateMatchId);
        expect(live, hasLength(1));
        expect(live.single['current_set'], 1);
        expect(
          await anon
              .from('match_live')
              .select('match_id')
              .eq('match_id', privateMatchId),
          isEmpty,
        );
        expect(
          await owner.client
              .from('match_live')
              .select('match_id')
              .eq('match_id', privateMatchId),
          hasLength(1),
        );
      },
    );

    test('the assigned referee reads the private match, the anonymous client does not', () async {
      expect(
        await other.client
            .from('matches')
            .select('id')
            .eq('id', privateMatchId),
        hasLength(1),
      );
      expect(
        await anon.from('matches').select('id').eq('id', privateMatchId),
        isEmpty,
      );
    });
  });
}
