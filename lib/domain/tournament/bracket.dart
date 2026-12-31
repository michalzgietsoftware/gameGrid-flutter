/// Which bracket a node belongs to (S148): the main knockout tree or the third place match.
enum NodeKind { main, thirdPlace }

/// The side of a node a team goes to.
enum Slot { home, away }

/// Where a team goes next: node `(round, position)` of the main tree (or the third place node
/// for [BracketNode.loserNext]) and the side of it. Positions start at 1.
typedef BracketLink = (int round, int position, Slot slot);

/// The placeholder code of a round-1 slot without a team (S145 section 5).
const String byeSource = 'bye';

/// One node of a knockout bracket (S145 section 5, stored as `bracket_nodes` by S150).
///
/// Sources are placeholder codes: `seed:3`, `group:A:1`, `best:3:1`, `table:5`,
/// `winner:<round>:<position>`, `loser:<round>:<position>`, `bye`. A team id is null while the
/// slot is only a placeholder (preview) or still waits for a result.
class BracketNode {
  const BracketNode({
    required this.round,
    required this.position,
    required this.kind,
    required this.homeSource,
    required this.awaySource,
    this.homeTeamId,
    this.awayTeamId,
    this.next,
    this.loserNext,
  });

  /// 1 = first round.
  final int round;

  /// 1-based position within the round (the third place node is round `rounds`, position 1).
  final int position;
  final NodeKind kind;
  final String homeSource;
  final String awaySource;
  final String? homeTeamId;
  final String? awayTeamId;

  /// The node the winner goes to; null for the final and the third place node.
  final BracketLink? next;

  /// The third place node a semifinal loser goes to; null elsewhere and without third place.
  final BracketLink? loserNext;

  /// One side is a bye: the node has no match, its team is already placed in [next].
  bool get isBye => homeSource == byeSource || awaySource == byeSource;

  @override
  String toString() =>
      'BracketNode(${kind.name} $round:$position $homeSource v $awaySource next=$next '
      'loserNext=$loserNext)';
}

/// A built bracket: [size] places (a power of two), [rounds] = log2(size) and the [nodes] in
/// round order, the third place node last.
class Bracket {
  const Bracket({
    required this.size,
    required this.rounds,
    required this.nodes,
  });

  final int size;
  final int rounds;
  final List<BracketNode> nodes;
}
