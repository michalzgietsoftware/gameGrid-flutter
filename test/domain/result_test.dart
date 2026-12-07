import 'package:flutter_test/flutter_test.dart';
import 'package:game_grid/domain/app_error.dart';
import 'package:game_grid/domain/result.dart';

void main() {
  group('Ok', () {
    test('when runs the ok branch with the value', () {
      const Result<int> result = Ok(3);

      final out = result.when(ok: (v) => 'ok $v', err: (e) => 'err');

      expect(out, 'ok 3');
    });

    test('valueOrNull returns the value', () {
      const Result<int> result = Ok(3);

      expect(result.valueOrNull, 3);
    });

    test('map transforms the value', () {
      const Result<int> result = Ok(3);

      final mapped = result.map((v) => v * 2);

      expect(mapped, isA<Ok<int>>());
      expect((mapped as Ok<int>).value, 6);
    });
  });

  group('Err', () {
    const error = NotFound();

    test('when runs the err branch with the error', () {
      const Result<int> result = Err(error);

      final out = result.when(ok: (v) => 'ok', err: (e) => e);

      expect(out, same(error));
    });

    test('valueOrNull is null', () {
      const Result<int> result = Err(error);

      expect(result.valueOrNull, isNull);
    });

    test('map keeps the same error and does not run the transform', () {
      const Result<int> result = Err(error);
      var calls = 0;

      final mapped = result.map((v) {
        calls++;
        return v * 2;
      });

      expect(calls, 0);
      expect(mapped, isA<Err<int>>());
      expect((mapped as Err<int>).error, same(error));
    });
  });
}
