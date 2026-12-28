import 'package:flutter_test/flutter_test.dart';
import 'package:game_grid/domain/app_error.dart';
import 'package:game_grid/domain/result.dart';
import 'package:game_grid/models/account_role.dart';
import 'package:game_grid/services/supabase/supabase_account_role_service.dart';
import 'package:game_grid/services/supabase_provider.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../helpers/stub_http_server.dart';

/// SupabaseAccountRoleService (S138) on the loopback stub: the RPC path and the mapped roles.
void main() {
  late StubHttpServer server;
  late SupabaseClient client;
  late SupabaseAccountRoleService service;

  setUp(() async {
    server = StubHttpServer();
    await server.start();
    client = SupabaseClient(server.url, 'anon-key');
    service = SupabaseAccountRoleService(
      provider: SupabaseProvider(client: client),
    );
  });

  tearDown(() async {
    await client.dispose();
    await server.stop();
  });

  test('myRoles calls my_account_roles and maps the wire names', () async {
    server.reply = const StubReply(200, [
      'organizer',
      'team_owner',
      'statistician',
    ]);

    final result = await service.myRoles();

    final request = server.single();
    expect(request.path, '/rest/v1/rpc/my_account_roles');
    expect((result as Ok<Set<AccountRole>>).value, {
      AccountRole.organizer,
      AccountRole.teamOwner,
      AccountRole.statistician,
    });
  });

  test('an unknown role is skipped, not an error', () async {
    server.reply = const StubReply(200, ['referee', 'future_role']);

    final result = await service.myRoles();

    expect((result as Ok<Set<AccountRole>>).value, {AccountRole.referee});
  });

  test('an empty array is an empty set', () async {
    server.reply = const StubReply(200, <String>[]);

    final result = await service.myRoles();

    expect((result as Ok<Set<AccountRole>>).value, isEmpty);
  });

  test('a refused call maps through the generic mapper', () async {
    server.reply = const StubReply(401, {
      'code': 'PGRST301',
      'message': 'JWT expired',
      'details': null,
      'hint': null,
    });

    final result = await service.myRoles();

    expect((result as Err<Set<AccountRole>>).error, isA<Unauthenticated>());
  });
}
