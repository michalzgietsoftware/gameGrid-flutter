import 'package:flutter_test/flutter_test.dart';
import 'package:game_grid/domain/validators/auth_validators.dart';

void main() {
  group('AuthValidators.email', () {
    for (final valid in [
      'player@example.com',
      'first.last+tag@sub.example.co',
      "o'brien@example.pl",
      'a_b-c@my-domain.org',
      '  player@example.com  ',
    ]) {
      test('accepts "$valid"', () {
        expect(AuthValidators.email(valid), isNull);
      });
    }

    test('empty and blank input are required', () {
      expect(AuthValidators.email(''), AuthFieldError.emailRequired);
      expect(AuthValidators.email('   '), AuthFieldError.emailRequired);
    });

    for (final invalid in [
      'no-at-sign',
      '@example.com',
      'player@',
      'player@example',
      'player@example.c',
      'player@@example.com',
      'pl ayer@example.com',
      'player@exa mple.com',
      'player@example..com',
      '.player@example.com',
      'pla..yer@example.com',
      'player@-example.com',
    ]) {
      test('rejects "$invalid"', () {
        expect(AuthValidators.email(invalid), AuthFieldError.emailInvalid);
      });
    }
  });

  group('AuthValidators.loginPassword', () {
    test('empty password is required', () {
      expect(AuthValidators.loginPassword(''), AuthFieldError.passwordRequired);
    });

    test('any non-empty password passes, however short', () {
      expect(AuthValidators.loginPassword('a'), isNull);
      expect(AuthValidators.loginPassword('  '), isNull);
    });
  });

  group('AuthValidators.currentPassword (change password)', () {
    test('empty is required, any non-empty value is accepted', () {
      expect(
        AuthValidators.currentPassword(''),
        AuthFieldError.currentPasswordRequired,
      );
      expect(AuthValidators.currentPassword('x'), isNull);
    });
  });

  group('AuthValidators.password (register)', () {
    test('empty password is required, before the length rule', () {
      expect(AuthValidators.password(''), AuthFieldError.passwordRequired);
    });

    test('fewer than 8 characters is too short', () {
      expect(AuthValidators.password('a'), AuthFieldError.passwordTooShort);
      expect(
        AuthValidators.password('1234567'),
        AuthFieldError.passwordTooShort,
      );
    });

    test('exactly 8 characters passes', () {
      expect(AuthValidators.password('12345678'), isNull);
    });

    test('whitespace counts as characters', () {
      expect(AuthValidators.password('        '), isNull);
    });
  });

  group('AuthValidators.confirmPassword', () {
    test('empty confirmation is required', () {
      expect(
        AuthValidators.confirmPassword('secret123', ''),
        AuthFieldError.confirmRequired,
      );
    });

    test('a different confirmation is a mismatch', () {
      expect(
        AuthValidators.confirmPassword('secret123', 'secret124'),
        AuthFieldError.passwordsMismatch,
      );
    });

    test('equal values pass, compared as typed', () {
      expect(AuthValidators.confirmPassword('secret123', 'secret123'), isNull);
      expect(
        AuthValidators.confirmPassword('secret123', 'secret123 '),
        AuthFieldError.passwordsMismatch,
      );
    });
  });
}
