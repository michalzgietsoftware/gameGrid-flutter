import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../../components/app_error_message.dart';
import '../../components/confirm_dialog.dart';
import '../../components/copy_link_button.dart';
import '../../components/match_qr_code.dart';
import '../../components/qr_actions.dart';
import '../../components/referee_avatar.dart';
import '../../controllers/match_referee_controller.dart';
import '../../controllers/match_live_controller.dart';
import '../../design/tokens.dart';
import '../../domain/match_display_status.dart';
import '../../domain/match_public_url.dart';
import '../../l10n/generated/app_localizations.dart';
import '../../models/match.dart';
import '../../models/match_referee.dart';
import '../league/assign_referee_sheet.dart';
import '../../design/tonal_button_style.dart';

/// The owner's block under the teams (S44, S86, S88). Built only for the league owner.
///
/// Order: the follow code (S88, any status, not built without a `SITE_URL`), beside it the share
/// control (S115: the copy link button for a public league, a hint for a private one, nothing for an
/// archived league), then the
/// referee block: the button while the match is scheduled, the referee code once it is shown, and a
/// hint after the start. A live match also gets the cancel button, which asks for confirmation first.
class MatchOwnerSection extends StatelessWidget {
  const MatchOwnerSection({
    super.key,
    required this.match,
    required this.controller,
    required this.siteUrl,
    required this.leagueIsPublic,
    required this.leagueIsArchived,
    this.referees,
    this.onReviewResult,
  });

  final Match match;
  final MatchLiveController controller;

  /// `SITE_URL`; empty means no follow code and no referee code.
  final String siteUrl;

  /// The league's `is_public`: a public league gets the copy link button, a private one the hint.
  final bool leagueIsPublic;

  /// An archived league shows no share control and no hint (S115).
  final bool leagueIsArchived;

  /// The league's referee assignments (S64). Null hides the referee avatar and the picker entry.
  final MatchRefereeController? referees;

  /// Opens the pending referee result (S107); null when no result awaits the decision.
  final VoidCallback? onReviewResult;

  @override
  Widget build(BuildContext context) {
    final referees = this.referees;
    return ListenableBuilder(
      listenable: referees == null
          ? controller
          : Listenable.merge([controller, referees]),
      builder: (context, _) {
        final l10n = AppLocalizations.of(context);
        final referee = referees?.refereeFor(match.id);
        final showPicker =
            referees != null && match.status == MatchStatus.scheduled;
        final spectatorUrl = siteUrl.isEmpty
            ? null
            : matchPublicUrl(siteUrl, match.id);
        final scheduled = controller.showRefereeQr;
        final live = controller.displayStatus == MatchDisplayStatus.live;
        final refereeData = scheduled ? controller.refereeQrData : null;
        final showHint = !scheduled && match.startedAt != null;
        final showButton = controller.canShowRefereeQr && refereeData == null;
        if (spectatorUrl == null &&
            refereeData == null &&
            !showButton &&
            !showHint &&
            !live &&
            referee == null &&
            !showPicker &&
            onReviewResult == null) {
          return const SizedBox.shrink();
        }
        return Padding(
          padding: const EdgeInsets.symmetric(vertical: AppSpacing.lg),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Wrap(
                alignment: WrapAlignment.start,
                spacing: AppSpacing.lg,
                runSpacing: AppSpacing.lg,
                children: [
                  if (onReviewResult != null)
                    FilledButton.tonal(
                      style: tonalButtonStyle(context),
                      onPressed: onReviewResult,
                      child: Text(l10n.resultReviewButton),
                    ),
                  if (referee != null || showPicker)
                    _RefereeEntry(
                      referee: referee,
                      onPick: showPicker
                          ? () => showAssignRefereeSheet(
                              context,
                              referees: referees,
                              matchId: match.id,
                            )
                          : null,
                    ),
                  if (spectatorUrl != null)
                    _SpectatorCode(
                      url: spectatorUrl,
                      title: l10n.matchTitle(
                        match.homeTeam.name,
                        match.awayTeam.name,
                      ),
                      // Download and print only for a public, non-archived league (S116).
                      showActions: leagueIsPublic && !leagueIsArchived,
                    ),
                  if (spectatorUrl != null && !leagueIsArchived)
                    _ShareLink(url: spectatorUrl, isPublic: leagueIsPublic),
                  if (refereeData != null)
                    _RefereeCode(
                      data: refereeData,
                      expiresAt: controller.invite?.expiresAt,
                    ),
                  if (showButton) _ShowRefereeButton(controller: controller),
                  if (showHint)
                    SizedBox(
                      width: MatchQrCode.size,
                      child: Text(
                        l10n.matchRefereeQrStarted,
                        style: Theme.of(context).textTheme.bodyMedium,
                      ),
                    ),
                ],
              ),
              if (controller.inviteError case final error?)
                _ErrorText(text: appErrorMessage(context, error)),
              if (live) ...[
                const SizedBox(height: AppSpacing.md),
                _AbortButton(controller: controller),
                if (controller.abortError case final error?)
                  _ErrorText(text: appErrorMessage(context, error)),
              ],
            ],
          ),
        );
      },
    );
  }
}

/// The spectator QR code (S88) with the download and print actions under it (S116). The referee
/// code never gets them: its link is a one-time credential.
class _SpectatorCode extends StatelessWidget {
  const _SpectatorCode({
    required this.url,
    required this.title,
    required this.showActions,
  });

  final String url;

  /// The match title: the caption of the code and the base of the PNG file name.
  final String title;
  final bool showActions;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final code = MatchQrCode(
      data: url,
      semanticsLabel: l10n.matchQrSpectatorLabel,
      caption: l10n.matchQrSpectatorCaption,
    );
    if (!showActions) return code;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        code,
        const SizedBox(height: AppSpacing.sm),
        SizedBox(
          width: MatchQrCode.size,
          child: QrActions(url: url, caption: title, fileBaseName: title),
        ),
      ],
    );
  }
}

/// Copies the match's public link (S115) when the league is public, else the private hint.
class _ShareLink extends StatelessWidget {
  const _ShareLink({required this.url, required this.isPublic});

  final String url;
  final bool isPublic;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    if (!isPublic) {
      return SizedBox(
        width: MatchQrCode.size,
        child: Text(
          l10n.matchShareHintPrivate,
          style: Theme.of(context).textTheme.bodyMedium,
        ),
      );
    }
    return CopyLinkButton(url: url, label: l10n.shareCopyLink);
  }
}

/// The referee code of the current invite, with its expiry time under it (local clock time).
class _RefereeCode extends StatelessWidget {
  const _RefereeCode({required this.data, required this.expiresAt});

  final String data;
  final DateTime? expiresAt;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final expires = expiresAt;
    final locale = Localizations.localeOf(context).toLanguageTag();
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        MatchQrCode(
          data: data,
          semanticsLabel: l10n.matchRefereeQrLabel,
          caption: l10n.matchRefereeQrLabel,
        ),
        if (expires != null) ...[
          const SizedBox(height: AppSpacing.sm),
          SizedBox(
            width: MatchQrCode.size,
            child: Text(
              l10n.matchRefereeQrExpires(
                DateFormat.Hm(locale).format(expires.toLocal()),
              ),
              style: Theme.of(context).textTheme.bodyMedium,
            ),
          ),
        ],
      ],
    );
  }
}

/// Asks the controller for a referee invite. Disabled while the request is in flight.
class _ShowRefereeButton extends StatelessWidget {
  const _ShowRefereeButton({required this.controller});

  final MatchLiveController controller;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    return FilledButton(
      onPressed: controller.isCreatingInvite
          ? null
          : controller.showRefereeQrCode,
      child: Text(l10n.matchRefereeQrShow),
    );
  }
}

/// Cancels a live match after the confirmation dialog. The dialog keeps itself open on an error.
class _AbortButton extends StatelessWidget {
  const _AbortButton({required this.controller});

  final MatchLiveController controller;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    return Align(
      alignment: AlignmentDirectional.centerStart,
      child: OutlinedButton(
        onPressed: controller.isAborting
            ? null
            : () => showConfirmDialog(
                context,
                title: l10n.matchAbortLive,
                message: l10n.matchAbortLiveConfirm,
                confirmLabel: l10n.matchAbortLive,
                destructive: true,
                onConfirm: controller.abortLive,
              ),
        child: Text(l10n.matchAbortLive),
      ),
    );
  }
}

class _ErrorText extends StatelessWidget {
  const _ErrorText({required this.text});

  final String text;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(top: AppSpacing.sm),
      child: Text(
        text,
        style: Theme.of(context).textTheme.bodyMedium
            ?.copyWith(color: Theme.of(context).colorScheme.error),
      ),
    );
  }
}

/// The assigned referee of the match as an avatar, and the button that opens the picker (S64).
class _RefereeEntry extends StatelessWidget {
  const _RefereeEntry({required this.referee, required this.onPick});

  final MatchReferee? referee;

  /// Null when the match cannot take a new referee (not scheduled), so only the avatar shows.
  final VoidCallback? onPick;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        if (referee != null)
          RefereeAvatar(referee: referee!, size: MatchQrCode.size / 2),
        if (onPick != null) ...[
          const SizedBox(height: AppSpacing.sm),
          OutlinedButton.icon(
            onPressed: onPick,
            icon: const Icon(Icons.sports_outlined),
            label: Text(l10n.refereeAssign),
          ),
        ],
      ],
    );
  }
}
