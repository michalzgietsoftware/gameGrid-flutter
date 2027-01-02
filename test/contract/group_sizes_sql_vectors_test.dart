import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:game_grid/domain/tournament/group_sizes.dart';

/// S157 hand-over: the SQL `tournament_group_sizes` must agree with `group_sizes_vectors.json`.
/// pgTAP cannot read the JSON, so `supabase/tests/tournament_group_sizes_vectors.test.sql` holds the cases
/// between two markers; this test proves that block equals the JSON (a changed case fails here until the
/// block is regenerated) and that the Dart rule gives the same outcome for every case.
void main() {
  final cases =
      (jsonDecode(
            File('test/contract/group_sizes_vectors.json').readAsStringSync(),
          ) as Map<String, dynamic>)['cases']
          as List<dynamic>;

  test('the pgTAP vector block equals group_sizes_vectors.json', () {
    final sql = File('supabase/tests/tournament_group_sizes_vectors.test.sql')
        .readAsStringSync();
    final match = RegExp(
      r'-- vectors:begin\n(.*)\n-- vectors:end',
      dotAll: true,
    ).firstMatch(sql);
    expect(match, isNotNull, reason: 'the markers are missing');
    final expected = [
      for (final c in cases.cast<Map<String, dynamic>>())
        '  (${c['teams']}, ${c['groups']}, '
            "${c.containsKey('sizes') ? "'{${(c['sizes'] as List).join(',')}}'" : 'null'})",
    ].join(',\n');
    expect(match!.group(1), expected);
    expect(sql, contains("'all ${cases.length} vectors are loaded'"));
  });

  test('the Dart rule agrees with every vector', () {
    for (final c in cases.cast<Map<String, dynamic>>()) {
      final result = groupSizes(c['teams'] as int, c['groups'] as int);
      if (c.containsKey('sizes')) {
        expect(result, isA<GroupSizesOk>(), reason: '$c');
        expect((result as GroupSizesOk).sizes, c['sizes'], reason: '$c');
      } else {
        expect(result, isA<GroupSizesRefused>(), reason: '$c');
      }
    }
  });
}
