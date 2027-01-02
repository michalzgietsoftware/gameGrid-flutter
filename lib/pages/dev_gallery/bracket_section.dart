// DEV ONLY (S153): part of the dev component gallery. English strings here are exempt from l10n.
import 'package:flutter/material.dart';

import '../../components/bracket/bracket_node_view.dart';
import '../../components/bracket/bracket_view.dart';
import '../../design/tokens.dart';
import '../../domain/tournament/bracket.dart';
import '../../domain/tournament/bracket_builder.dart';
import '../../domain/tournament/qualification.dart';
import 'gallery_section.dart';

/// Knockout bracket samples for 2, 5, 8, 15 and 64 teams (the S148 builder feeds the view).
/// Round 1 mixes finished and scheduled matches; later rounds show their placeholders.
class BracketSection extends StatelessWidget {
  const BracketSection({super.key});

  /// The team counts shown, in order.
  static const sampleCounts = [2, 5, 8, 15, 64];

  @override
  Widget build(BuildContext context) {
    return GallerySection(
      title: 'Bracket view',
      children: [
        for (final count in sampleCounts) ...[
          Text('$count teams', style: Theme.of(context).textTheme.titleMedium),
          const SizedBox(height: AppSpacing.xs),
          _Sample(count: count),
          const SizedBox(height: AppSpacing.md),
        ],
      ],
    );
  }
}

class _Sample extends StatelessWidget {
  const _Sample({required this.count});

  final int count;

  @override
  Widget build(BuildContext context) {
    final bracket = buildBracket([
      for (var i = 1; i <= count; i++)
        SeedEntry(teamId: 'Team $i', source: 'seed:$i'),
    ]);
    return BracketView(
      size: bracket.size,
      nodes: [for (final n in bracket.nodes) _view(n)],
      onOpenMatch: (id) =>
          ScaffoldMessenger.of(context)
              .showSnackBar(SnackBar(content: Text('Open match $id'))),
    );
  }

  /// Round 1 nodes alternate finished and scheduled; a node without both teams is a placeholder.
  BracketNodeView _view(BracketNode n) {
    final id = 'm-${n.round}-${n.position}';
    if (n.isBye) {
      return BracketNodeView(
        round: n.round,
        position: n.position,
        home: BracketSideView(source: n.homeSource, teamName: n.homeTeamId),
        away: BracketSideView(source: n.awaySource, teamName: n.awayTeamId),
        state: BracketNodeState.bye,
      );
    }
    final ready = n.homeTeamId != null && n.awayTeamId != null;
    if (!ready) {
      return BracketNodeView(
        round: n.round,
        position: n.position,
        kind: n.kind,
        home: BracketSideView(source: n.homeSource, teamName: n.homeTeamId),
        away: BracketSideView(source: n.awaySource, teamName: n.awayTeamId),
        state: BracketNodeState.placeholder,
      );
    }
    final finished = n.position.isOdd;
    return BracketNodeView(
      round: n.round,
      position: n.position,
      kind: n.kind,
      home: BracketSideView(
        source: n.homeSource,
        teamName: n.homeTeamId,
        sets: finished ? 3 : null,
        isWinner: finished,
      ),
      away: BracketSideView(
        source: n.awaySource,
        teamName: n.awayTeamId,
        sets: finished ? 1 : null,
      ),
      state: finished ? BracketNodeState.finished : BracketNodeState.scheduled,
      matchId: id,
      scheduledAt: DateTime(2027, 6, 5, 9 + n.position % 8, 30),
      court: '${1 + n.position % 3}',
    );
  }
}
