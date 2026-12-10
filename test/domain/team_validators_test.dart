import 'package:flutter_test/flutter_test.dart';
import 'package:game_grid/domain/validators/team_validators.dart';

void main() {
  group('validateTeamName (RULE-STR)', () {
    final cases = <(String, TeamFieldCode?)>[
      ('', TeamFieldCode.required),
      ('   ', TeamFieldCode.required),
      ('\t\n', TeamFieldCode.required),
      ('A', null),
      ('  Lions  ', null),
      ('a' * 99, null),
      ('a' * 100, null),
      ('a' * 101, TeamFieldCode.tooLong),
      // 100 characters after trimming is still valid, even with padding.
      ('  ${'a' * 100}  ', null),
      ('  ${'a' * 101}  ', TeamFieldCode.tooLong),
      // Counted in characters, not bytes.
      ('ż' * 100, null),
      ('ż' * 101, TeamFieldCode.tooLong),
    ];
    for (final (input, expected) in cases) {
      test('${input.length} chars (trimmed) -> $expected', () {
        expect(validateTeamName(input), expected);
      });
    }

    test('the limit is 100', () {
      expect(maxTeamNameLength, 100);
    });
  });

  group('validateLogoUrl (RULE-LOGO)', () {
    final cases = <(String, TeamFieldCode?)>[
      ('', null),
      ('   ', null),
      ('https://example.com/logo.png', null),
      ('http://example.com/logo.png', null),
      ('  https://example.com/a.png  ', null),
      ('https://example.com', null),
      ('example.com/logo.png', TeamFieldCode.invalidUrl),
      ('/logo.png', TeamFieldCode.invalidUrl),
      ('ftp://example.com/logo.png', TeamFieldCode.invalidUrl),
      ('javascript:alert(1)', TeamFieldCode.invalidUrl),
      ('https://', TeamFieldCode.invalidUrl),
      ('https:///logo.png', TeamFieldCode.invalidUrl),
      ('not a url', TeamFieldCode.invalidUrl),
    ];
    for (final (input, expected) in cases) {
      test('"$input" -> $expected', () {
        expect(validateLogoUrl(input), expected);
      });
    }
  });
}
