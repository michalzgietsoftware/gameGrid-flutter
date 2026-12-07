import 'package:flutter/material.dart';

import '../../controllers/league_detail_controller.dart';
import '../../l10n/generated/app_localizations.dart';

/// Tab bodies of the league page (S21). They are placeholders until their specs land: Teams (S24 and
/// later), Schedule and Standings. Each takes the page's [LeagueDetailController] by constructor, so
/// the real content can read the league without a GlobalKey.
class LeagueTeamsTab extends StatelessWidget {
  const LeagueTeamsTab({super.key, required this.controller});

  final LeagueDetailController controller;

  @override
  Widget build(BuildContext context) =>
      _LeagueTabPlaceholder(AppLocalizations.of(context).leagueTabTeams);
}

class LeagueScheduleTab extends StatelessWidget {
  const LeagueScheduleTab({super.key, required this.controller});

  final LeagueDetailController controller;

  @override
  Widget build(BuildContext context) =>
      _LeagueTabPlaceholder(AppLocalizations.of(context).leagueTabSchedule);
}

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
