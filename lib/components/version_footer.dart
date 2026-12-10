import 'package:flutter/material.dart';

import '../app_dependencies.dart';
import '../design/tokens.dart';
import '../l10n/generated/app_localizations.dart';

/// One selectable line under every `AppScaffold` page: `<version> · <env>` (S81).
///
/// The version comes from the `APP_VERSION` define (`scripts/version.sh`, git describe) through
/// `Dependencies.of(context).buildInfo`. The screen reader gets one localised label instead.
class VersionFooter extends StatelessWidget {
  const VersionFooter({super.key});

  @override
  Widget build(BuildContext context) {
    final info = Dependencies.of(context).buildInfo;
    final l10n = AppLocalizations.of(context);
    final style = Theme.of(context).textTheme.bodySmall
        ?.copyWith(color: AppColors.textSecondary(context));
    return Semantics(
      label: l10n.versionFooterSemantics(info.displayVersion, info.displayEnv),
      child: ExcludeSemantics(
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: AppSpacing.xs),
          child: SelectableText(
            info.label,
            style: style,
            textAlign: TextAlign.center,
          ),
        ),
      ),
    );
  }
}
