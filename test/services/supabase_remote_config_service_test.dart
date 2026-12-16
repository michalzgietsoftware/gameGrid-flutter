import 'package:flutter_test/flutter_test.dart';
import 'package:game_grid/services/remote_config_service.dart';
import 'package:game_grid/services/supabase/supabase_remote_config_service.dart';
import 'package:game_grid/services/supabase_provider.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../helpers/stub_http_server.dart';

/// SupabaseRemoteConfigService (S91) on the loopback stub server: the select of app_config, the cache,
/// the fallbacks and the retry after a failed read.
void main() {
  late StubHttpServer server;
  late SupabaseClient client;
  late RemoteConfigService service;

  setUp(() async {
    server = StubHttpServer();
    await server.start();
    client = SupabaseClient(server.url, 'anon-key');
    service = SupabaseRemoteConfigService(
      provider: SupabaseProvider(client: client),
    );
  });

  tearDown(() async {
    await client.dispose();
    await server.stop();
  });

  StubReply rows(List<Map<String, Object?>> values) => StubReply(200, values);

  test('reads key and value of app_config', () async {
    server.reply = rows([]);

    await service.getInt(RemoteConfigKeys.maxTeamsPerManager, fallback: 3);

    final request = server.single();
    expect(request.method, 'GET');
    expect(request.path, '/rest/v1/app_config');
    expect(request.query['select'], 'key,value');
  });

  test('returns the stored integer', () async {
    server.reply = rows([
      {'key': RemoteConfigKeys.maxTeamsPerManager, 'value': 4},
    ]);

    expect(
      await service.getInt(RemoteConfigKeys.maxTeamsPerManager, fallback: 3),
      4,
    );
  });

  test('a missing key returns the fallback', () async {
    server.reply = rows([]);

    expect(
      await service.getInt(RemoteConfigKeys.minorAgeThreshold, fallback: 15),
      15,
    );
  });

  test('a string value returns the fallback', () async {
    server.reply = rows([
      {'key': RemoteConfigKeys.maxTeamsPerManager, 'value': '3'},
    ]);

    expect(
      await service.getInt(RemoteConfigKeys.maxTeamsPerManager, fallback: 3),
      3,
    );
    expect(
      await service.getInt(RemoteConfigKeys.maxTeamsPerManager, fallback: 9),
      9,
    );
  });

  test('a negative or non-integer number returns the fallback', () async {
    server.reply = rows([
      {'key': 'negative', 'value': -1},
      {'key': 'fraction', 'value': 2.5},
    ]);

    expect(await service.getInt('negative', fallback: 5), 5);
    expect(await service.getInt('fraction', fallback: 5), 5);
  });

  test('a network error returns the fallback and never throws', () async {
    final offline = SupabaseClient('http://127.0.0.1:1', 'anon-key');
    addTearDown(offline.dispose);
    final offlineService = SupabaseRemoteConfigService(
      provider: SupabaseProvider(client: offline),
    );

    expect(
      await offlineService.getInt(
        RemoteConfigKeys.maxTeamsPerManager,
        fallback: 3,
      ),
      3,
    );
  });

  test('a server error returns the fallback', () async {
    server.reply = const StubReply(500, {'message': 'boom'});

    expect(
      await service.getInt(RemoteConfigKeys.maxTeamsPerManager, fallback: 3),
      3,
    );
  });

  test('a failed read is not cached: the next call retries', () async {
    server.queue.addAll([
      const StubReply(500, {'message': 'boom'}),
      rows([
        {'key': RemoteConfigKeys.maxTeamsPerManager, 'value': 5},
      ]),
    ]);

    expect(
      await service.getInt(RemoteConfigKeys.maxTeamsPerManager, fallback: 3),
      3,
    );
    expect(
      await service.getInt(RemoteConfigKeys.maxTeamsPerManager, fallback: 3),
      5,
    );
    expect(server.requests, hasLength(2));
  });

  test('several calls share one request', () async {
    server.reply = rows([
      {'key': RemoteConfigKeys.maxTeamsPerManager, 'value': 3},
      {'key': RemoteConfigKeys.minorAgeThreshold, 'value': 15},
    ]);

    await service.getInt(RemoteConfigKeys.maxTeamsPerManager, fallback: 3);
    await service.getInt(RemoteConfigKeys.minorAgeThreshold, fallback: 15);
    await service.getInt(RemoteConfigKeys.minorAgeThreshold, fallback: 15);

    expect(server.requests, hasLength(1));
  });

  test('concurrent first calls share one in-flight request', () async {
    server.reply = rows([
      {'key': RemoteConfigKeys.maxTeamsPerManager, 'value': 3},
    ]);

    final results = await Future.wait([
      service.getInt(RemoteConfigKeys.maxTeamsPerManager, fallback: 1),
      service.getInt(RemoteConfigKeys.maxTeamsPerManager, fallback: 1),
    ]);

    expect(results, [3, 3]);
    expect(server.requests, hasLength(1));
  });

  test('invalidate drops the cache so the next call reloads', () async {
    server.reply = rows([
      {'key': RemoteConfigKeys.maxTeamsPerManager, 'value': 3},
    ]);
    await service.getInt(RemoteConfigKeys.maxTeamsPerManager, fallback: 1);

    server.reply = rows([
      {'key': RemoteConfigKeys.maxTeamsPerManager, 'value': 7},
    ]);
    service.invalidate();

    expect(
      await service.getInt(RemoteConfigKeys.maxTeamsPerManager, fallback: 1),
      7,
    );
    expect(server.requests, hasLength(2));
  });
}
