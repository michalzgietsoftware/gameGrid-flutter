import 'package:flutter_test/flutter_test.dart';
import 'package:game_grid/router/auth_guard.dart';

void main() {
  group('safeRedirectPath accepts in-app paths', () {
    for (final raw in [
      '/dashboard',
      '/leagues/abc?tab=teams',
      '/matches/9f1c',
      '/policies/volleyref/pl',
    ]) {
      test(raw, () => expect(safeRedirectPath(raw), raw));
    }
  });

  group('safeRedirectPath rejects anything else', () {
    final rejected = <String, String?>{
      'protocol-relative //evil.com': '//evil.com',
      'absolute https://evil.com': 'https://evil.com',
      'backslash /\\evil.com': '/\\evil.com',
      'javascript scheme': 'javascript:alert(1)',
      'encoded protocol-relative /%2F%2Fevil.com': '/%2F%2Fevil.com',
      'encoded backslash /%5Cevil.com': '/%5Cevil.com',
      'empty': '',
      'null': null,
      'no leading slash': 'dashboard',
      'over 512 characters': '/${'a' * 512}',
      'newline control character': '/dashboard\n',
      'tab control character': '/dash\tboard',
      'space': '/dash board',
      'encoded space': '/dash%20board',
      'DEL character': '/dash\u007Fboard',
      'login itself': '/login',
      'login with query': '/login?redirect=/login',
      'encoded login path': '/%6Cogin',
      'malformed percent escape': '/%E0%A4%A',
    };
    rejected.forEach((name, raw) {
      test(name, () => expect(safeRedirectPath(raw), isNull));
    });

    test('exactly 512 characters is accepted', () {
      final raw = '/${'a' * 511}';
      expect(raw.length, 512);
      expect(safeRedirectPath(raw), raw);
    });
  });
}
