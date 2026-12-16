import 'package:flutter/material.dart';

import '../../components/error_view.dart';
import '../../components/loading_view.dart';
import '../../components/standings_table.dart';
import '../../components/test_id.dart';
import '../../controllers/base_controller.dart';
import '../../controllers/standings_controller.dart';
import '../../design/tokens.dart';
import '../../l10n/generated/app_localizations.dart';
import 'tab_scroll_view.dart';

/// Standings tab of the league page (S40): the table of [controller]'s rows, or its loading, error
/// (with retry) and empty states.
///
/// The page creates and loads the controller. The tab only reads it, and pull to refresh calls its
/// silent refresh. A live region announces the result once per load (the loaded count, or the empty
/// text), through a hidden node for the table and the visible text for the empty state. A muted
/// notice tells the user when finished matches were left out because their final score is not legal
/// (`skippedMatches`). The table and the notice are slivers of one [TabScrollView], so pull to
/// refresh and the scroll of the page header work on the whole tab.
class StandingsTab extends StatelessWidget {
  const StandingsTab({super.key, required this.controller});

  final StandingsController controller;

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: controller,
      builder: (context, _) {
        final error = controller.error;
        if (controller.state == ViewState.error && error != null) {
          return ErrorView(error: error, onRetry: controller.load);
        }
        // isEmpty means nothing before the first load, so the state is checked first.
        if (controller.state == ViewState.idle ||
            controller.state == ViewState.loading) {
          return const LoadingView();
        }
        final l10n = AppLocalizations.of(context);
        final rows = [for (final ranked in controller.rows) ranked.row];
        if (rows.isEmpty) {
          return Center(
            child: Padding(
              padding: const EdgeInsets.all(AppSpacing.md),
              child: Semantics(
                liveRegion: true,
                child: Text(
                  l10n.standingsEmpty,
                  textAlign: TextAlign.center,
                  style: Theme.of(context).textTheme.bodyLarge,
                ),
              ),
            ),
          );
        }
        final skipped = controller.skippedMatches;
        // One scrollable for the whole tab: the table does not scroll on its own (S51), so every
        // row is reached by dragging the tab and the header scrolls away with it.
        return TabScrollView(
          onRefresh: controller.refresh,
          slivers: [
            if (skipped > 0)
              SliverToBoxAdapter(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    _SkippedNotice(count: skipped),
                    const SizedBox(height: AppSpacing.sm),
                  ],
                ),
              ),
            SliverToBoxAdapter(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  // Hidden live region: announces the loaded count, nothing is drawn. It sits with
                  // the table: a zero-height first sliver would drop its semantics node.
                  Semantics(
                    liveRegion: true,
                    label: l10n.standingsLoaded(rows.length),
                    excludeSemantics: true,
                    child: const SizedBox.shrink(),
                  ),
                  TestId(
                    'standings-table',
                    child: StandingsTable(rows: rows, scrollVertically: false),
                  ),
                ],
              ),
            ),
          ],
        );
      },
    );
  }
}

class _SkippedNotice extends StatelessWidget {
  const _SkippedNotice({required this.count});

  final int count;

  @override
  Widget build(BuildContext context) {
    final color = AppColors.textSecondary(context);
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Icon(Icons.info_outline, size: 18, color: color),
        const SizedBox(width: AppSpacing.xs),
        Expanded(
          child: Text(
            AppLocalizations.of(context).standingsSkippedNotice(count),
            style: Theme.of(context).textTheme.bodySmall
                ?.copyWith(color: color),
          ),
        ),
      ],
    );
  }
}
