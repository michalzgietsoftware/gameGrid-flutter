import 'package:flutter_test/flutter_test.dart';
import 'package:game_grid/services/supabase_provider.dart';
import 'package:mocktail/mocktail.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

class _MockSupabaseClient extends Mock implements SupabaseClient {}

void main() {
  test('exposes the injected client', () {
    final client = _MockSupabaseClient();
    final provider = SupabaseProvider(client: client);

    expect(provider.client, same(client));
  });
}
