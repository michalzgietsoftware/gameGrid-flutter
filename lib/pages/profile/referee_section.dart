import 'package:flutter/material.dart';

import '../../components/app_error_message.dart';
import '../../components/test_id.dart';
import '../../controllers/base_controller.dart';
import '../../controllers/referee_capability_controller.dart';
import '../../design/tokens.dart';
import '../../l10n/generated/app_localizations.dart';

/// The "I am a referee" switch of the profile (S64). It shows the server state: the switch is off until
/// the read succeeds, busy while a change is in flight, and a failed change keeps the switch where the
/// server has it and shows the error under it.
class RefereeSection extends StatelessWidget {
  const RefereeSection({super.key, required this.controller});

  final RefereeCapabilityController controller;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    return ListenableBuilder(
      listenable: controller,
      builder: (context, _) {
        final error = controller.saveError ?? controller.error;
        final busy = controller.saving || controller.state == ViewState.loading;
        return TestId(
          'profile-referee-switch',
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                title: Text(l10n.profileIAmReferee),
                value: controller.enabled,
                onChanged: busy ? null : (on) => controller.setEnabled(on),
              ),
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
