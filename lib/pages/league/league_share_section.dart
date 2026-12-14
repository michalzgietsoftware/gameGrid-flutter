import 'package:flutter/material.dart';

import '../../app_dependencies.dart';
import '../../components/copy_link_button.dart';
import '../../components/match_qr_code.dart';
import '../../components/qr_actions.dart';
import '../../design/tokens.dart';
import '../../domain/public_league_url.dart';
import '../../l10n/generated/app_localizations.dart';
import '../../models/league.dart';

/// The owner's share block under the visibility switch of the league header (S115, S116).
///
/// Archived: nothing. Private: a hint that points to the switch above it. Public, with `SITE_URL` set:
/// the copy link button, then the league QR code (S116) with the download and print actions under it.
/// Public without `SITE_URL`: nothing (the public URL cannot be built). Null means "build nothing".
Widget? leagueShareSection(BuildContext context, League league) {
  if (league.archivedAt != null) return null;
  final l10n = AppLocalizations.of(context);
  if (!league.isPublic) {
    return Text(
      l10n.leagueShareHintPrivate,
      style: Theme.of(context).textTheme.bodyMedium,
    );
  }
  final siteUrl = Dependencies.of(context).siteUrl;
  if (siteUrl.isEmpty) return null;
  final url = publicLeagueUrl(siteUrl, league.id);
  return Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    mainAxisSize: MainAxisSize.min,
    children: [
      Align(
        alignment: AlignmentDirectional.centerStart,
        child: CopyLinkButton(url: url, label: l10n.shareCopyLink),
      ),
      const SizedBox(height: AppSpacing.md),
      MatchQrCode(
        data: url,
        semanticsLabel: l10n.leagueQrLabel,
        caption: l10n.leagueQrCaption,
      ),
      const SizedBox(height: AppSpacing.sm),
      SizedBox(
        width: MatchQrCode.size,
        child: QrActions(
          url: url,
          caption: league.name,
          fileBaseName: league.name,
        ),
      ),
    ],
  );
}
