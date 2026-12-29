import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../../components/app_error_message.dart';
import '../../components/confirm_dialog.dart';
import '../../components/snackbar_service.dart';
import '../../controllers/admin_users_controller.dart';
import '../../design/tokens.dart';
import '../../domain/result.dart';
import '../../l10n/generated/app_localizations.dart';
import '../../models/account_role.dart';
import '../../models/admin_user.dart';
import 'admin_account_dialogs.dart';
import 'admin_users_tab.dart' show roleLabel;

/// The roles the panel switches (S143). `platform_admin` is shown when held, never switched.
const List<AccountRole> _assignable = [
  AccountRole.organizer,
  AccountRole.teamOwner,
  AccountRole.referee,
];

/// The details of the account picked in the Users tab: e-mail, name, confirmed flag, dates and one switch
/// per assignable role. A switch asks first when it revokes the referee role (the open assignments are
/// declined). A refusal leaves the switch as it was and shows the message.
///
/// S144: the Account block has the name and e-mail with their change actions and "Send password reset link".
/// Each action opens its own dialog first, shows its busy state, and on success shows a snackbar; the row
/// refreshes through the controller.
class AdminUserDetails extends StatelessWidget {
  const AdminUserDetails({
    super.key,
    required this.controller,
    required this.onClose,
  });

  final AdminUsersController controller;

  /// Closes the panel or the sheet.
  final VoidCallback onClose;

  Future<void> _change(BuildContext context, AccountRole role, bool on) async {
    final l10n = AppLocalizations.of(context);
    if (!on && role == AccountRole.referee) {
      final done = await showConfirmDialog(
        context,
        title: l10n.adminRoleReferee,
        message: l10n.adminRevokeRefereeConfirm,
        confirmLabel: l10n.commonConfirm,
        onConfirm: () async {
          final result = await controller.setRole(role, on: false);
          return result.map((_) {});
        },
      );
      if (done && context.mounted) {
        const SnackbarService().showSuccess(context, l10n.adminRoleRevoked);
      }
      return;
    }
    final result = await controller.setRole(role, on: on);
    if (!context.mounted) return;
    switch (result) {
      case Ok():
        const SnackbarService().showSuccess(
          context,
          on ? l10n.adminRoleGranted : l10n.adminRoleRevoked,
        );
      case Err(:final error):
        const SnackbarService().showError(
          context,
          appErrorMessage(context, error),
        );
    }
  }

  Future<void> _sendReset(BuildContext context, AdminUser user) async {
    final l10n = AppLocalizations.of(context);
    final done = await showSendResetDialog(context, controller, user);
    if (done && context.mounted) {
      const SnackbarService().showSuccess(context, l10n.adminResetSent);
    }
  }

  Future<void> _changeName(BuildContext context, AdminUser user) async {
    final l10n = AppLocalizations.of(context);
    final done = await showChangeNameDialog(context, controller, user);
    if (done && context.mounted) {
      const SnackbarService().showSuccess(context, l10n.adminFullNameChanged);
    }
  }

  Future<void> _changeEmail(BuildContext context, AdminUser user) async {
    final l10n = AppLocalizations.of(context);
    final done = await showChangeEmailDialog(context, controller, user);
    if (done && context.mounted) {
      const SnackbarService().showSuccess(context, l10n.adminEmailChanged);
    }
  }

  /// The Account block (S144): name and e-mail with their change actions, and the reset link.
  Widget _account(BuildContext context, AdminUser user) {
    final l10n = AppLocalizations.of(context);
    final theme = Theme.of(context);
    final name = user.fullName;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(l10n.adminAccount, style: theme.textTheme.titleSmall),
        ListTile(
          contentPadding: EdgeInsets.zero,
          title: Text(l10n.adminFullName),
          subtitle: Text(name == null || name.isEmpty ? '-' : name),
          trailing: TextButton(
            onPressed: controller.isActionBusy(AdminAction.updateName)
                ? null
                : () => _changeName(context, user),
            child: Text(l10n.adminEditFullName),
          ),
        ),
        ListTile(
          contentPadding: EdgeInsets.zero,
          title: Text(user.email),
          trailing: TextButton(
            onPressed: controller.isActionBusy(AdminAction.changeEmail)
                ? null
                : () => _changeEmail(context, user),
            child: Text(l10n.adminChangeEmail),
          ),
        ),
        Align(
          alignment: AlignmentDirectional.centerStart,
          child: OutlinedButton.icon(
            onPressed: controller.isActionBusy(AdminAction.sendReset)
                ? null
                : () => _sendReset(context, user),
            icon: controller.isActionBusy(AdminAction.sendReset)
                ? const SizedBox(
                    width: AppSpacing.md,
                    height: AppSpacing.md,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  )
                : const Icon(Icons.lock_reset),
            label: Text(l10n.adminSendReset),
          ),
        ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: controller,
      builder: (context, _) {
        final user = controller.selected;
        if (user == null) return const SizedBox.shrink();
        return _content(context, user);
      },
    );
  }

  Widget _content(BuildContext context, AdminUser user) {
    final l10n = AppLocalizations.of(context);
    final theme = Theme.of(context);
    final date = DateFormat.yMMMd(l10n.localeName);
    final dateTime = DateFormat.yMMMd(l10n.localeName).add_Hm();
    final name = user.fullName;
    final lastSignIn = user.lastSignInAt;
    return SingleChildScrollView(
      padding: const EdgeInsets.all(AppSpacing.md),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  user.email,
                  style: theme.textTheme.titleMedium,
                  overflow: TextOverflow.ellipsis,
                ),
              ),
              IconButton(
                onPressed: onClose,
                icon: const Icon(Icons.close),
                tooltip: MaterialLocalizations.of(context).closeButtonTooltip,
              ),
            ],
          ),
          if (name != null && name.isNotEmpty) Text(name),
          const SizedBox(height: AppSpacing.sm),
          Text(
            user.emailConfirmed
                ? l10n.adminEmailConfirmed
                : l10n.adminEmailNotConfirmed,
          ),
          Text(l10n.adminCreatedAt(date.format(user.createdAt.toLocal()))),
          Text(
            lastSignIn == null
                ? l10n.adminLastSignInNever
                : l10n.adminLastSignIn(dateTime.format(lastSignIn.toLocal())),
          ),
          const SizedBox(height: AppSpacing.md),
          _account(context, user),
          const SizedBox(height: AppSpacing.md),
          Text(l10n.adminRoles, style: theme.textTheme.titleSmall),
          for (final role in _assignable)
            SwitchListTile(
              contentPadding: EdgeInsets.zero,
              title: Text(roleLabel(l10n, role)),
              value: user.roles.contains(role),
              onChanged: controller.isBusy(role)
                  ? null
                  : (on) => _change(context, role, on),
            ),
          if (user.roles.contains(AccountRole.platformAdmin))
            ListTile(
              contentPadding: EdgeInsets.zero,
              leading: const Icon(Icons.verified_user_outlined),
              title: Text(l10n.adminRoleAdmin),
            ),
        ],
      ),
    );
  }
}
