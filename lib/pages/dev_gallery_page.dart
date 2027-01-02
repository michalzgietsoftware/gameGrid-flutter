// DEV ONLY (S79): the component gallery at /dev/gallery, registered only when ENV_NAME=local
// (see lib/router/app_router.dart). English strings in lib/pages/dev_gallery* are exempt from l10n.
// Every section lives in lib/pages/dev_gallery/. Nothing here calls Supabase.
import 'package:flutter/material.dart';

import '../components/app_scaffold.dart';
import '../components/page_heading.dart';
import '../controllers/locale_controller.dart';
import '../design/tokens.dart';
import 'dev_gallery/avatar_section.dart';
import 'dev_gallery/bracket_section.dart';
import 'dev_gallery/feedback_section.dart';
import 'dev_gallery/locale_section.dart';
import 'dev_gallery/theme_section.dart';

/// Shows every shared component, the theme and the language toggle for manual checks.
/// The Flat/Painted backdrop toggle is a gallery-local [ValueNotifier] (no global state).
class DevGalleryPage extends StatefulWidget {
  const DevGalleryPage({super.key, required this.localeController});

  final LocaleController localeController;

  @override
  State<DevGalleryPage> createState() => _DevGalleryPageState();
}

class _DevGalleryPageState extends State<DevGalleryPage> {
  final ValueNotifier<bool> _backdropFlat = ValueNotifier<bool>(false);

  @override
  void dispose() {
    _backdropFlat.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder<bool>(
      valueListenable: _backdropFlat,
      builder: (context, flat, _) => AppScaffold(
        title: 'Dev gallery',
        showTopBar: false,
        flat: flat,
        body: SingleChildScrollView(
          padding: const EdgeInsets.only(top: AppSpacing.md),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const PageHeading('Dev gallery'),
              const SizedBox(height: AppSpacing.sm),
              Text(
                'Local environment only. Strings on this page are English dev text, not localised.',
                style: Theme.of(context).textTheme.bodySmall,
              ),
              const SizedBox(height: AppSpacing.lg),
              LocaleSection(controller: widget.localeController),
              ThemeSection(backdropFlat: _backdropFlat),
              const FeedbackSection(),
              const AvatarSection(),
              const BracketSection(),
            ],
          ),
        ),
      ),
    );
  }
}
