import 'dart:async';

import 'package:flutter/material.dart';

import '../../controllers/locale_controller.dart';
import '../../design/tokens.dart';
import '../../l10n/generated/app_localizations.dart';

enum _LocaleChoice { system, english, polish }

/// Language choice (system, English, Polski) on [LocaleController] (S16). The override is persisted
/// by the controller; the app re-renders in the new language at once.
class LanguageSection extends StatelessWidget {
  const LanguageSection({super.key, required this.controller});

  final LocaleController controller;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    return ListenableBuilder(
      listenable: controller,
      builder: (context, _) {
        final selected = switch (controller.locale?.languageCode) {
          null => _LocaleChoice.system,
          'pl' => _LocaleChoice.polish,
          _ => _LocaleChoice.english,
        };
        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              l10n.commonLanguage,
              style: Theme.of(context).textTheme.titleMedium,
            ),
            const SizedBox(height: AppSpacing.md),
            SegmentedButton<_LocaleChoice>(
              segments: [
                ButtonSegment(
                  value: _LocaleChoice.system,
                  label: Text(l10n.languageSystem),
                ),
                ButtonSegment(
                  value: _LocaleChoice.english,
                  label: Text(l10n.languageEnglish),
                ),
                ButtonSegment(
                  value: _LocaleChoice.polish,
                  label: Text(l10n.languagePolish),
                ),
              ],
              selected: {selected},
              onSelectionChanged: (choice) => unawaited(
                controller.setLocale(switch (choice.first) {
                  _LocaleChoice.system => null,
                  _LocaleChoice.english => const Locale('en'),
                  _LocaleChoice.polish => const Locale('pl'),
                }),
              ),
            ),
          ],
        );
      },
    );
  }
}
