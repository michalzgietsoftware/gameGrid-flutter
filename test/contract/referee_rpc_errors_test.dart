import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

/// Checks the RPC error texts of the referee contract (S111, contract sections 3 and 7) against the migrations.
/// The SQL wins: each RPC is read from its LAST definition in filename order, the same one the database runs.
/// Pure Dart: reads files only, no network, no database.
void main() {
  final vectors = jsonDecode(
    File('test/contract/referee_rpc_errors_vectors.json').readAsStringSync(),
  ) as Map<String, dynamic>;
  final migrations =
      Directory('supabase/migrations')
          .listSync()
          .whereType<File>()
          .where((f) => f.path.endsWith('.sql'))
          .toList()
        ..sort((a, b) => a.path.compareTo(b.path));
  final sql = migrations.map((f) => f.readAsStringSync()).join('\n');

  /// The text of the last `create [or replace] function <name>(` up to the closing `$$;`.
  String bodyOf(String name) {
    final header = RegExp(
      'create\\s+(or\\s+replace\\s+)?function\\s+(public\\.)?$name\\s*\\(',
    );
    final found = header.allMatches(sql).toList();
    expect(
      found,
      isNotEmpty,
      reason: 'no definition of $name in the migrations',
    );
    final start = found.last.start;
    final end = sql.indexOf(r'$$;', start);
    expect(end, greaterThan(start), reason: 'no end of the body of $name');
    return sql.substring(start, end + 3);
  }

  void checkRaised(
    String name,
    List<String> bodies,
    Map<String, dynamic> raised,
  ) {
    final lines = bodies.expand((b) => b.split('\n')).toList();
    final message = raised['message'] as String;
    final sqlstate = raised['sqlstate'] as String;
    final raiseLines = lines
        .where((l) => l.contains("raise exception '$message'"))
        .toList();
    expect(raiseLines, isNotEmpty, reason: '$name raises "$message"');
    for (final line in raiseLines) {
      if (sqlstate == 'P0001') {
        expect(
          line.contains('errcode'),
          isFalse,
          reason: '$name "$message" has the default P0001 (line: $line)',
        );
      } else {
        expect(
          line.contains("errcode = '$sqlstate'"),
          isTrue,
          reason: '$name "$message" has SQLSTATE $sqlstate (line: $line)',
        );
      }
    }
  }

  group('referee RPC error texts (S111)', () {
    final rpcs = vectors['rpcs'] as Map<String, dynamic>;
    final helpers = vectors['helpers'] as Map<String, dynamic>;

    test('every error text of the vector file appears in the migrations', () {
      final texts = <String>{};
      for (final entry in [...rpcs.values, ...helpers.values]) {
        final e = entry as Map<String, dynamic>;
        for (final t in (e['returned'] as List<dynamic>? ?? const [])) {
          texts.add(t as String);
        }
        for (final r in (e['raised'] as List<dynamic>? ?? const [])) {
          texts.add((r as Map<String, dynamic>)['message'] as String);
        }
      }
      expect(texts, isNotEmpty);
      for (final t in texts) {
        expect(
          sql.contains("'$t'"),
          isTrue,
          reason: 'the text "$t" is not in supabase/migrations',
        );
      }
    });

    for (final entry in rpcs.entries) {
      test(
        '${entry.key}: returned and raised texts are in its latest definition',
        () {
          final e = entry.value as Map<String, dynamic>;
          final bodies = [
            bodyOf(entry.key),
            for (final c in (e['calls'] as List<dynamic>? ?? const []))
              bodyOf(c as String),
          ];
          for (final t in (e['returned'] as List<dynamic>? ?? const [])) {
            expect(
              bodies.any((b) => b.contains("'$t'")),
              isTrue,
              reason: '${entry.key} returns "$t"',
            );
          }
          for (final r in (e['raised'] as List<dynamic>? ?? const [])) {
            checkRaised(entry.key, bodies, r as Map<String, dynamic>);
          }
        },
      );
    }

    for (final entry in helpers.entries) {
      test(
        'helper ${entry.key}: raised texts are in its latest definition',
        () {
          final e = entry.value as Map<String, dynamic>;
          for (final r in (e['raised'] as List<dynamic>)) {
            checkRaised(entry.key, [
              bodyOf(entry.key),
            ], r as Map<String, dynamic>);
          }
        },
      );
    }
  });
}
