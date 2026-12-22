import 'package:flutter_test/flutter_test.dart';
import 'package:game_grid/domain/consent_texts.dart';

void main() {
  final format = RegExp(r'^(team-declaration|public-consent)-\d{4}-\d{2}$');

  test('TeamDeclaration.version is non-empty and in the versioned format', () {
    expect(TeamDeclaration.version, isNotEmpty);
    expect(TeamDeclaration.version, startsWith('team-declaration-'));
    expect(format.hasMatch(TeamDeclaration.version), isTrue);
  });

  test(
    'PublicConsentText.version is non-empty and in the versioned format',
    () {
      expect(PublicConsentText.version, isNotEmpty);
      expect(PublicConsentText.version, startsWith('public-consent-'));
      expect(format.hasMatch(PublicConsentText.version), isTrue);
    },
  );
}
