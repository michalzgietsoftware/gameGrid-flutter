import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';

import '../../app_dependencies.dart';
import '../../components/app_scaffold.dart';
import '../../components/error_view.dart';
import '../../components/loading_view.dart';
import '../../components/match_qr_code.dart';
import '../../controllers/base_controller.dart';
import '../../controllers/match_detail_controller.dart';
import '../../domain/match_public_url.dart';
import '../../domain/match_qr_payload.dart';
import '../../design/component_tokens.dart';
import '../../design/tokens.dart';
import '../../l10n/generated/app_localizations.dart';
import '../../models/match.dart';
import '../../models/match_detail.dart';
import '../../models/set_scores.dart';
import '../../router/routes.dart';
import '../not_found_page.dart';
import 'match_team_block.dart';

/// Public match page (S43, `/matches/:matchId`): reachable without a session.
///
/// League link (to the league page), the two team blocks and the centre: the score with the set
/// chips for a FINISHED match, otherwise the local date and time. The state lives in
/// [MatchDetailController]; NotFound shows the app's 404 page. The controller is created in State
/// from [Dependencies] and reloaded when the route's match id changes.
class MatchPage extends StatefulWidget {
  const MatchPage({super.key, required this.matchId});

  final String matchId;

  @override
  State<MatchPage> createState() => _MatchPageState();
}

class _MatchPageState extends State<MatchPage> {
  bool _initialised = false;
  late MatchDetailController _controller;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_initialised) return;
    _initialised = true;
    _controller = _createController(widget.matchId);
  }

  @override
  void didUpdateWidget(MatchPage oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.matchId != oldWidget.matchId) {
      // Another match on the same route: never show the previous one under the new id.
      _controller.dispose();
      _controller = _createController(widget.matchId);
    }
  }

  MatchDetailController _createController(String matchId) {
    final deps = Dependencies.of(context);
    final session = deps.session;
    return MatchDetailController(
      deps.matches,
      matchId,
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
        if (_controller.state == ViewState.error && error != null) {
          return AppScaffold(
            body: ErrorView(error: error, onRetry: _controller.load),
          );
        }
        final detail = _controller.detail;
        if (detail == null) {
          return const AppScaffold(body: LoadingView());
        }
        final l10n = AppLocalizations.of(context);
        final title = l10n.matchTitle(
          detail.match.homeTeam.name,
          detail.match.awayTeam.name,
        );
        return Title(
          title: title,
          color: Theme.of(context).colorScheme.primary,
          child: AppScaffold(
            title: title,
            // The league is the parent of a match; the route table cannot name it, so the page does.
            backPath: leagueLocation(
              detail.league.id,
              isOwner: _controller.isOwner,
            ),
            body: _MatchBody(
              detail: detail,
              isOwner: _controller.isOwner,
              siteUrl: Dependencies.of(context).siteUrl,
            ),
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

/// League link, the teams on both sides, the centre column and, for the league owner, the QR codes.
class _MatchBody extends StatelessWidget {
  const _MatchBody({
    required this.detail,
    required this.isOwner,
    required this.siteUrl,
  });

  final MatchDetail detail;

  /// Only the owner gets the QR codes: the widgets are not built for anyone else.
  final bool isOwner;

  /// `SITE_URL` for the spectator code; empty means no spectator code.
  final String siteUrl;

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
              Expanded(child: MatchTeamBlock(team: match.homeTeam)),
              ConstrainedBox(
                constraints: const BoxConstraints(minWidth: 96, maxWidth: 144),
                child: _Centre(match: match),
              ),
              Expanded(child: MatchTeamBlock(team: match.awayTeam)),
            ],
          ),
          if (isOwner) _QrCodes(detail: detail, siteUrl: siteUrl),
        ],
      ),
    );
  }
}

/// The owner's QR codes. The spectator code (opens this page; any status; not built when
/// [siteUrl] is empty) comes first, the referee code (payload unchanged, SCHEDULED only) second.
/// The Wrap puts them side by side on wide widths and stacks them on narrow ones.
class _QrCodes extends StatelessWidget {
  const _QrCodes({required this.detail, required this.siteUrl});

  final MatchDetail detail;
  final String siteUrl;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final match = detail.match;
    final spectatorUrl = siteUrl.isEmpty
        ? null
        : matchPublicUrl(siteUrl, match.id);
    final showReferee = match.status == MatchStatus.scheduled;
    if (spectatorUrl == null && !showReferee) return const SizedBox.shrink();
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: AppSpacing.lg),
      child: Wrap(
        alignment: WrapAlignment.start,
        spacing: AppSpacing.lg,
        runSpacing: AppSpacing.lg,
        children: [
          if (spectatorUrl != null)
            MatchQrCode(
              data: spectatorUrl,
              semanticsLabel: l10n.matchQrSpectatorLabel,
              caption: l10n.matchQrSpectatorCaption,
            ),
          if (showReferee)
            MatchQrCode(
              data: matchQrPayload(detail),
              semanticsLabel: l10n.matchQrLabel,
              caption: l10n.matchQrRefereeCaption,
            ),
        ],
      ),
    );
  }
}

/// Score and set chips for a FINISHED match with both scores; the local date and time otherwise.
/// The status text ends both: FINISHED or SCHEDULED, read from the match status.
class _Centre extends StatelessWidget {
  const _Centre({required this.match});

  final Match match;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final theme = Theme.of(context);
    final finished = match.status == MatchStatus.finished;
    final home = match.homeScore;
    final away = match.awayScore;
    if (finished && home != null && away != null) {
      final sets = match.setScores?.sets ?? const <SetScore>[];
      return Column(
        children: [
          Semantics(
            label: l10n.matchScoreLabel('$home', '$away'),
            excludeSemantics: true,
            child: FittedBox(
              fit: BoxFit.scaleDown,
              child: Text(
                '$home:$away',
                style: theme.textTheme.headlineMedium?.copyWith(
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
          ),
          if (sets.isNotEmpty) ...[
            const SizedBox(height: AppSpacing.sm),
            Wrap(
              alignment: WrapAlignment.center,
              spacing: AppSpacing.xs,
              runSpacing: AppSpacing.xs,
              children: [for (final set in sets) _SetChip(set: set)],
            ),
          ],
          const SizedBox(height: AppSpacing.sm),
          Text(l10n.matchStatusFinished, style: theme.textTheme.labelMedium),
        ],
      );
    }
    final locale = Localizations.localeOf(context).toLanguageTag();
    final when = DateFormat.yMMMMEEEEd(locale)
        .add_Hm()
        .format(match.scheduledAt.toLocal());
    final statusLabel = finished
        ? l10n.matchStatusFinished
        : l10n.matchStatusScheduled;
    return Column(
      children: [
        Text(
          when,
          textAlign: TextAlign.center,
          style: theme.textTheme.bodyLarge,
        ),
        const SizedBox(height: AppSpacing.sm),
        Text(statusLabel, style: theme.textTheme.labelMedium),
      ],
    );
  }
}

/// One set as `home:away` in a pill like the status pill of the schedule. Read as the score
/// label, not as the raw text.
class _SetChip extends StatelessWidget {
  const _SetChip({required this.set});

  final SetScore set;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    return Semantics(
      label: l10n.matchScoreLabel('${set.home}', '${set.away}'),
      excludeSemantics: true,
      child: DecoratedBox(
        decoration: BoxDecoration(
          color: AppColors.surfaceVariant(context),
          border: Border.all(color: AppColors.border(context)),
          borderRadius: BorderRadius.circular(AppComponentTokens.chipRadius),
        ),
        child: Padding(
          padding: const EdgeInsets.symmetric(
            horizontal: AppSpacing.sm,
            vertical: AppSpacing.xs,
          ),
          child: Text(
            '${set.home}:${set.away}',
            style: Theme.of(context).textTheme.labelLarge,
          ),
        ),
      ),
    );
  }
}
