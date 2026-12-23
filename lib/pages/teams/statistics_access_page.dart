import 'package:flutter/material.dart';

import '../../app_dependencies.dart';
import '../../components/app_scaffold.dart';
import '../../controllers/statistics_access_controller.dart';
import '../../design/tokens.dart';
import '../../l10n/generated/app_localizations.dart';
import '../../router/routes.dart';
import 'statistics_access_section.dart';

/// The statistics access page of a team (S112, `/teams/:teamId/statistics`): the same section as the team
/// editor, for the statisticians of the team who are not its managers (the editor is for managers only).
///
/// The controller is created in State from [Dependencies] for [teamProfileId] and loaded on each visit.
/// The section shows the add and remove controls to the owner and the statisticians only; the server
/// checks every write. Back goes to the profile, where the statistician roles are listed.
class StatisticsAccessPage extends StatefulWidget {
  const StatisticsAccessPage({super.key, required this.teamProfileId});

  final String teamProfileId;

  @override
  State<StatisticsAccessPage> createState() => _StatisticsAccessPageState();
}

class _StatisticsAccessPageState extends State<StatisticsAccessPage> {
  bool _initialised = false;
  late StatisticsAccessController _controller;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_initialised) return;
    _initialised = true;
    final deps = Dependencies.of(context);
    // bootstrapApp and the test helper always wire the statistics access service.
    _controller = StatisticsAccessController(
      widget.teamProfileId,
      deps.statisticsAccess!,
      currentUserId: deps.session.user?.id,
    )..load();
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    return AppScaffold(
      title: l10n.statsAccessTitle,
      backPath: Routes.profile,
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(AppSpacing.md),
        child: StatisticsAccessSection(controller: _controller),
      ),
    );
  }
}
