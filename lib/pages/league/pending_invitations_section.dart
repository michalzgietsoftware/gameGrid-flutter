import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../../components/app_error_message.dart';
import '../../components/confirm_dialog.dart';
import '../../components/error_view.dart';
import '../../components/loading_view.dart';
import '../../components/snackbar_service.dart';
import '../../controllers/base_controller.dart';
import '../../controllers/invitations_controller.dart';
import '../../design/component_tokens.dart';
import '../../design/tokens.dart';
import '../../l10n/generated/app_localizations.dart';
import '../../models/league_invitation.dart';
import '../../models/league_member.dart';

/// Touch target of the revoke button and its busy spinner (48 dp, the app's minimum).
const double _rowTapTarget = 48;

/// The pending invitations of the league, on the Members tab (S61, owner only). Each row shows the
/// address, the role, and the expiry (or Expired); the revoke button asks first and then revokes.
///
/// Loading and error states come from the controller (Retry reloads). A failed reload after a revoke keeps
/// the list and shows its message under the heading. Rows are built from the controller, which decides
/// nothing about who may revoke: the page only builds this section for a caller who may manage members.
class PendingInvitationsSection extends StatelessWidget {
  const PendingInvitationsSection({super.key, required this.controller});

  final InvitationsController controller;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final theme = Theme.of(context);
    return ListenableBuilder(
      listenable: controller,
      builder: (context, _) {
        final refreshError = controller.refreshError;
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Semantics(
              header: true,
              child: Text(
                l10n.invitePendingTitle,
                style: theme.textTheme.titleMedium,
              ),
            ),
            const SizedBox(height: AppSpacing.sm),
            if (refreshError != null) ...[
              Text(
                appErrorMessage(context, refreshError),
                style: theme.textTheme.bodySmall?.copyWith(
                  color: theme.colorScheme.error,
                ),
              ),
              const SizedBox(height: AppSpacing.sm),
            ],
            _body(context),
          ],
        );
      },
    );
  }

  Widget _body(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final error = controller.error;
    if (controller.state == ViewState.error && error != null) {
      return ErrorView(error: error, onRetry: controller.load);
    }
    if (controller.state == ViewState.idle || controller.loading) {
      return const SizedBox(height: 96, child: LoadingView());
    }
    final invitations = controller.invitations;
    if (invitations.isEmpty) {
      return Text(
        l10n.invitePendingEmpty,
        style: Theme.of(context).textTheme.bodyMedium,
      );
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (final invitation in invitations)
          Padding(
            padding: const EdgeInsets.only(bottom: AppSpacing.sm),
            child: _InvitationRow(
              invitation: invitation,
              controller: controller,
            ),
          ),
      ],
    );
  }
}

class _InvitationRow extends StatelessWidget {
  const _InvitationRow({required this.invitation, required this.controller});

  final LeagueInvitation invitation;
  final InvitationsController controller;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final theme = Theme.of(context);
    final now = DateTime.now();
    final expired = invitation.isExpired(now);
    final busy = controller.isBusy(invitation.id);
    final role = _roleLabel(l10n, invitation.role);
    final validity = expired
        ? l10n.inviteExpired
        : l10n.inviteValidUntil(
            DateFormat.yMMMd(Localizations.localeOf(context).toLanguageTag())
                .format(invitation.expiresAt.toLocal()),
          );
    return Semantics(
      container: true,
      explicitChildNodes: true,
      label: '${invitation.email}, $role, $validity',
      child: Container(
        padding: const EdgeInsets.symmetric(
          horizontal: AppSpacing.md,
          vertical: AppSpacing.sm,
        ),
        decoration: BoxDecoration(
          border: Border.all(color: theme.dividerColor),
          borderRadius: BorderRadius.circular(AppComponentTokens.surfaceRadius),
        ),
        child: Row(
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    invitation.email,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: theme.textTheme.titleSmall,
                  ),
                  Text(
                    '$role · $validity',
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: expired ? theme.colorScheme.error : null,
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(width: AppSpacing.sm),
            if (busy)
              const SizedBox(
                width: _rowTapTarget,
                height: _rowTapTarget,
                child: Center(
                  child: SizedBox(
                    width: AppSpacing.md,
                    height: AppSpacing.md,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  ),
                ),
              )
            else
              IconButton(
                tooltip: l10n.inviteRevoke,
                constraints: const BoxConstraints.tightFor(
                  width: _rowTapTarget,
                  height: _rowTapTarget,
                ),
                icon: const Icon(Icons.block),
                onPressed: () => _revoke(context, l10n),
              ),
          ],
        ),
      ),
    );
  }

  Future<void> _revoke(BuildContext context, AppLocalizations l10n) async {
    final id = invitation.id;
    // A failed revoke keeps the dialog open with the mapped message (showConfirmDialog); a success closes it
    // and the list has reloaded, so the snackbar confirms it.
    final revoked = await showConfirmDialog(
      context,
      title: l10n.inviteRevoke,
      message: l10n.inviteRevokeConfirm,
      confirmLabel: l10n.inviteRevoke,
      destructive: true,
      onConfirm: () => controller.revoke(id),
    );
    if (revoked && context.mounted) {
      const SnackbarService().showSuccess(context, l10n.inviteRevoked);
    }
  }
}

String _roleLabel(AppLocalizations l10n, LeagueRole role) => switch (role) {
  LeagueRole.owner => l10n.roleOwner,
  LeagueRole.admin => l10n.roleAdmin,
  LeagueRole.viewer => l10n.roleViewer,
};
