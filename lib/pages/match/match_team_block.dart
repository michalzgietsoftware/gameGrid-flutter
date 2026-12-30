import 'package:flutter/material.dart';

import '../../components/team_avatar.dart';
import '../../design/tokens.dart';
import '../../models/match.dart';

/// Diameter of the team avatar on the match page.
const double _logoSize = 72;

/// One team of the public match page: the avatar above the name. [TeamAvatar] shows the logo, or
/// the brand image for a team without a logo or whose logo fails to load (S167), as the lists do.
class MatchTeamBlock extends StatelessWidget {
  const MatchTeamBlock({super.key, required this.team});

  final MatchTeam team;

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        TeamAvatar(logoUrl: team.logoUrl, size: _logoSize),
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
