import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../../app_dependencies.dart';
import '../../components/app_scaffold.dart';
import '../../components/pinned_tab_bar_delegate.dart';
import '../../components/error_view.dart';
import '../../components/loading_view.dart';
import '../../controllers/base_controller.dart';
import '../../controllers/public_league_controller.dart';
import '../../design/tokens.dart';
import '../../l10n/generated/app_localizations.dart';
import '../../router/routes.dart';
import '../league/league_header.dart';
import '../league/schedule_tab.dart';
import '../league/standings_tab.dart';
import '../not_found_page.dart';

/// Public league page (S45, `/public/leagues/:leagueId`): standings and match list of a public league,
/// read-only, for anyone (no session needed).
///
/// The header is the league's own [LeagueHeader]; the tabs reuse the league page's [StandingsTab] and
/// [ScheduleTab] in read-only mode, so there is no result dialog and no team or schedule action. Match
/// rows link to the match page (S43). The owner also sees an "Open in admin" link to the league page.
/// NotFound (private, unknown or malformed id) shows the app's 404 page. The controller is created in
/// State from [Dependencies] and reloaded when the route's league id changes.
class PublicLeaguePage extends StatefulWidget {
  const PublicLeaguePage({super.key, required this.leagueId});

  final String leagueId;

  @override
  State<PublicLeaguePage> createState() => _PublicLeaguePageState();
}

class _PublicLeaguePageState extends State<PublicLeaguePage> {
  bool _initialised = false;
  late PublicLeagueController _controller;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_initialised) return;
    _initialised = true;
    _controller = _createController(widget.leagueId);
  }

  @override
  void didUpdateWidget(PublicLeaguePage oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.leagueId != oldWidget.leagueId) {
      // Another league on the same route: never show the previous one under the new id.
      _controller.dispose();
      _controller = _createController(widget.leagueId);
    }
  }

  PublicLeagueController _createController(String leagueId) {
    final deps = Dependencies.of(context);
    final session = deps.session;
    return PublicLeagueController(
      deps.leagues,
      deps.teams,
      deps.matches,
      leagueId,
      currentUserId: () => session.user?.id,
    )..load();
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: _controller,
      builder: (context, _) {
        if (_controller.isNotFound) return const NotFoundPage();
        final error = _controller.error;
        final l10n = AppLocalizations.of(context);
        if (_controller.state == ViewState.error && error != null) {
          return AppScaffold(
            body: ErrorView(error: error, onRetry: _controller.load),
          );
        }
        final league = _controller.league;
        if (league == null) return const AppScaffold(body: LoadingView());
        return AppScaffold(
          title: league.name,
          // The header scrolls away and the tabs stay pinned (S51), as on the league page.
          body: DefaultTabController(
            length: 2,
            child: NestedScrollView(
              headerSliverBuilder: (context, innerBoxIsScrolled) => [
                SliverToBoxAdapter(
                  child: Padding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: AppSpacing.md,
                    ),
                    child: LeagueHeader(league: league, showLifecycle: false),
                  ),
                ),
                SliverToBoxAdapter(
                  child: Padding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: AppSpacing.md,
                    ),
                    child: _ReadOnlyNotice(
                      isOwner: _controller.isOwner,
                      adminLabel: l10n.publicLeagueOpenAdmin,
                      leagueId: league.id,
                    ),
                  ),
                ),
                // The absorber takes the overlap of the pinned tab bar; each tab's scroll view injects it.
                SliverOverlapAbsorber(
                  handle: NestedScrollView.sliverOverlapAbsorberHandleFor(
                    context,
                  ),
                  sliver: SliverPersistentHeader(
                    pinned: true,
                    delegate: PinnedTabBarDelegate(
                      TabBar(
                        tabs: [
                          Tab(text: l10n.leagueTabStandings),
                          Tab(text: l10n.leagueTabSchedule),
                        ],
                      ),
                    ),
                  ),
                ),
              ],
              body: TabBarView(
                children: [
                  StandingsTab(controller: _controller.standings),
                  ScheduleTab(controller: _controller.schedule, readOnly: true),
                ],
              ),
            ),
          ),
        );
      },
    );
  }
}

/// The "Read-only view" label, and for the owner the link to the league page in the admin area.
class _ReadOnlyNotice extends StatelessWidget {
  const _ReadOnlyNotice({
    required this.isOwner,
    required this.adminLabel,
    required this.leagueId,
  });

  final bool isOwner;
  final String adminLabel;
  final String leagueId;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final color = AppColors.textSecondary(context);
    return Wrap(
      crossAxisAlignment: WrapCrossAlignment.center,
      spacing: AppSpacing.sm,
      runSpacing: AppSpacing.xs,
      children: [
        Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(Icons.visibility_outlined, size: 18, color: color),
            const SizedBox(width: AppSpacing.xs),
            // Flexible: the label wraps inside the row at large text scales (320 dp).
            Flexible(
              child: Text(
                l10n.publicLeagueReadOnly,
                style: Theme.of(context).textTheme.bodySmall
                    ?.copyWith(color: color),
              ),
            ),
          ],
        ),
        if (isOwner)
          TextButton(
            onPressed: () => context.push(Routes.leaguePath(leagueId)),
            child: Text(adminLabel),
          ),
      ],
    );
  }
}
