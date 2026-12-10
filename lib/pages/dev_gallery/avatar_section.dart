// DEV ONLY (S79): part of the dev component gallery. English strings here are exempt from l10n.
import 'package:flutter/material.dart';

import '../../components/app_logo.dart';
import '../../components/team_avatar.dart';
import '../../design/tokens.dart';
import 'gallery_section.dart';

/// Team avatars (no URL, valid URL, broken URL) and the brand logo.
/// The valid URL needs network access; the broken one falls back to the default image.
class AvatarSection extends StatelessWidget {
  const AvatarSection({super.key});

  static const _validUrl =
      'https://flutter.dev/images/flutter-logo-sharing.png';
  static const _brokenUrl = 'https://example.invalid/missing-logo.png';

  @override
  Widget build(BuildContext context) {
    return const GallerySection(
      title: 'Team avatars and logo',
      children: [
        Wrap(
          spacing: AppSpacing.lg,
          runSpacing: AppSpacing.md,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            _Labelled(label: 'no URL', child: TeamAvatar(size: 64)),
            _Labelled(
              label: 'valid URL',
              child: TeamAvatar(logoUrl: _validUrl, size: 64),
            ),
            _Labelled(
              label: 'broken URL',
              child: TeamAvatar(logoUrl: _brokenUrl, size: 64),
            ),
            _Labelled(label: 'AppLogo default', child: AppLogo()),
            _Labelled(label: 'AppLogo 96', child: AppLogo(size: 96)),
          ],
        ),
      ],
    );
  }
}

class _Labelled extends StatelessWidget {
  const _Labelled({required this.label, required this.child});

  final String label;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        child,
        const SizedBox(height: AppSpacing.xs),
        Text(label, style: Theme.of(context).textTheme.labelSmall),
      ],
    );
  }
}
