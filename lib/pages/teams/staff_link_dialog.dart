import 'package:flutter/material.dart';

import '../../components/app_error_message.dart';
import '../../components/copy_link_button.dart';
import '../../components/qr_dialog.dart';
import '../../components/snackbar_service.dart';
import '../../controllers/staff_link_controller.dart';
import '../../design/component_tokens.dart';
import '../../design/tokens.dart';
import '../../domain/result.dart';
import '../../domain/staff_link_url.dart';
import '../../l10n/generated/app_localizations.dart';
import '../../models/staff_link.dart';
import '../../models/team_person.dart';
import '../../design/tonal_button_style.dart';

/// The manager's actions on a statistician entry (S109), shown in the edit form of the person: "This is
/// me" links the manager's own account, "Invite to the statistician role" creates a single-use link.
///
/// Shown only for an entry with the statistician role that has no account yet. The invite needs the
/// public site URL ([siteUrl], `SITE_URL`); without it the invite is left out, as the league share does.
/// [onLinked] runs after the manager's account is linked, so the editor refreshes its roster.
class StaffLinkActions extends StatefulWidget {
  const StaffLinkActions({
    super.key,
    required this.controller,
    required this.person,
    required this.teamName,
    required this.siteUrl,
    this.onLinked,
  });

  final StaffLinkController controller;
  final TeamPerson person;
  final String teamName;
  final String siteUrl;
  final VoidCallback? onLinked;

  @override
  State<StaffLinkActions> createState() => _StaffLinkActionsState();
}

class _StaffLinkActionsState extends State<StaffLinkActions> {
  bool _linked = false;

  bool get _isStatisticianEntry =>
      widget.person.roles.contains(TeamRole.statistician);

  Future<void> _thisIsMe() async {
    final linked = await showThisIsMeDialog(
      context,
      widget.controller,
      person: widget.person,
      teamName: widget.teamName,
    );
    if (!linked || !mounted) return;
    setState(() => _linked = true);
    const SnackbarService().showSuccess(
      context,
      AppLocalizations.of(context).staffLinkAccepted(widget.teamName),
    );
    widget.onLinked?.call();
  }

  Future<void> _invite() async {
    final result = await widget.controller.createLink(widget.person.id);
    if (!mounted) return;
    switch (result) {
      case Ok<ClaimLink>(:final value):
        await showStaffInviteDialog(
          context,
          url: staffLinkUrl(widget.siteUrl, value.token),
          teamName: widget.teamName,
        );
        widget.controller.clearLink();
      case Err<ClaimLink>():
        // The controller keeps the error and the widget shows it.
        break;
    }
  }

  @override
  Widget build(BuildContext context) {
    if (!_isStatisticianEntry || widget.person.isAccountLinked || _linked) {
      return const SizedBox.shrink();
    }
    final l10n = AppLocalizations.of(context);
    final showInvite = widget.siteUrl.isNotEmpty;
    return ListenableBuilder(
      listenable: widget.controller,
      builder: (context, _) {
        final busy = widget.controller.busy;
        final error = widget.controller.error;
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              l10n.teamRoleStatistician,
              style: Theme.of(context).textTheme.titleSmall,
            ),
            const SizedBox(height: AppSpacing.xs),
            Wrap(
              spacing: AppSpacing.sm,
              runSpacing: AppSpacing.xs,
              children: [
                FilledButton.tonal(
                  onPressed: busy ? null : _thisIsMe,
                  style: tonalButtonStyle(
                    context,
                    minimumSize: const Size(
                      0,
                      AppComponentTokens.controlMinHeight,
                    ),
                  ),
                  child: Text(l10n.staffLinkThisIsMe),
                ),
                if (showInvite)
                  FilledButton.tonal(
                    onPressed: busy ? null : _invite,
                    style: tonalButtonStyle(
                      context,
                      minimumSize: const Size(
                        0,
                        AppComponentTokens.controlMinHeight,
                      ),
                    ),
                    child: Text(l10n.staffLinkInvite),
                  ),
              ],
            ),
            if (error != null)
              Text(
                appErrorMessage(context, error),
                style: TextStyle(color: AppColors.stateWarning(context)),
              ),
          ],
        );
      },
    );
  }
}

/// The "This is me" confirmation: the declaration checkbox and the confirm button. Completes with true
/// when the link was made; a failure stays in the dialog.
Future<bool> showThisIsMeDialog(
  BuildContext context,
  StaffLinkController controller, {
  required TeamPerson person,
  required String teamName,
}) async {
  final linked = await showDialog<bool>(
    context: context,
    builder: (_) => _ThisIsMeDialog(
      controller: controller,
      personId: person.id,
      teamName: teamName,
    ),
  );
  return linked ?? false;
}

class _ThisIsMeDialog extends StatefulWidget {
  const _ThisIsMeDialog({
    required this.controller,
    required this.personId,
    required this.teamName,
  });

  final StaffLinkController controller;
  final String personId;
  final String teamName;

  @override
  State<_ThisIsMeDialog> createState() => _ThisIsMeDialogState();
}

class _ThisIsMeDialogState extends State<_ThisIsMeDialog> {
  bool _declared = false;

  Future<void> _confirm() async {
    final result = await widget.controller.linkSelf(
      widget.personId,
      declarationAccepted: _declared,
    );
    if (!mounted) return;
    if (result is Ok<void>) Navigator.of(context).pop(true);
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    return ListenableBuilder(
      listenable: widget.controller,
      builder: (context, _) {
        final busy = widget.controller.busy;
        final error = widget.controller.error;
        return AlertDialog(
          title: Text(l10n.staffLinkThisIsMe),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              CheckboxListTile(
                value: _declared,
                contentPadding: EdgeInsets.zero,
                controlAffinity: ListTileControlAffinity.leading,
                title: Text(l10n.staffLinkDeclaration(widget.teamName)),
                onChanged: busy
                    ? null
                    : (value) => setState(() => _declared = value ?? false),
              ),
              if (error != null)
                Text(
                  appErrorMessage(context, error),
                  style: TextStyle(color: AppColors.stateWarning(context)),
                ),
            ],
          ),
          actions: [
            TextButton(
              onPressed: busy ? null : () => Navigator.of(context).pop(false),
              child: Text(l10n.commonCancel),
            ),
            FilledButton(
              onPressed: busy ? null : _confirm,
              child: Text(l10n.staffLinkThisIsMe),
            ),
          ],
        );
      },
    );
  }
}

/// The invite of a statistician entry: the hint, the link with copy, the QR code and close. The link is
/// shown only while this dialog is open; the caller clears the controller's link after it.
Future<void> showStaffInviteDialog(
  BuildContext context, {
  required String url,
  required String teamName,
}) {
  return showDialog<void>(
    context: context,
    builder: (dialogContext) {
      final l10n = AppLocalizations.of(dialogContext);
      return AlertDialog(
        title: Text(l10n.staffLinkInvite),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(l10n.staffLinkInviteHint),
            const SizedBox(height: AppSpacing.md),
            CopyLinkButton(url: url, label: l10n.shareCopyLink),
            const SizedBox(height: AppSpacing.sm),
            FilledButton.tonalIcon(
              onPressed: () => showQrDialog(
                dialogContext,
                url: url,
                caption: teamName,
                title: l10n.staffLinkInvite,
                fileBaseName: teamName,
              ),
              icon: const Icon(Icons.qr_code),
              label: Text(l10n.qrShow),
              style: tonalButtonStyle(
                context,
                minimumSize: const Size(0, AppComponentTokens.controlMinHeight),
              ),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(),
            child: Text(l10n.qrClose),
          ),
        ],
      );
    },
  );
}
