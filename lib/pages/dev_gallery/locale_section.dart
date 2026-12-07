// DEV ONLY (S79): part of the dev component gallery. English strings here are exempt from l10n.
import 'package:flutter/material.dart';

import '../../controllers/locale_controller.dart';
import '../../design/tokens.dart';
import '../../l10n/generated/app_localizations.dart';
import 'gallery_section.dart';

enum _LocaleChoice { system, english, polish }

/// Language toggle (system, EN, PL) on [LocaleController]. The sample line is an
/// l10n string, so it switches language with the toggle.
class LocaleSection extends StatelessWidget {
  const LocaleSection({super.key, required this.controller});

  final LocaleController controller;

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: controller,
      builder: (context, _) {
        final selected = switch (controller.locale?.languageCode) {
          null => _LocaleChoice.system,
          'pl' => _LocaleChoice.polish,
          _ => _LocaleChoice.english,
        };
        return GallerySection(
          title: 'Locale',
          children: [
            SegmentedButton<_LocaleChoice>(
              segments: const [
                ButtonSegment(
                  value: _LocaleChoice.system,
                  label: Text('System'),
                ),
                ButtonSegment(
                  value: _LocaleChoice.english,
                  label: Text('English'),
                ),
                ButtonSegment(
                  value: _LocaleChoice.polish,
                  label: Text('Polish'),
                ),
              ],
              selected: {selected},
              onSelectionChanged: (choice) {
                final next = choice.first;
                controller.setLocale(switch (next) {
                  _LocaleChoice.system => null,
                  _LocaleChoice.english => const Locale('en'),
                  _LocaleChoice.polish => const Locale('pl'),
                });
              },
            ),
            const SizedBox(height: AppSpacing.sm),
            Text(
              'Localised sample: ${AppLocalizations.of(context).placeholderWelcome}',
            ),
          ],
        );
      },
    );
  }
}
