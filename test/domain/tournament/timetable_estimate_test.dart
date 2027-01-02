import 'package:flutter_test/flutter_test.dart';
import 'package:game_grid/domain/tournament/bracket_builder.dart';
import 'package:game_grid/domain/tournament/qualification.dart';
import 'package:game_grid/domain/tournament/timetable.dart';

final start = DateTime(2027, 6, 5, 9);

List<SeedEntry> seeds(int q) => [
  for (var i = 1; i <= q; i++) SeedEntry(teamId: 't$i', source: 'seed:$i'),
];

Map<String, List<String>> groupsOf(List<int> sizes) => {
  for (var g = 0; g < sizes.length; g++)
    String.fromCharCode(65 + g): [
      for (var t = 0; t < sizes[g]; t++) '${String.fromCharCode(65 + g)}$t',
    ],
};

int distinctSlots(Iterable<DateTime> times) => times.toSet().length;

DayEstimate est(
  List<int> sizes,
  int bracketSize, {
  bool third = true,
  int courts = 3,
  int slotMinutes = 50,
  int stageBreak = 15,
  int? qualifiers,
  DateTime? first,
}) => estimateDay(
  groupSizes: sizes,
  bracketSize: bracketSize,
  thirdPlace: third,
  courts: courts,
  firstMatchAt: first ?? start,
  slotMinutes: slotMinutes,
  stageBreakMinutes: stageBreak,
  qualifiers: qualifiers,
);

int nextPowerOfTwo(int q) {
  var size = 2;
  while (size < q) {
    size *= 2;
  }
  return size;
}

void main() {
  group('estimateDay', () {
    test('S145 example, 75-minute slots: 15 teams, 4 groups, q = 2, 3 courts, ends at 23:00 or later', () {
      final e = est([4, 4, 4, 3], 8, slotMinutes: 75);
      expect(e.groupSlots, greaterThanOrEqualTo(7));
      expect(e.knockoutSlots, 4);
      expect(
        !e.endsAt.isBefore(DateTime(2027, 6, 5, 23)),
        isTrue,
        reason: '${e.endsAt}',
      );
    });

    test('S145 example, 90-minute slots, ends at 01:45 the next day', () {
      final e = est([4, 4, 4, 3], 8, slotMinutes: 90);
      expect(e.groupSlots, 7);
      expect(e.knockoutSlots, 4);
      expect(e.endsAt, DateTime(2027, 6, 6, 1, 45));
    });

    test('S145 example, 50-minute slots, ends at 18:25', () {
      final e = est([4, 4, 4, 3], 8);
      expect(e.groupSlots, 7);
      expect(e.endsAt, DateTime(2027, 6, 5, 18, 25));
    });

    test('matches the planned group stage', () {
      final plan = planGroupStage(
        groupsOf([4, 4, 4, 3]),
        courts: 3,
        firstMatchAt: start,
        slotMinutes: 50,
      );
      expect(
        est([4, 4, 4, 3], 8).groupSlots,
        distinctSlots(plan.map((m) => m.scheduledAt)),
      );
    });

    test('a group of 4 on 3 courts needs 3 slots (greedy fill, not ceil)', () {
      expect(est([4], 0).groupSlots, 3);
    });

    test('matches planKnockout of buildBracket for Q = 3, 6, 9, 10, 12', () {
      for (final q in [3, 6, 9, 10, 12]) {
        for (final courts in [1, 2, 3]) {
          for (final third in [true, false]) {
            final k = planKnockout(
              buildBracket(seeds(q), thirdPlace: third),
              courts: courts,
              startAt: start,
              slotMinutes: 50,
            );
            final e = est(
              [],
              nextPowerOfTwo(q),
              third: third,
              courts: courts,
              qualifiers: q,
            );
            expect(
              e.knockoutSlots,
              distinctSlots(k.map((n) => n.plannedAt)),
              reason: 'Q=$q courts=$courts third=$third',
            );
          }
        }
      }
    });

    test('without qualifiers every bracket place is filled (no byes)', () {
      for (final q in [2, 4, 8, 16]) {
        for (final courts in [1, 2, 3]) {
          final k = planKnockout(
            buildBracket(seeds(q), thirdPlace: true),
            courts: courts,
            startAt: start,
            slotMinutes: 50,
          );
          expect(
            est([], q, courts: courts).knockoutSlots,
            distinctSlots(k.map((n) => n.plannedAt)),
            reason: 'Q=$q courts=$courts',
          );
        }
      }
    });

    test('knockout only has no break, groups only has none either', () {
      final ko = est([], 8);
      expect(ko.groupSlots, 0);
      expect(ko.endsAt, start.add(const Duration(minutes: 200)));
      final gr = est([4], 0, courts: 1);
      expect(gr.knockoutSlots, 0);
      expect(gr.endsAt, start.add(const Duration(minutes: 300)));
    });

    test('one court counts third place in its own slot', () {
      expect(est([], 4, courts: 1).knockoutSlots, 4);
      expect(est([], 4, courts: 1, third: false).knockoutSlots, 3);
      expect(est([], 4, courts: 2).knockoutSlots, 2);
      expect(est([], 2, courts: 1).knockoutSlots, 1);
    });

    test('3 qualifiers have no third place match (S145 T10)', () {
      expect(est([], 4, courts: 1, qualifiers: 3).knockoutSlots, 2);
    });

    test('rejects invalid inputs', () {
      expect(() => est([4], 0, courts: 0), throwsArgumentError);
      expect(() => est([4], 0, slotMinutes: 0), throwsArgumentError);
      expect(() => est([1], 0), throwsArgumentError);
      expect(() => est([], 6), throwsArgumentError);
      expect(() => est([], 3), throwsArgumentError);
      expect(() => est([], 1), throwsArgumentError);
      expect(() => est([], -2), throwsArgumentError);
      expect(() => est([], 8, qualifiers: 9), throwsArgumentError);
      expect(() => est([], 8, qualifiers: 4), throwsArgumentError);
      expect(() => est([], 8, qualifiers: 5), returnsNormally);
      // D7: more than 64 qualifiers (bracket 128) are rejected, 64 are fine.
      expect(() => est([], 128, qualifiers: 65), throwsArgumentError);
      expect(() => est([], 64, qualifiers: 64), returnsNormally);
      expect(() => est([4], 8, stageBreak: -1), throwsArgumentError);
    });

    test('end time is UTC-safe', () {
      final e = est([4, 4], 4);
      expect(e.endsAt.toUtc().toLocal(), e.endsAt);
    });

    test('end time is elapsed time across a DST change', () {
      // 2027-03-28 and 2027-10-31 are the EU DST changes. A wall-clock regression
      // is caught only when TZ has DST changes (e.g. TZ=Europe/Warsaw).
      for (final day in [
        DateTime(2027, 3, 28, 1, 30),
        DateTime(2027, 10, 31, 1, 30),
      ]) {
        final e = est([4, 4], 4, courts: 1, stageBreak: 0, first: day);
        expect(
          e.endsAt.toUtc().difference(day.toUtc()),
          Duration(minutes: (e.groupSlots + e.knockoutSlots) * 50),
        );
      }
    });
  });
}
