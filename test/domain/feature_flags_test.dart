import 'package:flutter_test/flutter_test.dart';
import 'package:game_grid/domain/app_env.dart';
import 'package:game_grid/domain/feature_flags.dart';

/// Reads one flag by its legacy name, so the table below stays readable.
typedef _Flag = bool Function(FeatureFlags flags);

final _flags = <String, _Flag>{
  'auth.registerAccount': (f) => f.registerAccount,
  'league.deleteLeague': (f) => f.deleteLeague,
  'league.lifecycle': (f) => f.lifecycle,
  'match.detailPages': (f) => f.detailPages,
};

void main() {
  // Table: environment x flag. Known environments have every flag on (lifecycle and
  // detailPages by decision 0003); an unknown environment (null) has every flag off.
  final expected = <AppEnv?, bool>{
    AppEnv.local: true,
    AppEnv.integration: true,
    AppEnv.prod: true,
    null: false,
  };

  for (final env in expected.entries) {
    group('env ${env.key?.name ?? 'unknown'}', () {
      final flags = FeatureFlags.forEnv(env.key);
      for (final flag in _flags.entries) {
        test('${flag.key} is ${env.value ? 'on' : 'off'}', () {
          expect(flag.value(flags), env.value);
        });
      }
    });
  }

  test('allOn and allOff set every flag', () {
    const on = FeatureFlags.allOn();
    const off = FeatureFlags.allOff();
    for (final flag in _flags.values) {
      expect(flag(on), isTrue);
      expect(flag(off), isFalse);
    }
  });
}
