import 'package:flutter/material.dart';

import '../../design/tokens.dart';
import '../../models/match.dart';

/// Diameter of the team logo or initial circle on the match page.
const double _logoSize = 72;

/// One team of the public match page: the logo above the name. A team without a logo, or whose
/// logo fails to load, shows the first letter of its name in a circle.
class MatchTeamBlock extends StatelessWidget {
  const MatchTeamBlock({super.key, required this.team});

  final MatchTeam team;

  @override
  Widget build(BuildContext context) {
    final url = team.logoUrl?.trim();
    final initial = _InitialCircle(name: team.name, size: _logoSize);
    final Widget logo = (url == null || url.isEmpty)
        ? initial
        : Image.network(
            url,
            width: _logoSize,
            height: _logoSize,
            fit: BoxFit.cover,
            excludeFromSemantics: true,
            errorBuilder: (context, error, stackTrace) => initial,
          );
    return Column(
      children: [
        ClipOval(
          child: SizedBox(width: _logoSize, height: _logoSize, child: logo),
        ),
        const SizedBox(height: AppSpacing.sm),
        Text(
          team.name,
          textAlign: TextAlign.center,
          maxLines: 3,
          overflow: TextOverflow.ellipsis,
          style: Theme.of(context).textTheme.titleMedium
              ?.copyWith(fontWeight: FontWeight.w600),
        ),
      ],
    );
  }
}

/// The first letter of [name] on a tinted circle. Decorative: the name is read from the text.
class _InitialCircle extends StatelessWidget {
  const _InitialCircle({required this.name, required this.size});

  final String name;
  final double size;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final trimmed = name.trim();
    final letter = trimmed.isEmpty
        ? '?'
        : String.fromCharCode(trimmed.runes.first).toUpperCase();
    return ExcludeSemantics(
      child: ColoredBox(
        color: scheme.primaryContainer,
        child: SizedBox(
          width: size,
          height: size,
          child: Center(
            child: Text(
              letter,
              style: Theme.of(context).textTheme.headlineMedium?.copyWith(
                color: scheme.onPrimaryContainer,
                fontWeight: FontWeight.w700,
              ),
            ),
          ),
        ),
      ),
    );
  }
}
