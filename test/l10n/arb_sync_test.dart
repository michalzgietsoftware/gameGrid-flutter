import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

/// Reads an ARB file as a map of message key to value (`@`-prefixed metadata included).
Map<String, dynamic> readArb(String path) {
  return jsonDecode(File(path).readAsStringSync()) as Map<String, dynamic>;
}

/// Message keys only: skips `@@locale` and the `@key` description entries.
Set<String> messageKeys(Map<String, dynamic> arb) {
  return arb.keys.where((k) => !k.startsWith('@')).toSet();
}

/// Placeholder names used in a message, e.g. `{field}` or `{count, plural, ...}`.
Set<String> placeholdersIn(String message) {
  return RegExp(r'\{(\w+)[,}]')
      .allMatches(message)
      .map((m) => m.group(1)!)
      .toSet();
}

void main() {
  const enPath = 'lib/l10n/app_en.arb';
  const plPath = 'lib/l10n/app_pl.arb';

  final en = readArb(enPath);
  final pl = readArb(plPath);

  test('EN and PL have identical message keys', () {
    final enKeys = messageKeys(en);
    final plKeys = messageKeys(pl);

    expect(plKeys.difference(enKeys), isEmpty, reason: 'keys only in $plPath');
    expect(
      enKeys.difference(plKeys),
      isEmpty,
      reason: 'keys missing from $plPath',
    );
  });

  test('EN and PL use identical placeholder names per key', () {
    for (final key in messageKeys(en)) {
      final enValue = en[key];
      final plValue = pl[key];
      if (plValue is! String || enValue is! String) continue;

      expect(
        placeholdersIn(plValue),
        placeholdersIn(enValue),
        reason: 'placeholders differ for "$key"',
      );
    }
  });

  test('every EN message has a non-empty @key description', () {
    for (final key in messageKeys(en)) {
      final meta = en['@$key'];
      expect(meta, isA<Map<String, dynamic>>(), reason: 'no @$key entry');
      final description = (meta as Map<String, dynamic>)['description'];
      expect(
        description is String && description.trim().isNotEmpty,
        isTrue,
        reason: '@$key has no description',
      );
    }
  });
}
