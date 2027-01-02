import 'package:flutter/material.dart';

import '../../app_dependencies.dart';
import '../../components/qr_dialog.dart';
import '../../design/component_tokens.dart';
import '../../domain/public_league_url.dart';
import '../../l10n/generated/app_localizations.dart';
import '../../models/league.dart';

/// The owner's share block under the visibility switch of the league header (S115, S116, S118).
///
/// Archived: nothing. Private: a hint that points to the switch above it. Public, with `SITE_URL` set:
/// one Share button (S166) that opens the QR dialog with Copy link, the QR, and on web Download QR and
/// Print QR. Public without `SITE_URL`: nothing (the public URL cannot be built). Null means "build nothing".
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
  return _ShareToolbar(
    url: publicLeagueUrl(siteUrl, league.id),
    leagueName: league.name,
  );
}

/// The one Share button (S166). It opens the QR dialog, which holds Copy link, the QR code, and on
/// web Download QR and Print QR.
class _ShareToolbar extends StatelessWidget {
  const _ShareToolbar({required this.url, required this.leagueName});

  final String url;
  final String leagueName;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    return Align(
      alignment: AlignmentDirectional.centerStart,
      child: OutlinedButton.icon(
        onPressed: () => showQrDialog(
          context,
          url: url,
          caption: leagueName,
          displayCaption: l10n.leagueQrCaption,
          title: l10n.leagueQrLabel,
          fileBaseName: leagueName,
          copyLinkLabel: l10n.shareCopyLink,
        ),
        icon: const Icon(Icons.share_outlined),
        label: Text(l10n.shareLeague),
        style: OutlinedButton.styleFrom(
          minimumSize: const Size(0, AppComponentTokens.controlMinHeight),
        ),
      ),
    );
  }
}
