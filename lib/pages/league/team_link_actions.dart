import 'package:flutter/material.dart';

import '../../components/app_error_message.dart';
import '../../components/confirm_dialog.dart';
import '../../components/snackbar_service.dart';
import '../../controllers/teams_controller.dart';
import '../../domain/result.dart';
import '../../l10n/generated/app_localizations.dart';
import '../../models/team.dart';

/// Confirms and removes the link of [team] (S98, owner and admin). The entry stays in the league.
///
/// The shared confirm dialog (S07) with the unlink title and note. Completes with true when the link
/// was removed: the success snackbar is shown here on a messenger captured before the dialog, and
/// [teams] has refreshed. A failure stays inline in the dialog.
Future<bool> showUnlinkTeamDialog(
  BuildContext context, {
  required TeamsController teams,
  required Team team,
}) async {
  final l10n = AppLocalizations.of(context);
  // Captured before the dialog opens: the success message is shown after it closes.
  final messenger = ScaffoldMessenger.of(context);
  final unlinked = await showConfirmDialog(
    context,
    title: l10n.teamUnlink,
    message: l10n.teamUnlinkNote,
    confirmLabel: l10n.teamUnlink,
    destructive: true,
    onConfirm: () => teams.unlink(team),
  );
  if (!unlinked) return false;
  const SnackbarService().showSuccessOn(messenger, l10n.teamUnlinked);
  return true;
}

/// Cancels the pending link request of [team] (S98, owner and admin) and shows the result: the success
/// text, or the error text of the failure. The list refreshes in [teams].
///
/// An entry added for the invitation (S140) is removed with its request, so it asks first and says so;
/// its confirm dialog keeps a failure inline. Other entries are cancelled at once, as before.
Future<void> revokeTeamLink(
  BuildContext context, {
  required TeamsController teams,
  required Team team,
}) async {
  // Captured before the await: the page may be gone when the answer comes back.
  final messenger = ScaffoldMessenger.of(context);
  final l10n = AppLocalizations.of(context);
  if (team.addedForLink) {
    final cancelled = await showConfirmDialog(
      context,
      title: l10n.teamLinkRevoke,
      message: l10n.teamLinkRevokeRemoveConfirm(team.name),
      confirmLabel: l10n.teamLinkRevoke,
      destructive: true,
      onConfirm: () => teams.revokeRequest(team),
    );
    if (cancelled) {
      const SnackbarService().showSuccessOn(
        messenger,
        l10n.teamLinkRevokedRemoved,
      );
    }
    return;
  }
  final result = await teams.revokeRequest(team);
  switch (result) {
    case Ok<void>():
      const SnackbarService().showSuccessOn(messenger, l10n.teamLinkRevoked);
    case Err<void>(:final error):
      // The error text needs the context; without a mounted page only the success path shows.
      if (!context.mounted) return;
      const SnackbarService().showErrorOn(
        messenger,
        appErrorMessage(context, error),
      );
  }
}

/// Renews the declined invitation of [team] (S140, owner and admin) and shows the success text or the
/// error text. The list and the badges refresh in [teams].
Future<void> renewTeamInvitation(
  BuildContext context, {
  required TeamsController teams,
  required Team team,
}) async {
  final messenger = ScaffoldMessenger.of(context);
  final l10n = AppLocalizations.of(context);
  final result = await teams.renewInvitation(team);
  switch (result) {
    case Ok<void>():
      const SnackbarService().showSuccessOn(messenger, l10n.teamLinkRenewed);
    case Err<void>(:final error):
      if (!context.mounted) return;
      const SnackbarService().showErrorOn(
        messenger,
        appErrorMessage(context, error),
      );
  }
}
