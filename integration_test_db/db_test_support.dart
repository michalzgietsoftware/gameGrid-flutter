/// Shared helpers for the DB integration tests (S49, tag `integration`).
///
/// These tests run only against the LOCAL Supabase stack. [DbTestEnv.load] refuses any URL whose
/// host is not 127.0.0.1 or localhost. Keys come from the environment (dart-define or the process
/// environment, set by scripts/run_db_tests.sh) and are never printed.
///
/// Every test user has a unique `s49-<run>-<label>@example.test` address. [createUser] signs the
/// user up through the real Auth endpoint; the local stack requires email confirmation, so the
/// address is confirmed by scripts/db_test_users.sh (restricted to these addresses). [removeLeagues]
/// and [deleteProfile] clean up through the client; the auth rows are purged by the same script.
library;

import 'dart:io';
import 'dart:math';

import 'package:supabase_flutter/supabase_flutter.dart';

/// Email prefix and domain of every user these tests create. scripts/db_test_users.sh matches on it.
const String testEmailPrefix = 's49-';
const String testEmailDomain = 'example.test';

const String _defineUrl = String.fromEnvironment('SUPABASE_URL');
const String _defineAnonKey = String.fromEnvironment('SUPABASE_ANON_KEY');

/// Connection settings of the local stack, validated once per test file.
class DbTestEnv {
  const DbTestEnv._(this.url, this.anonKey);

  final String url;
  final String anonKey;

  /// Reads and validates the settings. Throws [StateError] when they are missing or not local.
  /// The message never contains the anon key.
  static DbTestEnv load() {
    final url = _defineUrl.isNotEmpty
        ? _defineUrl
        : Platform.environment['SUPABASE_URL'] ?? '';
    final key = _defineAnonKey.isNotEmpty
        ? _defineAnonKey
        : Platform.environment['SUPABASE_ANON_KEY'] ?? '';
    if (url.isEmpty || key.isEmpty) {
      throw StateError(
        'SUPABASE_URL and SUPABASE_ANON_KEY are not set. Run scripts/run_db_tests.sh, '
        'which reads them from `supabase status`.',
      );
    }
    final host = Uri.tryParse(url)?.host ?? '';
    if (host != '127.0.0.1' && host != 'localhost') {
      throw StateError(
        'Refusing to run DB integration tests against host "$host". '
        'Only the local stack (127.0.0.1 or localhost) is allowed.',
      );
    }
    return DbTestEnv._(url, key);
  }

  /// A new client with its own (in-memory) auth session. Each user gets one.
  SupabaseClient newClient() => SupabaseClient(
    url,
    anonKey,
    // Plain Dart has no async storage for PKCE; the implicit flow is enough for email and password.
    authOptions: const AuthClientOptions(authFlowType: AuthFlowType.implicit),
  );
}

/// A signed-in test user: its client, id and email.
class DbTestUser {
  const DbTestUser({
    required this.label,
    required this.id,
    required this.email,
    required this.client,
  });

  final String label;
  final String id;
  final String email;
  final SupabaseClient client;
}

final Random _random = Random.secure();

/// Random lowercase hex string of [bytes] random bytes (2 characters per byte).
String randomHex(int bytes) {
  final buffer = StringBuffer();
  for (var i = 0; i < bytes; i++) {
    buffer.write(_random.nextInt(256).toRadixString(16).padLeft(2, '0'));
  }
  return buffer.toString();
}

/// Unique id of this test process, used in every user email and league name.
final String runTag = randomHex(4);

/// Signs a new user up and signs in. The password is random and never printed.
Future<DbTestUser> createUser(DbTestEnv env, String label) async {
  final email = '$testEmailPrefix$runTag-$label@$testEmailDomain';
  final password = 'Pw-${randomHex(12)}-Aa1';
  final client = env.newClient();

  final signUp = await client.auth.signUp(email: email, password: password);
  final user = signUp.user;
  if (user == null) {
    throw StateError('Sign-up failed for test user "$label".');
  }
  if (signUp.session == null) {
    await _confirmEmail(email);
  }
  await client.auth.signInWithPassword(email: email, password: password);
  return DbTestUser(label: label, id: user.id, email: email, client: client);
}

/// Marks the test address as confirmed on the local stack (the Auth config requires it).
Future<void> _confirmEmail(String email) async {
  // run_db_tests.sh exports the absolute script path; the fallback is for a run from the repo root.
  final script =
      Platform.environment['S49_USERS_SCRIPT'] ?? 'scripts/db_test_users.sh';
  final result = await Process.run(script, ['confirm', email]);
  if (result.exitCode != 0) {
    throw StateError(
      'Could not confirm test user $email (scripts/db_test_users.sh exit '
      '${result.exitCode}): ${result.stderr}',
    );
  }
}

/// Grants the referee role to a test user through scripts/db_test_users.sh grant (S137: a client cannot declare it).
Future<void> grantReferee(DbTestUser user) async {
  final script =
      Platform.environment['S49_USERS_SCRIPT'] ?? 'scripts/db_test_users.sh';
  final result = await Process.run(script, ['grant', user.email, 'referee']);
  if (result.exitCode != 0) {
    throw StateError(
      'Could not grant the referee role to ${user.email} (scripts/db_test_users.sh exit '
      '${result.exitCode}): ${result.stderr}',
    );
  }
}

/// Deletes the leagues by id through [owner]'s client (RLS allows only the owner). Teams and
/// matches go with them (cascade). Ids that are already gone are ignored.
Future<void> removeLeagues(DbTestUser owner, Iterable<String> leagueIds) async {
  final ids = leagueIds.toList();
  if (ids.isEmpty) return;
  await owner.client.from('leagues').delete().inFilter('id', ids);
}

/// Deletes the user's profile row through its own client (`profiles_delete` allows it), then
/// signs out. The auth row itself is removed by scripts/db_test_users.sh purge.
Future<void> deleteProfile(DbTestUser user) async {
  try {
    await user.client.from('profiles').delete().eq('id', user.id);
  } finally {
    await user.client.auth.signOut();
  }
}

/// Inserts a PLANNED league owned by [owner] (start date yesterday, so the lifecycle rules apply).
Future<String> insertLeague(
  DbTestUser owner, {
  required String name,
  required bool isPublic,
}) async {
  final row = await owner.client
      .from('leagues')
      .insert({
        'name': name,
        'season_name': 's49',
        'user_id': owner.id,
        'start_date': DateTime.now()
            .toUtc()
            .subtract(const Duration(days: 1))
            .toIso8601String(),
        'is_public': isPublic,
      })
      .select('id')
      .single();
  return row['id'] as String;
}

/// Inserts one team per name into the league and returns their ids in the same order.
Future<List<String>> insertTeams(
  DbTestUser owner,
  String leagueId,
  List<String> names,
) async {
  final rows = await owner.client
      .from('teams')
      .insert([
        for (final name in names) {'league_id': leagueId, 'name': name},
      ])
      .select('id');
  return [for (final row in rows) row['id'] as String];
}

/// Inserts a SCHEDULED match between two teams of the league and returns its id.
Future<String> insertMatch(
  DbTestUser owner,
  String leagueId,
  String homeTeamId,
  String awayTeamId,
) async {
  final row = await owner.client
      .from('matches')
      .insert({
        'league_id': leagueId,
        'home_team_id': homeTeamId,
        'away_team_id': awayTeamId,
        'scheduled_at': DateTime.now().toUtc().toIso8601String(),
      })
      .select('id')
      .single();
  return row['id'] as String;
}

/// Stores a final result the way the app does: home and away scores, `set_scores` in the
/// `{"sets": [{"home", "away"}, ...]}` shape, and status FINISHED.
///
/// [setPattern] lists the winner of each set: 'H' (home) or 'A' (away), for example 'HAHAH' is
/// 3:2 for home. The set scores follow the volleyball rules the trigger checks: 25 points for a
/// set (15 for a fifth set), with a margin of at least 2.
Future<void> finishMatch(
  DbTestUser owner,
  String matchId,
  String setPattern,
) async {
  final isFifthSet = setPattern.length == 5;
  final sets = <Map<String, int>>[];
  var homeSets = 0;
  var awaySets = 0;
  for (var i = 0; i < setPattern.length; i++) {
    final winner = setPattern[i];
    final decider = isFifthSet && i == 4;
    final won = decider ? 15 : 25;
    final lost = decider ? 13 : 18 + i;
    if (winner == 'H') {
      homeSets++;
      sets.add({'home': won, 'away': lost});
    } else if (winner == 'A') {
      awaySets++;
      sets.add({'home': lost, 'away': won});
    } else {
      throw ArgumentError.value(setPattern, 'setPattern', 'only H and A');
    }
  }
  await owner.client
      .from('matches')
      .update({
        'home_score': homeSets,
        'away_score': awaySets,
        'set_scores': {'sets': sets},
        'status': 'FINISHED',
      })
      .eq('id', matchId);
}
