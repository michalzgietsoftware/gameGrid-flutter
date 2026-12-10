import 'package:flutter_test/flutter_test.dart';
import 'package:game_grid/domain/app_error.dart';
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

  group('report (S52 hooks)', () {
    late int expired;
    late int network;
    late SupabaseProvider provider;

    setUp(() {
      expired = 0;
      network = 0;
      provider = SupabaseProvider(client: _MockSupabaseClient())
        ..onUnauthenticated = (() => expired++)
        ..onNetworkFailure = (() => network++);
    });

    test('Unauthenticated calls onUnauthenticated and is returned', () {
      final error = provider.report(const Unauthenticated());
      expect(error, isA<Unauthenticated>());
      expect(expired, 1);
    });

    test('endsSession false keeps Unauthenticated away from the session', () {
      final error = provider.report(
        const Unauthenticated(),
        endsSession: false,
      );
      expect(error, isA<Unauthenticated>());
      expect(expired, 0);
    });

    test('Network calls onNetworkFailure and does not end the session', () {
      provider.report(const Network());
      expect(network, 1);
      expect(expired, 0);
    });

    test('other errors call neither hook', () {
      provider.report(const Forbidden());
      expect(network, 0);
      expect(expired, 0);
    });
  });
}
