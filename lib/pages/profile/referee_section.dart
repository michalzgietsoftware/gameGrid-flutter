import 'package:flutter/material.dart';

import '../../components/app_error_message.dart';
import '../../components/confirm_dialog.dart';
import '../../components/test_id.dart';
import '../../controllers/referee_capability_controller.dart';
import '../../design/tokens.dart';
import '../../l10n/generated/app_localizations.dart';

/// The referee status of the profile (S64, S138). Read-only: the platform owner grants the role, so the
/// section says so when it is not held. When it is held, "Withdraw" asks first and then declines the open
/// assignments. Nothing shows before the account roles are read.
class RefereeSection extends StatelessWidget {
  const RefereeSection({super.key, required this.controller});

  final RefereeCapabilityController controller;

  Future<void> _withdraw(BuildContext context) async {
    final l10n = AppLocalizations.of(context);
    await showConfirmDialog(
      context,
      title: l10n.profileRefereeWithdraw,
      message: l10n.profileRefereeWithdrawConfirm,
      confirmLabel: l10n.profileRefereeWithdraw,
      destructive: true,
      onConfirm: () => controller.withdraw(),
    );
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    return ListenableBuilder(
      listenable: controller,
      builder: (context, _) {
        if (!controller.loaded) return const SizedBox.shrink();
        final error = controller.error;
        return TestId(
          'profile-referee-status',
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                controller.held
                    ? l10n.profileRefereeHeld
                    : l10n.profileRefereeNotHeld,
              ),
              if (controller.held) ...[
                const SizedBox(height: AppSpacing.sm),
                TestId(
                  'profile-referee-withdraw',
                  child: OutlinedButton(
                    onPressed: controller.saving
                        ? null
                        : () => _withdraw(context),
                    child: Text(l10n.profileRefereeWithdraw),
                  ),
                ),
              ],
              if (error != null)
                Text(
                  appErrorMessage(context, error),
                  style: TextStyle(color: AppColors.stateWarning(context)),
                ),
            ],
          ),
        );
      },
    );
  }
}
