import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

/// Hex colour literals live only in `lib/design/palette.dart`. Every other
/// file reads colours through `AppColors` or the palette classes.
///
/// Exceptions: none. Generated l10n code is outside lib/design and has no colours.
void main() {
  final hexLiteral = RegExp(r'Color\(\s*0x', multiLine: true);

  test('no Color(0x...) literal outside lib/design/palette.dart', () {
    final offenders = <String>[];
    for (final file in Directory('lib').listSync(recursive: true)) {
      if (file is! File || !file.path.endsWith('.dart')) continue;
      final path = file.path.replaceAll(r'\', '/');
      if (path.endsWith('lib/design/palette.dart')) continue;
      if (path.contains('/l10n/generated/')) continue;
      if (hexLiteral.hasMatch(file.readAsStringSync())) offenders.add(path);
    }
    expect(offenders, isEmpty);
  });

  test('ColorScheme.fromSeed is not used anywhere in lib', () {
    final offenders = <String>[];
    for (final file in Directory('lib').listSync(recursive: true)) {
      if (file is! File || !file.path.endsWith('.dart')) continue;
      if (file.readAsStringSync().contains('fromSeed')) {
        offenders.add(file.path);
      }
    }
    expect(offenders, isEmpty);
  });
}
