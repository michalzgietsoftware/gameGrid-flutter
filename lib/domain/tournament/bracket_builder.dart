import 'dart:math';

import 'bracket.dart';
import 'bracket_labels.dart';
import 'qualification.dart';

/// The seed number at each bracket position (S145 section 5): `order(2) = [1, 2]`,
/// `order(2m) = for s in order(m): [s, 2m + 1 - s]`. Consecutive positions are the first-round
/// pairs. [size] must be a power of two, at least 2.
List<int> seedingOrder(int size) {
  if (size < 2 || size & (size - 1) != 0) {
    throw ArgumentError.value(
      size,
      'size',
      'must be a power of two, at least 2',
    );
  }
  var order = <int>[1, 2];
  for (var m = 2; m < size; m *= 2) {
    order = [
      for (final s in order) ...[s, 2 * m + 1 - s],
    ];
  }
  return order;
}

/// Builds the bracket for [seeds] (2 to 64, best seed first), S148.
///
/// The size is the next power of two; seeds beyond the list are byes against the top seeds.
/// A round-1 bye node carries no match: its team is already the source of its [BracketNode.next].
/// With [thirdPlace] and at least 4 seeds a third place node follows the two semifinals.
/// In round 1 no two teams of one group meet and the two best qualifiers of a group sit in
/// opposite halves wherever the allowed moves can reach that (S145 T17, see [_avoidClashes]).
///
/// A group is [groupOf] of the team id, else the group of a `group:A:1` source. A seed with an
/// empty team id is a placeholder (preview): its team ids stay null and its source labels the slot.
Bracket buildBracket(
  List<SeedEntry> seeds, {
  bool thirdPlace = true,
  String? Function(String teamId)? groupOf,
}) {
  final q = seeds.length;
  if (q < 2 || q > 64) {
    throw ArgumentError.value(q, 'seeds', 'must hold 2 to 64 entries');
  }
  var size = 2;
  var rounds = 1;
  while (size < q) {
    size *= 2;
    rounds++;
  }

  final order = seedingOrder(size);
  // Seed index (0-based) at each bracket position, -1 for a bye.
  final slots = [for (final s in order) s <= q ? s - 1 : -1];
  _avoidClashes(slots, seeds, groupOf);

  String? teamOf(int seed) =>
      seeds[seed].teamId.isEmpty ? null : seeds[seed].teamId;
  String sourceOf(int seed) => seed < 0 ? byeSource : seeds[seed].source;

  final withThird = thirdPlace && q >= 4;
  BracketLink? nextOf(int round, int position) => round >= rounds
      ? null
      : (round + 1, (position + 1) ~/ 2, _slotOf(position));
  BracketLink? loserNextOf(int round, int position) =>
      withThird && round == rounds - 1 ? (rounds, 1, _slotOf(position)) : null;

  final nodes = <BracketNode>[];
  for (var p = 1; p <= size ~/ 2; p++) {
    final a = slots[2 * p - 2];
    final b = slots[2 * p - 1];
    nodes.add(
      BracketNode(
        round: 1,
        position: p,
        kind: NodeKind.main,
        homeSource: sourceOf(a),
        awaySource: sourceOf(b),
        homeTeamId: a < 0 ? null : teamOf(a),
        awayTeamId: b < 0 ? null : teamOf(b),
        next: nextOf(1, p),
        loserNext: loserNextOf(1, p),
      ),
    );
  }

  for (var r = 2; r <= rounds; r++) {
    final previous = nodes.where((n) => n.round == r - 1).toList();
    for (var p = 1; p <= size >> r; p++) {
      final home = previous[2 * p - 2];
      final away = previous[2 * p - 1];
      nodes.add(
        BracketNode(
          round: r,
          position: p,
          kind: NodeKind.main,
          homeSource: _feed(home),
          awaySource: _feed(away),
          homeTeamId: home.isBye ? _byeTeam(home) : null,
          awayTeamId: away.isBye ? _byeTeam(away) : null,
          next: nextOf(r, p),
          loserNext: loserNextOf(r, p),
        ),
      );
    }
  }

  if (withThird) {
    final semi = rounds - 1;
    nodes.add(
      BracketNode(
        round: rounds,
        position: 1,
        kind: NodeKind.thirdPlace,
        homeSource: LoserLabel(semi, 1).code,
        awaySource: LoserLabel(semi, 2).code,
      ),
    );
  }
  return Bracket(size: size, rounds: rounds, nodes: List.unmodifiable(nodes));
}

/// The side of the next node a node at [position] feeds: odd positions go home.
Slot _slotOf(int position) => position.isOdd ? Slot.home : Slot.away;

/// The source [feeder] leaves in the next node: its winner, or the one team of a bye node.
String _feed(BracketNode feeder) {
  if (!feeder.isBye) return WinnerLabel(feeder.round, feeder.position).code;
  return feeder.homeSource == byeSource ? feeder.awaySource : feeder.homeSource;
}

String? _byeTeam(BracketNode bye) =>
    bye.homeSource == byeSource ? bye.awayTeamId : bye.homeTeamId;

PlaceholderLabel? _labelOrNull(String source) {
  try {
    return nodeLabel(source);
  } on FormatException {
    return null;
  }
}

/// The rank tier of a seed: `group:A:2` and `best:2:1` are tier 2; others have none.
int? _tierOf(PlaceholderLabel? label) => switch (label) {
  GroupRankLabel(:final rank) => rank,
  BestRankLabel(:final rank) => rank,
  _ => null,
};

String? _groupOf(
  SeedEntry e,
  PlaceholderLabel? label,
  String? Function(String teamId)? groupOf,
) {
  if (groupOf != null && e.teamId.isNotEmpty) {
    final g = groupOf(e.teamId);
    if (g != null) return g;
  }
  return label is GroupRankLabel ? label.group : null;
}

/// Same-group avoidance (S145 section 5, T17) on [slots] (seed index per position, -1 = bye).
///
/// Only a seed of a rank tier may move, and only to the plain position of another seed of its
/// class: the same tier and the same bye status, so the byes stay against the top seeds (T7).
/// Seeds 1 and 2 never move, so they stay in opposite halves and can meet only in the final.
/// The search places the seeds best first; each tries its plain position, then the positions of
/// the nearest lower seeds of its class, then those of the nearest higher ones. So the clash-free
/// seeding found keeps every seed in place that it can while all better seeds keep theirs: of a
/// clash, the lower seed moves.
void _avoidClashes(
  List<int> slots,
  List<SeedEntry> seeds,
  String? Function(String teamId)? groupOf,
) {
  final labels = [for (final s in seeds) _labelOrNull(s.source)];
  final groups = [
    for (var i = 0; i < seeds.length; i++)
      _groupOf(seeds[i], labels[i], groupOf),
  ];
  final tiers = [for (final l in labels) _tierOf(l)];
  final search = _SeedSearch(
    plain: slots,
    groups: groups,
    partnerOf: _halvesPartners(groups, tiers),
    candidates: _candidates(slots, tiers),
  );
  slots.setAll(0, search.run());
}

/// For each seed, the other one of the two best seeds of its group (by tier, then seed order):
/// the two must sit in opposite halves. Null for every other seed.
List<int?> _halvesPartners(List<String?> groups, List<int?> tiers) {
  const noTier = 1 << 20;
  final byGroup = <String, List<int>>{};
  for (var i = 0; i < groups.length; i++) {
    final g = groups[i];
    if (g != null) byGroup.putIfAbsent(g, () => []).add(i);
  }
  final partnerOf = List<int?>.filled(groups.length, null);
  for (final list in byGroup.values) {
    if (list.length < 2) continue;
    list.sort((a, b) {
      final c = (tiers[a] ?? noTier).compareTo(tiers[b] ?? noTier);
      return c != 0 ? c : a.compareTo(b);
    });
    partnerOf[list[0]] = list[1];
    partnerOf[list[1]] = list[0];
  }
  return partnerOf;
}

/// For each seed, the positions it may take, in the order the search tries them (see
/// [_avoidClashes]). A seed without a tier, and seeds 1 and 2, keep their plain position.
List<List<int>> _candidates(List<int> plain, List<int?> tiers) {
  final plainPos = List<int>.filled(tiers.length, -1);
  for (var p = 0; p < plain.length; p++) {
    if (plain[p] >= 0) plainPos[plain[p]] = p;
  }
  final classes = <(int, bool), List<int>>{};
  for (var seed = 2; seed < tiers.length; seed++) {
    final tier = tiers[seed];
    if (tier == null) continue;
    final facesBye = plain[plainPos[seed] ^ 1] < 0;
    classes.putIfAbsent((tier, facesBye), () => []).add(seed);
  }
  final candidates = [
    for (final p in plainPos) [p],
  ];
  for (final members in classes.values) {
    for (var i = 0; i < members.length; i++) {
      candidates[members[i]] = [
        for (var j = i; j < members.length; j++) plainPos[members[j]],
        for (var j = i - 1; j >= 0; j--) plainPos[members[j]],
      ];
    }
  }
  return candidates;
}

/// A round-1 pair of one group costs [_pairClashCost]; the two best of a group in one half cost
/// [_halvesClashCost], more than every pair clash together (at most 32), so the halves rule wins.
const _pairClashCost = 1;
const _halvesClashCost = 1000;

/// Placements tried at most by the clash-free pass and by the fewest-clash pass; they keep one
/// build well under a second.
const _clashFreeSteps = 20000;
const _fewestClashSteps = 5000;

/// Depth-first search over the seeds, best first (see [_avoidClashes]). Pass 1 accepts only
/// clash-free placements; only when it finds no seeding, pass 2 keeps the one with the fewest
/// clashes (branch and bound from the plain seeding). Both passes are bounded and deterministic.
class _SeedSearch {
  _SeedSearch({
    required this.plain,
    required this.groups,
    required this.partnerOf,
    required this.candidates,
  }) : current = List<int>.filled(plain.length, -1),
       posOf = List<int>.filled(groups.length, -1),
       best = plain,
       classOf = [
         for (var p = 0; p < plain.length; p++)
           plain[p] < 0 ? -1 : candidates[plain[p]].reduce(min),
       ];

  final List<int> plain;
  final List<String?> groups;
  final List<int?> partnerOf;
  final List<List<int>> candidates;

  /// The class of each position (its lowest position), -1 for a bye.
  final List<int> classOf;

  /// Seed per position and position per seed of the partial seeding, -1 while empty.
  final List<int> current;
  final List<int> posOf;
  List<int> best;
  int bestCost = 0;
  int steps = 0;
  int stepLimit = 0;

  List<int> run() {
    var plainCost = 0;
    for (var p = 0; p < plain.length; p++) {
      if (plain[p] < 0) continue;
      plainCost += _addCost(plain[p], p);
      _place(plain[p], p);
    }
    if (plainCost == 0) return plain;
    _pass(1, _clashFreeSteps);
    if (bestCost == 0) return best;
    _pass(plainCost, _fewestClashSteps);
    return best;
  }

  /// Searches for a seeding cheaper than [bound], keeping the plain one when none is found.
  void _pass(int bound, int limit) {
    current.fillRange(0, current.length, -1);
    posOf.fillRange(0, posOf.length, -1);
    best = plain;
    bestCost = bound;
    steps = 0;
    stepLimit = limit;
    _search(0, 0);
  }

  void _search(int seed, int cost) {
    if (seed == posOf.length) {
      best = List<int>.of(current);
      bestCost = cost;
      return;
    }
    final tried = <(bool, Object)>{};
    for (final p in candidates[seed]) {
      if (current[p] >= 0) continue;
      final add = _addCost(seed, p);
      if (cost + add >= bestCost || !tried.add(_shape(p))) continue;
      steps++;
      _place(seed, p);
      if (_eachLeftHasRoom(seed + 1, cost + add)) _search(seed + 1, cost + add);
      _remove(seed, p);
      if (bestCost == 0 || steps > stepLimit) return;
    }
  }

  /// Free positions of one class with the same shape are interchangeable, so only the first is
  /// tried: the same half and the same opponent (its group once placed, else its class).
  (bool, Object) _shape(int p) {
    final opponent = current[p ^ 1];
    return (
      p < plain.length ~/ 2,
      opponent >= 0 ? (groups[opponent] ?? opponent) : -2 - classOf[p ^ 1],
    );
  }

  /// Forward check: the seeds from [from] on can still take distinct free positions, each one
  /// under the bound (a bipartite matching of seeds to positions, by augmenting paths).
  bool _eachLeftHasRoom(int from, int cost) {
    final taken = List<int>.filled(current.length, -1);
    final seen = List<int>.filled(current.length, -1);
    final options = <int, List<int>>{};
    for (var seed = from; seed < posOf.length; seed++) {
      options[seed] = [
        for (final p in candidates[seed])
          if (current[p] < 0 && cost + _addCost(seed, p) < bestCost) p,
      ];
      if (options[seed]!.isEmpty) return false;
    }
    var round = 0;
    bool augment(int seed) {
      for (final p in options[seed]!) {
        if (seen[p] == round) continue;
        seen[p] = round;
        if (taken[p] < 0 || augment(taken[p])) {
          taken[p] = seed;
          return true;
        }
      }
      return false;
    }

    for (var seed = from; seed < posOf.length; seed++) {
      round = seed;
      if (!augment(seed)) return false;
    }
    return true;
  }

  /// The clash cost of [seed] at [p] against the seeds already placed.
  int _addCost(int seed, int p) {
    var add = 0;
    final opponent = current[p ^ 1];
    final group = groups[seed];
    if (opponent >= 0 && group != null && group == groups[opponent]) {
      add += _pairClashCost;
    }
    final partner = partnerOf[seed];
    final otherPos = partner == null ? -1 : posOf[partner];
    final half = plain.length ~/ 2;
    if (otherPos >= 0 && (otherPos < half) == (p < half)) {
      add += _halvesClashCost;
    }
    return add;
  }

  void _place(int seed, int p) {
    current[p] = seed;
    posOf[seed] = p;
  }

  void _remove(int seed, int p) {
    current[p] = -1;
    posOf[seed] = -1;
  }
}
