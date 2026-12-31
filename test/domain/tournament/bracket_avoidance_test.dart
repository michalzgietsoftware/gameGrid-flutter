import 'package:flutter_test/flutter_test.dart';
import 'package:game_grid/domain/tournament/bracket.dart';
import 'package:game_grid/domain/tournament/bracket_builder.dart';
import 'package:game_grid/domain/tournament/qualification.dart';

/// Seeds in tier order: all rank 1, then all rank 2 ... of [groups] groups (A, B, ...), `q` tiers,
/// then `k` best next-placed teams of tier q + 1, from the first groups or [fromEnd] from the last.
/// Team ids are `A1`, `B2`, ... Group sizes do not reach the builder, only the group count.
List<SeedEntry> groupSeeds(
  int groups,
  int q, {
  int k = 0,
  bool fromEnd = false,
}) {
  String name(int g) => String.fromCharCode(65 + g);
  return [
    for (var rank = 1; rank <= q; rank++)
      for (var g = 0; g < groups; g++)
        SeedEntry(teamId: '${name(g)}$rank', source: 'group:${name(g)}:$rank'),
    for (var i = 1; i <= k; i++)
      SeedEntry(
        teamId: '${name(fromEnd ? groups - i : i - 1)}${q + 1}',
        source: 'best:${q + 1}:$i',
      ),
  ];
}

String groupOfId(String id) => id.substring(0, 1);

/// Round-1 node position of every team.
Map<String, int> firstRoundPositions(Bracket b) => {
  for (final n in b.nodes.where((n) => n.round == 1))
    for (final t in [n.homeTeamId, n.awayTeamId]) ?t: n.position,
};

/// The broken same-group rules: round-1 pairs from one group, and groups whose two best
/// (the first two of [seeds] from that group) sit in one half.
({int pairs, int halves}) clashes(
  Bracket b,
  List<SeedEntry> seeds, [
  String? Function(String) groupOf = groupOfId,
]) {
  final pos = firstRoundPositions(b);
  var pairs = 0;
  for (final n in b.nodes.where((n) => n.round == 1 && !n.isBye)) {
    if (groupOf(n.homeTeamId!) == groupOf(n.awayTeamId!)) pairs++;
  }
  final byGroup = <String?, List<String>>{};
  for (final s in seeds) {
    byGroup.putIfAbsent(groupOf(s.teamId), () => []).add(s.teamId);
  }
  var halves = 0;
  for (final ids in byGroup.values.where((ids) => ids.length >= 2)) {
    if ((pos[ids[0]]! <= b.size ~/ 4) == (pos[ids[1]]! <= b.size ~/ 4)) {
      halves++;
    }
  }
  return (pairs: pairs, halves: halves);
}

int clashCount(Bracket b, List<SeedEntry> seeds) {
  final c = clashes(b, seeds);
  return c.pairs + c.halves;
}

void expectByesOnTopSeeds(Bracket b, List<SeedEntry> seeds) {
  final top = {for (var i = 0; i < b.size - seeds.length; i++) seeds[i].source};
  final byeSources = {
    for (final n in b.nodes.where((n) => n.round == 1 && n.isBye))
      n.homeSource == byeSource ? n.awaySource : n.homeSource,
  };
  expect(byeSources, top);
}

/// Test oracle, independent of the builder's search: whether a seeding without a same-group
/// round-1 pair and with the two best of each group in opposite halves exists within the allowed
/// moves (seeds 1 and 2 fixed; another seed only to a plain position of its rank tier and bye
/// status). For [groupSeeds] input, where the members of a group all have distinct classes.
///
/// Positions of one half, one class and one opponent class are interchangeable, so each group
/// only picks such a type per member; a type of `m` pairs between two classes can pair two
/// groups' teams apart unless a group puts both its members there and `m == 1` (Hall). The
/// groups then must fill every type exactly: a search over groups with memo and symmetry.
bool clashFreeSeedingExists(List<SeedEntry> seeds) {
  final q = seeds.length;
  var size = 2;
  while (size < q) {
    size *= 2;
  }
  final order = seedingOrder(size);
  final plain = [for (final s in order) s <= q ? s - 1 : -1];
  final posOf = {for (var p = 0; p < size; p++) plain[p]: p};
  int tier(String source) =>
      int.parse(source.split(':')[source[0] == 'b' ? 1 : 2]);
  String classOf(int s) =>
      s < 2 ? 'pin$s' : '${tier(seeds[s].source)}/${plain[posOf[s]! ^ 1] < 0}';
  final types = <(bool, String, String)>[];
  final cap = <int>[];
  for (var p = 0; p < size; p++) {
    if (plain[p] < 0) continue;
    final o = plain[p ^ 1];
    final t = (p < size ~/ 2, classOf(plain[p]), o < 0 ? 'bye' : classOf(o));
    final i = types.indexOf(t);
    if (i >= 0) {
      cap[i]++;
    } else {
      types.add(t);
      cap.add(1);
    }
  }
  final members = <String, List<int>>{};
  for (var s = 0; s < q; s++) {
    members.putIfAbsent(groupOfId(seeds[s].teamId), () => []).add(s);
  }
  List<List<int>> configsOf(List<int> m) {
    var configs = <List<int>>[[]];
    for (final s in m) {
      configs = [
        for (final c in configs)
          for (var t = 0; t < types.length; t++)
            if (types[t].$2 == classOf(s)) [...c, t],
      ];
    }
    bool valid(List<int> c) {
      if (c.length >= 2 && types[c[0]].$1 == types[c[1]].$1) return false;
      for (var a = 0; a < c.length; a++) {
        for (var b = a + 1; b < c.length; b++) {
          final (ta, tb) = (types[c[a]], types[c[b]]);
          final onePair = ta.$1 == tb.$1 && ta.$2 == tb.$3 && ta.$3 == tb.$2;
          if (onePair && cap[c[a]] == 1) return false;
        }
      }
      return true;
    }

    return configs.where(valid).toList();
  }

  final groups = members.values.toList();
  final shape = [for (final m in groups) m.map(classOf).join(',')];
  final configs = [for (final m in groups) configsOf(m)];
  if (configs.any((c) => c.isEmpty)) return false;
  final byFewest = List.generate(groups.length, (i) => i)
    ..sort((a, b) {
      final c = configs[a].length.compareTo(configs[b].length);
      return c != 0 ? c : shape[a].compareTo(shape[b]);
    });
  final used = List<int>.filled(types.length, 0);
  final failed = <String>{};
  bool fill(int i, int from) {
    if (i == byFewest.length) return true;
    final key = '$i:$from:$used';
    if (failed.contains(key)) return false;
    final g = byFewest[i];
    final sameNext =
        i + 1 < byFewest.length && shape[byFewest[i + 1]] == shape[g];
    for (var c = from; c < configs[g].length; c++) {
      final config = configs[g][c];
      for (final t in config) {
        used[t]++;
      }
      final fits = config.every((t) => used[t] <= cap[t]);
      final done = fits && fill(i + 1, sameNext ? c : 0);
      for (final t in config) {
        used[t]--;
      }
      if (done) return true;
    }
    failed.add(key);
    return false;
  }

  return fill(0, 0);
}

void main() {
  test('groups 4, 4, 4, 3 with q = 2 (4 groups)', () {
    final seeds = groupSeeds(4, 2);
    final b = buildBracket(seeds, groupOf: groupOfId);
    expect(b.size, 8);
    expect(clashCount(b, seeds), 0);
  });

  test('works from the source codes alone', () {
    final seeds = groupSeeds(4, 2);
    expect(clashCount(buildBracket(seeds), seeds), 0);
  });

  test('groups 5, 5, 5 with q = 2, k = 2', () {
    final seeds = groupSeeds(3, 2, k: 2);
    final b = buildBracket(seeds, groupOf: groupOfId);
    expect(b.size, 8);
    expect(clashCount(b, seeds), 0);
  });

  test('q = 3: the halves rule holds for the two best of each group', () {
    for (final g in [3, 4, 15]) {
      final seeds = groupSeeds(g, 3);
      final b = buildBracket(seeds, groupOf: groupOfId);
      expect(clashes(b, seeds).halves, 0, reason: 'g=$g');
      expect(clashes(b, seeds).pairs, 0, reason: 'g=$g');
    }
  });

  test('no clash where the builder used to keep one', () {
    for (final (g, q, k, fromEnd) in [
      (16, 2, 0, false),
      (15, 3, 0, false),
      (16, 4, 0, false),
      (12, 1, 11, false),
      (16, 2, 2, true),
      (7, 3, 5, false),
      (13, 3, 0, false),
    ]) {
      final seeds = groupSeeds(g, q, k: k, fromEnd: fromEnd);
      final b = buildBracket(seeds, groupOf: groupOfId);
      expect(clashCount(b, seeds), 0, reason: 'g=$g q=$q k=$k');
    }
  });

  List<String> firstRoundPairs(Bracket b) => [
    for (final n in b.nodes.where((n) => n.round == 1))
      '${n.homeTeamId}-${n.awayTeamId}',
  ];

  test('of a clash the lower seed moves, the winners keep their places', () {
    // Plain: A1 bye, D1 v A2, B1 bye, C1 v B2: A2 and B2 sit in their winner's half.
    final b = buildBracket(groupSeeds(4, 1, k: 2), groupOf: groupOfId);
    expect(firstRoundPairs(b), ['A1-null', 'D1-B2', 'B1-null', 'C1-A2']);
  });

  test('a moved seed takes the place of the nearest lower seed first', () {
    // Plain: A1-D2 D1-A2 B1-C2 C1-B2. A2 (seed 5) leaves A1's half for B2's (seed 6) place.
    final b = buildBracket(groupSeeds(4, 2), groupOf: groupOfId);
    expect(firstRoundPairs(b), ['A1-B2', 'D1-C2', 'B1-D2', 'C1-A2']);
  });

  test('forced clashes stay and the byes stay', () {
    for (final (g, q, k, fromEnd, why) in [
      (2, 1, 1, true, 'A1 has the bye, so B1 v B2'),
      (4, 2, 1, true, 'D2 v D3: the byes stay against the top seeds'),
      (3, 1, 1, false, 'A1 v A2: seeds 1 and 2 stay, A2 is the only tier 2'),
    ]) {
      final seeds = groupSeeds(g, q, k: k, fromEnd: fromEnd);
      final b = buildBracket(seeds, groupOf: groupOfId);
      expect(clashCount(b, seeds), greaterThan(0), reason: why);
      expect(clashFreeSeedingExists(seeds), isFalse, reason: why);
      expectByesOnTopSeeds(b, seeds);
    }
  });

  test('a forced clash is a round-1 pair rather than a halves clash', () {
    // Not a qualifiers() shape: the plain seeding breaks the halves rule (A2 and A3 in one
    // half); avoiding it costs round-1 pairs, and a halves clash outweighs every pair clash.
    const groupOfTeam = {
      't1': 'B', 't2': 'A', 't3': 'A', 't4': 'A', //
      't5': 'B', 't6': 'B', 't7': 'B', 't8': 'B',
    };
    final seeds = [
      for (final (i, tier) in const [(1, 1), (2, 2), (3, 3), (4, 3), (5, 3)])
        SeedEntry(teamId: 't$i', source: 'best:$tier:$i'),
      for (final i in const [6, 7, 8])
        SeedEntry(teamId: 't$i', source: 'best:4:$i'),
    ];
    final b = buildBracket(seeds, groupOf: (id) => groupOfTeam[id]);
    final c = clashes(b, seeds, (id) => groupOfTeam[id]);
    expect((c.pairs, c.halves), (3, 0));
  });

  test(
    'when a clash is forced, the fewest-clash pass still lowers the count',
    () {
      // Plain seeding: (pairs: 1, halves: 16), and no clash-free seeding exists within the moves.
      final seeds = groupSeeds(16, 2, k: 1, fromEnd: true);
      final b = buildBracket(seeds, groupOf: groupOfId);
      expect(clashes(b, seeds), (pairs: 1, halves: 0));
      expect(clashFreeSeedingExists(seeds), isFalse);
    },
  );

  test(
    'every group option: byes and seeds 1 and 2 stay, no avoidable clash',
    () {
      for (final fromEnd in [false, true]) {
        for (var g = 2; g <= 16; g++) {
          for (var q = 1; q <= 4; q++) {
            for (var k = 0; k < g && g * q + k <= 64; k++) {
              final seeds = groupSeeds(g, q, k: k, fromEnd: fromEnd);
              final b = buildBracket(seeds, groupOf: groupOfId);
              final why = 'g=$g q=$q k=$k fromEnd=$fromEnd';
              expectByesOnTopSeeds(b, seeds);
              final pos = firstRoundPositions(b);
              expect(pos[seeds[0].teamId], 1, reason: why);
              expect(pos[seeds[1].teamId], b.size ~/ 4 + 1, reason: why);
              if (clashCount(b, seeds) > 0) {
                expect(clashFreeSeedingExists(seeds), isFalse, reason: why);
              }
            }
          }
        }
      }
    },
  );

  test('the oracle finds the seedings the builder finds', () {
    for (final (g, q, k) in [(4, 2, 0), (3, 2, 2), (16, 2, 0), (12, 1, 11)]) {
      expect(clashFreeSeedingExists(groupSeeds(g, q, k: k)), isTrue);
    }
  });

  test('one group (playoff) keeps the plain pairing', () {
    final seeds = [
      for (var i = 1; i <= 8; i++) SeedEntry(teamId: 'A$i', source: 'table:$i'),
    ];
    final b = buildBracket(seeds, groupOf: (_) => 'A');
    final plain = buildBracket(seeds);
    expect(
      [for (final n in b.nodes) (n.homeTeamId, n.awayTeamId)],
      [for (final n in plain.nodes) (n.homeTeamId, n.awayTeamId)],
    );
    expect(b.nodes.first.homeTeamId, 'A1');
    expect(b.nodes.first.awayTeamId, 'A8');
  });

  test('is deterministic', () {
    final seeds = groupSeeds(12, 1, k: 11);
    final a = buildBracket(seeds, groupOf: groupOfId);
    final c = buildBracket(seeds, groupOf: groupOfId);
    expect(
      [for (final n in a.nodes) n.toString()],
      [for (final n in c.nodes) n.toString()],
    );
  });
}
