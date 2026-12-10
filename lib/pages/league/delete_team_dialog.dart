import 'package:flutter/material.dart';

import '../../components/confirm_dialog.dart';
import '../../components/snackbar_service.dart';
import '../../controllers/teams_controller.dart';
import '../../l10n/generated/app_localizations.dart';
import '../../models/team.dart';

/// Confirms and hard-deletes [team] (S28; owner decision 2026-12-08, replaces the anonymising delete).
///
/// The dialog is the shared confirm dialog (S07): it shows the question with the team name, the
/// note that the team is permanently deleted, and Cancel / Delete. Teams are only deletable while
/// the league can change teams (the page offers Delete only when `LeagueRules.canModifyTeams`).
/// While the request is in flight both buttons are disabled and the dialog cannot be dismissed. A failure
/// (for example a frozen league, `Conflict(leagueStateForbidsTeamChange)`) keeps the dialog open
/// with the friendly message inline.
///
/// Completes with true when the team was deleted: the success snackbar is shown on a messenger
/// captured before the dialog opens, and [teams] has already refreshed. False on cancel or failure.
Future<bool> showDeleteTeamDialog(
  BuildContext context, {
  required TeamsController teams,
  required Team team,
}) async {
  final l10n = AppLocalizations.of(context);
  // Captured before the dialog opens: the success message is shown after it closes.
  final messenger = ScaffoldMessenger.of(context);
  final deleted = await showConfirmDialog(
    context,
    title: l10n.teamDeleteTitle,
    message: '${l10n.teamDeleteQuestion(team.name)}\n\n${l10n.teamDeleteNote}',
    confirmLabel: l10n.commonDelete,
    destructive: true,
    onConfirm: () => teams.remove(team),
  );
  if (!deleted) return false;
  const SnackbarService().showSuccessOn(messenger, l10n.teamDeleted);
  return true;
}
