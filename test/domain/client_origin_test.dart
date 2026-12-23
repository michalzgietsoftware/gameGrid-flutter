import 'package:flutter_test/flutter_test.dart';
import 'package:game_grid/domain/client_origin.dart';

void main() {
  group('ClientOrigin.parse', () {
    test('volleyref parses to volleyref', () {
      expect(ClientOrigin.parse('volleyref'), ClientOrigin.volleyref);
    });

    test('missing, empty and blank values are null', () {
      expect(ClientOrigin.parse(null), isNull);
      expect(ClientOrigin.parse(''), isNull);
      expect(ClientOrigin.parse(' '), isNull);
    });

    test('unknown values are null (the plain web flow)', () {
      expect(ClientOrigin.parse('unknown'), isNull);
      expect(ClientOrigin.parse('gamegrid'), isNull);
      expect(ClientOrigin.parse('VolleyRef'), isNull);
      expect(ClientOrigin.parse('volleyref '), isNull);
      expect(ClientOrigin.parse('volleyref,other'), isNull);
    });
  });

  test('the query key is client', () {
    expect(ClientOrigin.queryKey, 'client');
  });

  test('the brand name is VolleyRef and is not translated', () {
    expect(ClientOrigin.volleyref.brandName, 'VolleyRef');
  });
}
