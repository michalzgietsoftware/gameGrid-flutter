import 'package:flutter_test/flutter_test.dart';
import 'package:game_grid/domain/tournament/bracket.dart';
import 'package:game_grid/domain/tournament/bracket_builder.dart';
import 'package:game_grid/domain/tournament/qualification.dart';
import 'package:game_grid/domain/tournament/timetable.dart';

Map<String, List<String>> groupsOf(List<int> sizes) => {
  for (var g = 0; g < sizes.length; g++)
    String.fromCharCode(65 + g): [
      for (var t = 0; t < sizes[g]; t++) '${String.fromCharCode(65 + g)}$t',
    ],
};

final start = DateTime(2027, 6, 5, 9);

List<PlannedMatch> plan(List<int> sizes, int courts) => planGroupStage(
  groupsOf(sizes),
  courts: courts,
  firstMatchAt: start,
  slotMinutes: 50,
);

/// Slot index of a planned time (slots are 50 minutes apart from [start]).
int slotOf(DateTime t) => t.difference(start).inMinutes ~/ 50;

List<List<PlannedMatch>> bySlot(List<PlannedMatch> plan) {
  final slots = <List<PlannedMatch>>[];
  for (final m in plan) {
    final s = slotOf(m.scheduledAt);
    while (slots.length <= s) {
      slots.add([]);
    }
    slots[s].add(m);
  }
  return slots;
}

List<SeedEntry> seeds(int q) => [
  for (var i = 1; i <= q; i++) SeedEntry(teamId: 't$i', source: 'seed:$i'),
];

Set<String> teamsOf(Iterable<PlannedMatch> ms) => {
  for (final m in ms) ...[m.homeTeamId, m.awayTeamId],
};

/// Brute-force oracle: a match that repeats a team of the previous slot is only allowed when no
/// match planned in a later slot could take its place (free teams in this and the previous slot).
bool oracleHolds(List<List<PlannedMatch>> slots) {
  for (var s = 1; s < slots.length; s++) {
    final prev = teamsOf(slots[s - 1]);
    for (final m in slots[s]) {
      if (!prev.contains(m.homeTeamId) && !prev.contains(m.awayTeamId)) {
        continue;
      }
      final others = teamsOf(slots[s].where((x) => x != m));
      for (var later = s + 1; later < slots.length; later++) {
        for (final c in slots[later]) {
          final t = {c.homeTeamId, c.awayTeamId};
          if (t.intersection(others).isEmpty && t.intersection(prev).isEmpty) {
            return false;
          }
        }
      }
    }
  }
  return true;
}

void main() {
  group('planGroupStage', () {
    test('slot rules: courts, no empty slot, no team twice in a slot, courts from 1', () {
      for (final sizes in [
        [4, 4, 4, 3],
        [5, 5, 5],
        [3, 3],
        [8, 8, 7],
        [3],
      ]) {
        for (final courts in [1, 2, 3, 8]) {
          final p = plan(sizes, courts);
          for (final slot in bySlot(p)) {
            expect(slot.length, lessThanOrEqualTo(courts));
            expect(slot.length, greaterThan(0));
            final teams = [
              for (final m in slot) ...[m.homeTeamId, m.awayTeamId],
            ];
            expect(teams.toSet().length, teams.length);
            expect(
              [for (final m in slot) m.court],
              [for (var c = 1; c <= slot.length; c++) c],
            );
          }
        }
      }
    });

    test('4, 4, 4, 3 on 3 courts: 21 matches, all pairs once', () {
      final p = plan([4, 4, 4, 3], 3);
      expect(p.length, 21);
      final pairs = {
        for (final m in p)
          ({m.homeTeamId, m.awayTeamId}.toList()..sort()).join('-'),
      };
      expect(pairs.length, 21);
    });

    test('brute-force oracle on small cases: no avoidable back-to-back', () {
      for (final sizes in [
        [3],
        [4],
        [5],
        [3, 3],
        [4, 3],
        [4, 4],
        [5, 3],
        [3, 3, 3],
        [4, 4, 4, 3],
        [5, 5, 5],
      ]) {
        for (final courts in [1, 2, 3]) {
          expect(
            oracleHolds(bySlot(plan(sizes, courts))),
            isTrue,
            reason: '$sizes on $courts courts',
          );
        }
      }
    });

    // The pinned values are the planner's own greedy counts (not proven minima: [3,3,3] on 2
    // courts can reach 2). They guard against a change in the greedy fill.
    test('back-to-back appearances match the planner pinned counts', () {
      int backToBack(List<int> sizes, int courts) {
        final slots = bySlot(plan(sizes, courts));
        var n = 0;
        for (var s = 1; s < slots.length; s++) {
          n += teamsOf(slots[s]).intersection(teamsOf(slots[s - 1])).length;
        }
        return n;
      }

      expect(backToBack([3, 3, 3], 2), 3);
      expect(backToBack([5, 5, 5], 4), 18);
      expect(backToBack([6, 6], 4), 26);
    });

    test('two groups of 4 on 2 courts play no back-to-back slot', () {
      final slots = bySlot(plan([4, 4], 2));
      for (var s = 1; s < slots.length; s++) {
        expect(teamsOf(slots[s]).intersection(teamsOf(slots[s - 1])), isEmpty);
      }
    });

    test('4, 4, 4, 3 on 3 courts: no team plays two slots in a row', () {
      final slots = bySlot(plan([4, 4, 4, 3], 3));
      for (var s = 1; s < slots.length; s++) {
        expect(teamsOf(slots[s]).intersection(teamsOf(slots[s - 1])), isEmpty);
      }
    });

    test('is deterministic and does not mutate the input', () {
      final g = groupsOf([4, 4, 3]);
      final a = planGroupStage(
        g,
        courts: 2,
        firstMatchAt: start,
        slotMinutes: 50,
      );
      final b = planGroupStage(
        g,
        courts: 2,
        firstMatchAt: start,
        slotMinutes: 50,
      );
      expect(a.map((m) => m.toString()), b.map((m) => m.toString()));
      expect(g['A'], ['A0', 'A1', 'A2', 'A3']);
    });

    test('rejects courts or slot length below 1', () {
      expect(
        () => planGroupStage(
          groupsOf([4]),
          courts: 0,
          firstMatchAt: start,
          slotMinutes: 50,
        ),
        throwsArgumentError,
      );
      expect(
        () => planGroupStage(
          groupsOf([4]),
          courts: 1,
          firstMatchAt: start,
          slotMinutes: 0,
        ),
        throwsArgumentError,
      );
    });

    test('times: elapsed time in the given zone, UTC-safe round trip', () {
      final p = plan([4], 1);
      expect(p.first.scheduledAt, start);
      expect(p[1].scheduledAt, DateTime(2027, 6, 5, 9, 50));
      expect(p[2].scheduledAt, DateTime(2027, 6, 5, 10, 40));
      for (final m in p) {
        expect(m.scheduledAt.isUtc, isFalse);
        expect(m.scheduledAt.toUtc().toLocal(), m.scheduledAt);
        expect(
          DateTime.parse(m.scheduledAt.toUtc().toIso8601String()),
          m.scheduledAt.toUtc(),
        );
      }
      final utc = planGroupStage(
        groupsOf([4]),
        courts: 1,
        firstMatchAt: DateTime.utc(2027, 6, 5, 9),
        slotMinutes: 90,
      );
      expect(utc[1].scheduledAt, DateTime.utc(2027, 6, 5, 10, 30));
      expect(utc[1].scheduledAt.isUtc, isTrue);
    });

    test('slots are exactly slotMinutes apart and increase in UTC (DST)', () {
      // 2027-03-28 and 2027-10-31 are the EU DST changes. A wall-clock regression
      // is caught only when TZ has DST changes (e.g. TZ=Europe/Warsaw); in a zone
      // without DST the assertions hold either way. Known gap: a mutant that uses the wall
      // clock for local input and `add` for UTC input is killed only in a DST zone; CI
      // runs in UTC, so a fixed-TZ CI step is a follow-up (hitl-todo.md).
      for (final day in [
        DateTime(2027, 3, 28, 1, 30),
        DateTime(2027, 10, 31, 1, 30),
      ]) {
        final p = planGroupStage(
          groupsOf([4, 4]),
          courts: 1,
          firstMatchAt: day,
          slotMinutes: 50,
        );
        for (var i = 1; i < p.length; i++) {
          final a = p[i - 1].scheduledAt.toUtc();
          final b = p[i].scheduledAt.toUtc();
          expect(b.isAfter(a), isTrue);
          expect(b.difference(a), const Duration(minutes: 50));
        }
      }
    });

    test('a long day rolls over midnight', () {
      final p = planGroupStage(
        groupsOf([4]),
        courts: 1,
        firstMatchAt: DateTime(2027, 6, 5, 23, 30),
        slotMinutes: 50,
      );
      expect(p[1].scheduledAt, DateTime(2027, 6, 6, 0, 20));
    });
  });

  group('planKnockout', () {
    List<PlannedNode> knock(int q, int courts, {bool third = true}) =>
        planKnockout(
          buildBracket(seeds(q), thirdPlace: third),
          courts: courts,
          startAt: start,
          slotMinutes: 50,
        );

    int slotIdx(PlannedNode n) => n.plannedAt.difference(start).inMinutes ~/ 50;

    PlannedNode at(
      List<PlannedNode> l,
      int round,
      int position, [
      NodeKind kind = NodeKind.main,
    ]) => l.singleWhere(
      (n) => n.round == round && n.position == position && n.kind == kind,
    );

    test('8 on 3 courts: quarterfinals 2 slots, semifinals 1, final and third together', () {
      final k = knock(8, 3);
      expect(k.length, 8);
      expect([for (var p = 1; p <= 4; p++) slotIdx(at(k, 1, p))], [0, 0, 0, 1]);
      expect([for (var p = 1; p <= 4; p++) at(k, 1, p).court], [1, 2, 3, 1]);
      expect(slotIdx(at(k, 2, 1)), 2);
      expect(slotIdx(at(k, 2, 2)), 2);
      expect(slotIdx(at(k, 3, 1)), 3);
    });

    test(
      'final and third place share a slot on 2 courts, follow each other on 1',
      () {
        final two = knock(4, 2);
        final lastRound = two.where((n) => n.round == 2).toList();
        expect(lastRound.length, 2);
        expect(lastRound[0].plannedAt, lastRound[1].plannedAt);
        expect({lastRound[0].court, lastRound[1].court}, {1, 2});
        expect(at(two, 2, 1).court, 1);

        final one = knock(4, 1);
        expect(one.map((n) => slotIdx(n)), [0, 1, 2, 3]);
        expect(one.every((n) => n.court == 1), isTrue);
        expect(slotIdx(at(one, 2, 1)), 3); // the final is last
        expect(slotIdx(at(one, 2, 1, NodeKind.thirdPlace)), 2);
      },
    );

    test('nodes in reverse order give the same courts and slots as position order', () {
      final b = buildBracket(seeds(8), thirdPlace: true);
      final reversed = Bracket(
        size: b.size,
        rounds: b.rounds,
        nodes: b.nodes.reversed.toList(),
      );
      final k = planKnockout(
        reversed,
        courts: 3,
        startAt: start,
        slotMinutes: 50,
      );
      expect([for (var p = 1; p <= 4; p++) at(k, 1, p).court], [1, 2, 3, 1]);
      expect([for (var p = 1; p <= 4; p++) slotIdx(at(k, 1, p))], [0, 0, 0, 1]);
      final sorted = planKnockout(
        b,
        courts: 3,
        startAt: start,
        slotMinutes: 50,
      );
      expect(
        {
          for (final n in k)
            '${n.kind.name} ${n.round}:${n.position} ${n.plannedAt} ${n.court}',
        },
        {
          for (final n in sorted)
            '${n.kind.name} ${n.round}:${n.position} ${n.plannedAt} ${n.court}',
        },
      );
    });

    test('rounds start after the previous round ends', () {
      for (final q in [4, 8, 16, 32]) {
        for (final courts in [1, 2, 3]) {
          final k = knock(q, courts);
          final rounds = {for (final n in k) n.round};
          for (final r in rounds.where((r) => r > 1)) {
            final firstOfRound = k
                .where((n) => n.round == r)
                .map(slotIdx)
                .reduce((a, b) => a < b ? a : b);
            final lastBefore = k
                .where((n) => n.round == r - 1)
                .map(slotIdx)
                .reduce((a, b) => a > b ? a : b);
            expect(firstOfRound, greaterThan(lastBefore));
          }
          for (final s in {for (final n in k) slotIdx(n)}) {
            final inSlot = k.where((n) => slotIdx(n) == s);
            expect(inSlot.length, lessThanOrEqualTo(courts));
            expect({for (final n in inSlot) n.court}.length, inSlot.length);
          }
        }
      }
    });

    test('bye nodes get no slot', () {
      final b = buildBracket(seeds(6), thirdPlace: false);
      final k = planKnockout(b, courts: 3, startAt: start, slotMinutes: 50);
      final byes = b.nodes.where((n) => n.isBye);
      expect(byes.length, 2);
      for (final n in byes) {
        expect(
          k.any((p) => p.round == n.round && p.position == n.position),
          isFalse,
        );
      }
      expect(k.length, b.nodes.length - 2);
      expect(slotIdx(at(k, 1, 2)), 0);
      expect(slotIdx(at(k, 2, 1)), 1);
    });

    test('rejects courts or slot length below 1', () {
      final b = buildBracket(seeds(4), thirdPlace: true);
      expect(
        () => planKnockout(b, courts: 0, startAt: start, slotMinutes: 50),
        throwsArgumentError,
      );
      expect(
        () => planKnockout(b, courts: 1, startAt: start, slotMinutes: 0),
        throwsArgumentError,
      );
    });

    test('two teams: one final, no third place', () {
      final k = knock(2, 2);
      expect(k.length, 1);
      expect(k.single.plannedAt, start);
    });
  });
}
