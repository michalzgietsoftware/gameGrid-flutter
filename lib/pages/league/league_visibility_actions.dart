import 'package:flutter/material.dart';

import '../../components/app_error_message.dart';
import '../../components/confirm_dialog.dart';
import '../../components/snackbar_service.dart';
import '../../controllers/league_detail_controller.dart';
import '../../controllers/league_visibility_controller.dart';
import '../../domain/result.dart';
import '../../l10n/generated/app_localizations.dart';
import '../../models/league.dart';

/// Switches a league public or private (S87, owner page). Going public asks first. On success the
/// loaded league in [detail] is replaced in place (no loading state); on failure the mapped error is
/// shown and the switch keeps its value.
Future<void> setLeagueVisibility(
  BuildContext context, {
  required LeagueVisibilityController visibility,
  required LeagueDetailController detail,
  required League league,
  required bool value,
}) async {
  if (!value) {
    await _runVisibility(context, visibility, detail, league, value);
    return;
  }
  final l10n = AppLocalizations.of(context);
  await showConfirmDialog(
    context,
    title: l10n.leagueVisibilityConfirmTitle,
    message: l10n.leagueVisibilityConfirmBody,
    confirmLabel: l10n.commonConfirm,
    onConfirm: () => _runVisibility(context, visibility, detail, league, value),
  );
}

Future<Result<void>> _runVisibility(
  BuildContext context,
  LeagueVisibilityController visibility,
  LeagueDetailController detail,
  League league,
  bool value,
) async {
  final l10n = AppLocalizations.of(context);
  final result = await visibility.setPublic(league.id, value);
  if (context.mounted) {
    switch (result) {
      case Ok(value: final updated):
        const SnackbarService().showSuccess(
          context,
          updated.isPublic
              ? l10n.leagueVisibilityMadePublic
              : l10n.leagueVisibilityMadePrivate,
        );
        detail.replaceLeague(updated);
      case Err(:final error):
        const SnackbarService().showError(
          context,
          appErrorMessage(context, error),
        );
    }
  }
  return result.map((_) {});
}
