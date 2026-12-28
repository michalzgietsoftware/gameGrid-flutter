import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../../controllers/dashboard_sections_controller.dart';
import '../../l10n/generated/app_localizations.dart';
import '../../router/routes.dart';
import 'dashboard_section_frame.dart';

/// Statistics summary on the dashboard (S139): the teams whose statistics the statistician keeps, each
/// opening its statistics page. No actions here.
class StatisticsSection extends StatelessWidget {
  const StatisticsSection({super.key, required this.controller});

  final DashboardSectionsController controller;

  @override
  Widget build(BuildContext context) {
    // Rebuilds on its own when the section's data or state changes.
    return ListenableBuilder(
      listenable: controller,
      builder: (context, _) => _content(context),
    );
  }

  Widget _content(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    return DashboardSectionFrame(
      title: l10n.dashboardSectionStatistics,
      state: controller.stateOf(DashboardSection.statistics),
      error: controller.errorOf(DashboardSection.statistics),
      onRetry: () => controller.retry(DashboardSection.statistics),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (controller.statisticsLinks.isEmpty)
            Text(l10n.dashboardStatisticsEmpty),
          for (final link in controller.statisticsLinks)
            ListTile(
              contentPadding: EdgeInsets.zero,
              title: Text(link.teamName),
              trailing: const Icon(Icons.chevron_right),
              onTap: () =>
                  context.go(Routes.teamStatisticsPath(link.teamProfileId)),
            ),
        ],
      ),
    );
  }
}
