import 'package:flutter_test/flutter_test.dart';
import 'package:game_grid/domain/staff_link_url.dart';

void main() {
  group('staffLinkUrl', () {
    test('puts the token in the fragment of /staff/claim', () {
      expect(
        staffLinkUrl('https://smyle.example', 'abc_DEF-123456789'),
        'https://smyle.example/staff/claim#t=abc_DEF-123456789',
      );
    });

    test('drops trailing slashes of the site URL', () {
      expect(
        staffLinkUrl('https://smyle.example//', 'abc_DEF-123456789'),
        'https://smyle.example/staff/claim#t=abc_DEF-123456789',
      );
    });
  });

  group('staffClaimTokenFromFragment', () {
    test('reads the t parameter of the fragment', () {
      expect(
        staffClaimTokenFromFragment('t=abc_DEF-123456789'),
        'abc_DEF-123456789',
      );
    });

    test(
      'is null for an empty fragment, a missing key or a malformed token',
      () {
        expect(staffClaimTokenFromFragment(''), isNull);
        expect(staffClaimTokenFromFragment('v=2'), isNull);
        expect(staffClaimTokenFromFragment('t='), isNull);
        expect(staffClaimTokenFromFragment('t=short'), isNull);
        expect(staffClaimTokenFromFragment('t=has space in it 1234'), isNull);
        expect(staffClaimTokenFromFragment('t=abc.def/ghi-1234567890'), isNull);
      },
    );
  });
}
