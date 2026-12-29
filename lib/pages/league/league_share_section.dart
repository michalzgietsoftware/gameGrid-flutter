import 'package:flutter/material.dart';

import '../../app_dependencies.dart';
import '../../components/copy_link_button.dart';
import '../../components/qr_actions.dart';
import '../../components/qr_dialog.dart';
import '../../design/component_tokens.dart';
import '../../design/tokens.dart';
import '../../domain/public_league_url.dart';
import '../../l10n/generated/app_localizations.dart';
import '../../models/league.dart';
import '../../design/tonal_button_style.dart';

/// The owner's share block under the visibility switch of the league header (S115, S116, S118).
///
/// Archived: nothing. Private: a hint that points to the switch above it. Public, with `SITE_URL` set:
/// one row of actions, Copy link, Display QR (opens the QR dialog), and on web Download QR and Print
/// QR. Public without `SITE_URL`: nothing (the public URL cannot be built). Null means "build nothing".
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

/// The one-row share toolbar (S118). Owns the [QrActionRunner] shared by the row's Download and Print
/// buttons; the dialog has its own [QrActions].
class _ShareToolbar extends StatefulWidget {
  const _ShareToolbar({required this.url, required this.leagueName});

  final String url;
  final String leagueName;

  @override
  State<_ShareToolbar> createState() => _ShareToolbarState();
}

class _ShareToolbarState extends State<_ShareToolbar> {
  final QrActionRunner _runner = QrActionRunner();

  @override
  void dispose() {
    _runner.dispose();
    super.dispose();
  }

  void _openDialog(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    showQrDialog(
      context,
      url: widget.url,
      caption: widget.leagueName,
      displayCaption: l10n.leagueQrCaption,
      title: l10n.leagueQrLabel,
      fileBaseName: widget.leagueName,
    );
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final supported = Dependencies.of(context).fileDownload.isSupported;
    final buttonStyle = tonalButtonStyle(
      context,
      minimumSize: const Size(0, AppComponentTokens.controlMinHeight),
    );
    return Wrap(
      spacing: AppSpacing.sm,
      runSpacing: AppSpacing.sm,
      crossAxisAlignment: WrapCrossAlignment.center,
      children: [
        CopyLinkButton(url: widget.url, label: l10n.shareCopyLink),
        FilledButton.tonalIcon(
          onPressed: () => _openDialog(context),
          icon: const Icon(Icons.qr_code),
          label: Text(l10n.qrShow),
          style: buttonStyle,
        ),
        if (supported) ...[
          QrDownloadButton(
            runner: _runner,
            url: widget.url,
            caption: widget.leagueName,
            fileBaseName: widget.leagueName,
          ),
          QrPrintButton(
            runner: _runner,
            url: widget.url,
            caption: widget.leagueName,
          ),
        ],
      ],
    );
  }
}
