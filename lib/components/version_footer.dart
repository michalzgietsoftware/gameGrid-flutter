import 'package:flutter/material.dart';

import '../app_dependencies.dart';
import '../design/tokens.dart';
import '../l10n/generated/app_localizations.dart';
import 'policy_link.dart';

/// One selectable line under every `AppScaffold` page: `<version> · <env>` (S81), followed by the
/// privacy policy link (S101).
///
/// The version comes from the `APP_VERSION` define (`scripts/version.sh`, git describe) through
/// `Dependencies.of(context).buildInfo`. The screen reader gets one localised label instead.
class VersionFooter extends StatelessWidget {
  const VersionFooter({super.key});

  @override
  Widget build(BuildContext context) {
    final info = Dependencies.of(context).buildInfo;
    final l10n = AppLocalizations.of(context);
    // textPrimary, not textSecondary: the line sits at the bottom centre, where the backdrop swoosh
    // lowers the contrast of textSecondary below 4.5:1 (S168, see the footer test).
    final style = Theme.of(context).textTheme.bodySmall
        ?.copyWith(color: AppColors.textPrimary(context));
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: AppSpacing.xs),
      child: Wrap(
        alignment: WrapAlignment.center,
        crossAxisAlignment: WrapCrossAlignment.center,
        children: [
          Semantics(
            label: l10n.versionFooterSemantics(
              info.displayVersion,
              info.displayEnv,
            ),
            child: ExcludeSemantics(
              child: SelectableText(
                info.label,
                style: style,
                textAlign: TextAlign.center,
              ),
            ),
          ),
          const PolicyLink(),
        ],
      ),
    );
  }
}
