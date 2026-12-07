import 'package:flutter/material.dart';

import '../../controllers/league_detail_controller.dart';
import '../../l10n/generated/app_localizations.dart';

/// Tab body of the league page that is still a placeholder: Standings (its spec fills it). It takes
/// the page's [LeagueDetailController] by constructor, so the real content can read the league without
/// a GlobalKey. The Teams tab lives in `teams_tab.dart` (S26), the Schedule tab in `schedule_tab.dart`.
class LeagueStandingsTab extends StatelessWidget {
  const LeagueStandingsTab({super.key, required this.controller});

  final LeagueDetailController controller;

  @override
  Widget build(BuildContext context) =>
      _LeagueTabPlaceholder(AppLocalizations.of(context).leagueTabStandings);
}

/// Shows the tab's own label, so each tab is visibly distinct until its content exists.
class _LeagueTabPlaceholder extends StatelessWidget {
  const _LeagueTabPlaceholder(this.label);

  final String label;

  @override
  Widget build(BuildContext context) => Center(
    child: Text(label, style: Theme.of(context).textTheme.titleMedium),
  );
}
