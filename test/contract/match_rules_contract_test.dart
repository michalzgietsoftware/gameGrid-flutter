import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

/// Checks the shared match rules vectors (S158) against the SQL constants in supabase/migrations. The SQL wins.
/// The Dart parser of S159 does not exist yet, so the tolerant reader is a small reference in this file; S159
/// replaces it with the real parser. Pure Dart: reads files only, no database.
void main() {
  final vectors = jsonDecode(
    File('test/contract/match_rules_v1_vectors.json').readAsStringSync(),
  ) as Map<String, dynamic>;
  final migrations =
      Directory('supabase/migrations')
          .listSync()
          .whereType<File>()
          .where((f) => f.path.endsWith('.sql'))
          .toList()
        ..sort((a, b) => a.path.compareTo(b.path));
  final sql = migrations.map((f) => f.readAsStringSync()).join('\n');

  final defaults = vectors['defaults'] as Map<String, dynamic>;
  final allowed = vectors['allowed'] as Map<String, dynamic>;

  /// Reference reader: null means unsupported, otherwise the effective rules.
  Map<String, dynamic>? read(Object? rules) {
    final out = Map<String, dynamic>.of(defaults);
    if (rules is! Map<String, dynamic>) return out;
    for (final entry in rules.entries) {
      final list = allowed[entry.key] as List<dynamic>?;
      if (list == null) {
        out[entry.key] = entry.value; // unknown key: ignored and kept
        continue;
      }
      final v = entry.value;
      if (v is num) {
        if (v != v.truncate()) return null;
        if (!list.contains(v.truncate())) return null;
        out[entry.key] = v.truncate();
      } else if (v is bool) {
        if (!list.contains(v)) return null;
        out[entry.key] = v;
      } else {
        return null;
      }
    }
    return out;
  }

  group('match rules vectors against the SQL constants (S158)', () {
    test('the defaults are the ones of match_rules_defaults()', () {
      final m = RegExp(
        r"create function public\.match_rules_defaults\(\)[\s\S]*?select '(\{.*?\})'::jsonb",
      ).allMatches(sql).last;
      expect(jsonDecode(m.group(1)!), defaults);
    });

    test('the allowed values are the ones of valid_match_rules', () {
      final start = sql.lastIndexOf('create function public.valid_match_rules');
      final body = sql.substring(start, sql.indexOf(r'$$;', start));
      final numeric = RegExp(r"\('(\w+)', array\[([\d, ]+)\]::numeric\[\]\)")
          .allMatches(body);
      final fromSql = <String, List<dynamic>>{
        for (final m in numeric)
          m.group(1)!: [
            for (final n in m.group(2)!.split(',')) int.parse(n.trim()),
          ],
      };
      // technical_timeouts: the allowed value false is checked on the line that names the key
      expect(
        RegExp(r"'technical_timeouts'[^\n]*'false'::jsonb").hasMatch(body),
        isTrue,
      );
      fromSql['technical_timeouts'] = [false];
      expect(fromSql, allowed.cast<String, dynamic>());
    });

    test('the reader cases give the expected outcome', () {
      for (final raw in vectors['reader_cases'] as List<dynamic>) {
        final c = raw as Map<String, dynamic>;
        final present = c['rules_present'] as bool;
        final result = read(present ? c['rules'] : null);
        switch (c['outcome']) {
          case 'defaults':
            expect(result, defaults, reason: c['name'] as String);
          case 'rules':
            expect(result, c['effective'], reason: c['name'] as String);
          case 'unsupported':
            expect(result, isNull, reason: c['name'] as String);
          default:
            fail('unknown outcome in ${c['name']}');
        }
      }
    });

    test('the result cases follow sets_to_win and match a raise template of the SQL', () {
      // the raise templates of the latest four-argument check_set_scores, with % as a number (the numbers are not
      // compared here: match_rules.test.sql compares each refused message exactly with check_set_scores)
      final start = sql.lastIndexOf(
        'create function check_set_scores(p_set_scores jsonb, p_home_score smallint, p_away_score smallint, p_rules jsonb)',
      );
      expect(start, greaterThan(-1));
      final body = sql.substring(start, sql.indexOf(r'$$;', start));
      final templates = [
        for (final m in RegExp(r"raise exception '([^']*)'").allMatches(body))
          RegExp(
            '^${m.group(1)!.split('%').map(RegExp.escape).join(r'\d+')}\$',
          ),
      ];
      expect(templates, isNotEmpty);
      final setPoints = defaults['set_points'] as int;
      final decidingPoints = defaults['deciding_set_points'] as int;
      for (final raw in vectors['result_cases'] as List<dynamic>) {
        final c = raw as Map<String, dynamic>;
        final n = c['sets_to_win'] as int;
        final sets = (c['sets'] as List<dynamic>).cast<List<dynamic>>();
        final home = c['home'] as int;
        final away = c['away'] as int;
        final fits =
            sets.length >= n &&
            sets.length <= 2 * n - 1 &&
            ((home == n && away < n) || (away == n && home < n));
        var valid = fits;
        for (var i = 0; valid && i < sets.length; i++) {
          final deciding = sets.length == 2 * n - 1 && i == sets.length - 1;
          final w = (sets[i][0] as int) > (sets[i][1] as int)
              ? sets[i][0] as int
              : sets[i][1] as int;
          valid = w >= (deciding ? decidingPoints : setPoints);
        }
        expect(valid, c['valid'], reason: c['name'] as String);
        if (c['valid'] == false) {
          final message = c['message'] as String;
          expect(
            templates.any((t) => t.hasMatch(message)),
            isTrue,
            reason: '${c['name']}: "$message" matches no raise template',
          );
        }
      }
    });
  });
}
