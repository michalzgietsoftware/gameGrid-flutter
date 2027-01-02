import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../../app_dependencies.dart';
import '../../components/app_scaffold.dart';
import '../../components/error_view.dart';
import '../../components/loading_view.dart';
import '../../components/breakpoints.dart';
import '../../components/page_heading.dart';
import '../../components/test_id.dart';
import '../../controllers/base_controller.dart';
import '../../controllers/match_detail_controller.dart';
import '../../controllers/match_live_controller.dart';
import '../../controllers/match_referee_controller.dart';
import '../../design/tokens.dart';
import '../../l10n/generated/app_localizations.dart';
import '../../models/match_detail.dart';
import '../../models/match_live.dart';
import '../../router/routes.dart';
import '../not_found_page.dart';
import 'match_centre.dart';
import 'match_owner_section.dart';
import 'match_team_block.dart';
import 'result_approval_dialog.dart';

/// Public match page (S43, `/matches/:matchId`): reachable without a session.
///
/// League link (to the league page), the two team blocks and the centre (see [MatchCentre]): the live
/// score while a referee has started the match (S86), the score for a FINISHED match, otherwise the
/// local date and time. The state lives in [MatchDetailController] (the match) and [MatchLiveController]
/// (the live row, the owner's referee actions and the 10 s poll); both are created here from
/// [Dependencies] and recreated when the route's match id changes. NotFound shows the app's 404 page.
class MatchPage extends StatefulWidget {
  const MatchPage({super.key, required this.matchId});

  final String matchId;

  @override
  State<MatchPage> createState() => _MatchPageState();
}

class _MatchPageState extends State<MatchPage> with WidgetsBindingObserver {
  bool _initialised = false;
  late MatchDetailController _detail;
  late MatchLiveController _live;

  /// Referee assignments of the match's league (S64), created for the owner once the match is loaded.
  MatchRefereeController? _referees;

  @override
  void initState() {
    super.initState();
    // The poll pauses while the app is hidden (background, hidden web tab) and resumes after.
    WidgetsBinding.instance.addObserver(this);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_initialised) return;
    _initialised = true;
    _createControllers(widget.matchId);
  }

  @override
  void didUpdateWidget(MatchPage oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.matchId != oldWidget.matchId) {
      // Another match on the same route: never show the previous one under the new id.
      _disposeControllers();
      _createControllers(widget.matchId);
    }
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      _live.startLivePolling();
    } else {
      _live.stopLivePolling();
    }
  }

  void _createControllers(String matchId) {
    final deps = Dependencies.of(context);
    final session = deps.session;
    final detail = MatchDetailController(
      deps.matches,
      matchId,
      currentUserId: () => session.user?.id,
    );
    final live = MatchLiveController(
      deps.matchLive,
      detail,
      siteUrl: deps.siteUrl,
    );
    _detail = detail;
    _live = live;
    // Polling starts once the match is loaded; a retry after an error starts it again.
    _load();
  }

  void _load() {
    final live = _live;
    _detail.load().then((_) => live.startLivePolling());
  }

  void _disposeControllers() {
    _live.dispose();
    _detail.dispose();
    _referees?.dispose();
    _referees = null;
  }

  /// The owner's referee controller (S64, one per page): the picker is owner and admin only, and the
  /// public visitor gets no referee data. Null without the referee services.
  MatchRefereeController? _refereesFor(String leagueId) {
    final deps = Dependencies.of(context);
    final service = deps.matchReferees;
    final favourites = deps.favouriteReferees;
    if (service == null || favourites == null) return null;
    return _referees ??= MatchRefereeController(leagueId, service, favourites)
      ..load();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _disposeControllers();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: Listenable.merge([_detail, _live, _live.live]),
      builder: (context, _) {
        if (_detail.isNotFound) return const NotFoundPage();
        final error = _detail.error;
        if (_detail.state == ViewState.error && error != null) {
          return AppScaffold(
            body: ErrorView(error: error, onRetry: _load),
          );
        }
        final detail = _detail.detail;
        if (detail == null) {
          return const AppScaffold(body: LoadingView());
        }
        final l10n = AppLocalizations.of(context);
        final title = l10n.matchTitle(
          detail.match.homeTeam.name,
          detail.match.awayTeam.name,
        );
        final isOwner = _detail.isOwner;
        final referees = isOwner ? _refereesFor(detail.league.id) : null;
        return AppScaffold(
          title: title,
          // The league is the parent of a match; the route table cannot name it, so the page does.
          backPath: leagueLocation(detail.league.id, isOwner: isOwner),
          body: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              PageHeading(title),
              Expanded(
                child: _MatchBody(
                  detail: detail,
                  live: _live.live.value,
                  isOwner: isOwner,
                  liveController: _live,
                  referees: referees,
                ),
              ),
            ],
          ),
        );
      },
    );
  }
}

/// The league location a visitor may open from a match: the admin league page (`/leagues/:id`,
/// protected) for the owner only; everyone else, anonymous visitors included, gets the public
/// league page (S45), which needs no session. A protected link here would send a signed-out
/// visitor to login.
String leagueLocation(String leagueId, {required bool isOwner}) =>
    isOwner ? Routes.leaguePath(leagueId) : Routes.publicLeaguePath(leagueId);

/// League link, the teams on both sides, the centre column and, for the league owner, the owner section.
/// Opens the pending result for the owner (S107). A saved result or an approval refreshes the match page.
Future<void> _reviewResult(
  BuildContext context,
  MatchDetail detail,
  MatchLiveController live,
) async {
  final saved = await reviewPendingResult(
    context,
    matches: Dependencies.of(context).matches,
    leagueId: detail.league.id,
    match: detail.match,
  );
  if (saved && context.mounted) await live.detail.refresh();
}

class _MatchBody extends StatelessWidget {
  const _MatchBody({
    required this.detail,
    required this.live,
    required this.isOwner,
    required this.liveController,
    this.referees,
  });

  final MatchDetail detail;
  final MatchLive? live;

  /// Only the owner gets the QR codes and the abort button: the widgets are not built for anyone else.
  final bool isOwner;
  final MatchLiveController liveController;

  /// The referee assignments for the owner's picker (S64); null for everyone else.
  final MatchRefereeController? referees;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final match = detail.match;
    final league = detail.league;
    return SingleChildScrollView(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const SizedBox(height: AppSpacing.md),
          Center(
            child: TextButton(
              onPressed: () =>
                  context.push(leagueLocation(league.id, isOwner: isOwner)),
              child: Text(
                l10n.matchLeagueLink(league.name, league.seasonName),
                textAlign: TextAlign.center,
              ),
            ),
          ),
          const SizedBox(height: AppSpacing.lg),
          // The centre is capped, not fixed: at large text scales it grows, and the team names
          // take the rest of the row (the page scrolls vertically when it still does not fit).
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: TestId(
                  'match-home-team',
                  child: MatchTeamBlock(team: match.homeTeam),
                ),
              ),
              ConstrainedBox(
                constraints: BoxConstraints(
                  minWidth: 96,
                  // Wide views give the centre room for a full row of set chips.
                  maxWidth: isWide(context) ? 288 : 144,
                ),
                child: ValueListenableBuilder<bool>(
                  valueListenable: liveController.awaitingConfirmation,
                  builder: (context, awaiting, _) => MatchCentre(
                    match: match,
                    live: live,
                    awaitingConfirmation: awaiting,
                  ),
                ),
              ),
              Expanded(
                child: TestId(
                  'match-away-team',
                  child: MatchTeamBlock(team: match.awayTeam),
                ),
              ),
            ],
          ),
          if (isOwner)
            ValueListenableBuilder<bool>(
              valueListenable: liveController.awaitingConfirmation,
              builder: (context, awaiting, _) => MatchOwnerSection(
                match: match,
                controller: liveController,
                siteUrl: liveController.siteUrl,
                leagueIsPublic: league.isPublic,
                leagueIsArchived: league.isArchived,
                referees: referees,
                onReviewResult: awaiting
                    ? () => _reviewResult(context, detail, liveController)
                    : null,
              ),
            ),
        ],
      ),
    );
  }
}
