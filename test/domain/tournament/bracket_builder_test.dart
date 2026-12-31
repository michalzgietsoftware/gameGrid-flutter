import 'package:flutter_test/flutter_test.dart';
import 'package:game_grid/domain/tournament/bracket.dart';
import 'package:game_grid/domain/tournament/bracket_builder.dart';
import 'package:game_grid/domain/tournament/qualification.dart';

List<SeedEntry> plainSeeds(int q) => [
  for (var i = 1; i <= q; i++) SeedEntry(teamId: 't$i', source: 'seed:$i'),
];

BracketNode node(
  Bracket b,
  int round,
  int position, [
  NodeKind kind = NodeKind.main,
]) => b.nodes.singleWhere(
  (n) => n.round == round && n.position == position && n.kind == kind,
);

void main() {
  group('seedingOrder', () {
    test('known orders', () {
      expect(seedingOrder(2), [1, 2]);
      expect(seedingOrder(4), [1, 4, 2, 3]);
      expect(seedingOrder(8), [1, 8, 4, 5, 2, 7, 3, 6]);
    });

    test('16 keeps seeds 1 and 2 in opposite halves, and every size is a permutation', () {
      final o = seedingOrder(16);
      expect(o.indexOf(1) < 8, isNot(o.indexOf(2) < 8));
      for (final size in [2, 4, 8, 16, 32, 64]) {
        final order = seedingOrder(size);
        expect(order.toList()..sort(), [for (var i = 1; i <= size; i++) i]);
        for (var i = 0; i < size; i += 2) {
          expect(order[i] + order[i + 1], size + 1);
        }
      }
    });

    test('rejects a size that is not a power of two', () {
      expect(() => seedingOrder(6), throwsArgumentError);
      expect(() => seedingOrder(1), throwsArgumentError);
    });
  });

  group('buildBracket shape', () {
    test('every Q from 2 to 64', () {
      for (var q = 2; q <= 64; q++) {
        final b = buildBracket(plainSeeds(q));
        final size = 1 << (q - 1).bitLength;
        expect(b.size, size, reason: 'Q=$q');
        expect(1 << b.rounds, size);

        final first = b.nodes.where((n) => n.round == 1).toList();
        expect(first, hasLength(size ~/ 2));
        final byes = first.where((n) => n.isBye).toList();
        expect(byes, hasLength(size - q), reason: 'Q=$q');
        for (final n in byes) {
          expect(n.awaySource, 'bye');
          final seed = int.parse(n.homeSource.split(':')[1]);
          expect(
            seed <= size - q,
            isTrue,
            reason: 'Q=$q bye against seed $seed',
          );
        }
        for (final n in b.nodes) {
          if (n.kind == NodeKind.thirdPlace) {
            expect(n.next, isNull);
          } else if (n.round == b.rounds) {
            expect(n.next, isNull);
          } else {
            expect(
              n.next,
              isNotNull,
              reason: 'Q=$q node ${n.round}:${n.position}',
            );
          }
        }
        // Main nodes: size - 1; plus the third place node from 4 teams.
        expect(b.nodes.length, size - 1 + (q >= 4 ? 1 : 0), reason: 'Q=$q');
      }
    });

    test('next links point at an existing node and a free slot', () {
      for (final q in [5, 8, 11, 16, 33, 64]) {
        final b = buildBracket(plainSeeds(q));
        final used = <String>{};
        for (final n in b.nodes.where((n) => n.next != null)) {
          final (r, p, s) = n.next!;
          expect(r, n.round + 1);
          node(b, r, p); // throws when the node is missing
          expect(used.add('$r:$p:${s.name}'), isTrue);
        }
      }
    });

    test('each next slot holds the winner of its feeder, or the bye team', () {
      for (final q in [5, 8, 11, 16, 33, 64]) {
        final b = buildBracket(plainSeeds(q));
        for (final n in b.nodes.where((n) => n.next != null)) {
          final (r, p, s) = n.next!;
          final target = node(b, r, p);
          final source = s == Slot.home ? target.homeSource : target.awaySource;
          final expected = !n.isBye
              ? 'winner:${n.round}:${n.position}'
              : (n.homeSource == byeSource ? n.awaySource : n.homeSource);
          expect(
            source,
            expected,
            reason: 'Q=$q node ${n.round}:${n.position}',
          );
        }
      }
      final b = buildBracket(plainSeeds(8));
      expect(node(b, 1, 1).next, (2, 1, Slot.home));
      expect(node(b, 1, 2).next, (2, 1, Slot.away));
    });

    test('Q = 2 is one final, even with third place on', () {
      final b = buildBracket(plainSeeds(2), thirdPlace: true);
      expect(b.size, 2);
      expect(b.rounds, 1);
      expect(b.nodes, hasLength(1));
      expect(b.nodes.single.next, isNull);
      expect(b.nodes.single.kind, NodeKind.main);
      expect(b.nodes.single.homeTeamId, 't1');
      expect(b.nodes.single.awayTeamId, 't2');
    });

    test('Q = 3: seed 1 has a bye and is already in the final', () {
      final b = buildBracket(plainSeeds(3));
      expect(b.size, 4);
      expect(b.rounds, 2);
      final bye = node(b, 1, 1);
      expect(bye.isBye, isTrue);
      expect(bye.homeSource, 'seed:1');
      expect(bye.awaySource, 'bye');
      final fin = node(b, 2, 1);
      expect(fin.homeSource, 'seed:1');
      expect(fin.homeTeamId, 't1');
      expect(fin.awaySource, 'winner:1:2');
      expect(fin.awayTeamId, isNull);
      // A semifinal with a bye leaves no loser: no third place node for 3 teams.
      expect(b.nodes.any((n) => n.kind == NodeKind.thirdPlace), isFalse);
    });

    test('Q = 5: three byes, one round-1 match, the round-2 nodes hold the bye teams', () {
      final b = buildBracket(plainSeeds(5));
      expect(b.size, 8);
      expect(b.nodes.where((n) => n.round == 1 && !n.isBye), hasLength(1));
      final r2 = b.nodes.where((n) => n.round == 2).toList();
      final placed = [
        for (final n in r2) ...[n.homeTeamId, n.awayTeamId],
      ].whereType<String>();
      expect(placed.toSet(), {'t1', 't2', 't3'});
    });
  });

  group('third place', () {
    test('both semifinals lose into the third place node', () {
      for (final q in [4, 6, 8, 13, 16]) {
        final b = buildBracket(plainSeeds(q));
        final semis = b.nodes.where((n) => n.round == b.rounds - 1).toList();
        expect(semis, hasLength(2));
        expect(semis[0].loserNext, (b.rounds, 1, Slot.home));
        expect(semis[1].loserNext, (b.rounds, 1, Slot.away));
        final third = node(b, b.rounds, 1, NodeKind.thirdPlace);
        expect(third.homeSource, 'loser:${b.rounds - 1}:1');
        expect(third.awaySource, 'loser:${b.rounds - 1}:2');
        expect(b.nodes.where((n) => n.loserNext != null), hasLength(2));
      }
    });

    test('without it there is no loser link and no third place node', () {
      final b = buildBracket(plainSeeds(8), thirdPlace: false);
      expect(b.nodes.where((n) => n.loserNext != null), isEmpty);
      expect(b.nodes.where((n) => n.kind == NodeKind.thirdPlace), isEmpty);
    });
  });

  group('preview', () {
    test('placeholders build the same shape and label every slot', () {
      // Groups 4, 4, 4, 3 with q = 2: the group winners, then the runners-up.
      final seeds = [
        for (final rank in [1, 2])
          for (final g in ['A', 'B', 'C', 'D'])
            SeedEntry(teamId: '$g$rank', source: 'group:$g:$rank'),
      ];
      final real = buildBracket(seeds, groupOf: (id) => id.substring(0, 1));
      final preview = buildBracket([
        for (final s in seeds) SeedEntry(teamId: '', source: s.source),
      ]);
      expect(preview.size, real.size);
      expect(preview.rounds, real.rounds);
      expect(preview.nodes, hasLength(real.nodes.length));
      for (var i = 0; i < real.nodes.length; i++) {
        final r = real.nodes[i];
        final p = preview.nodes[i];
        expect(p.homeSource, r.homeSource);
        expect(p.awaySource, r.awaySource);
        expect(p.next, r.next);
        expect(p.loserNext, r.loserNext);
        expect(p.homeTeamId, isNull);
        expect(p.awayTeamId, isNull);
        expect(p.homeSource, isNotEmpty);
        expect(p.awaySource, isNotEmpty);
      }
    });

    test('rejects fewer than 2 or more than 64 seeds', () {
      expect(() => buildBracket(plainSeeds(1)), throwsArgumentError);
      expect(() => buildBracket(plainSeeds(65)), throwsArgumentError);
    });
  });
}
