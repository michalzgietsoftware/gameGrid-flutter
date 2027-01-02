import 'package:flutter/material.dart';

import '../../components/app_error_message.dart';
import '../../components/loading_view.dart';
import '../../controllers/base_controller.dart';
import '../../design/tokens.dart';
import '../../domain/app_error.dart';
import '../../l10n/generated/app_localizations.dart';

/// Frame of one dashboard section (S139): a heading with an optional action, then the body of a
/// loaded section, a short loading row while the first read runs, or the error with Retry. The
/// section keeps its own state, so one failing section does not hide the others.
class DashboardSectionFrame extends StatelessWidget {
  const DashboardSectionFrame({
    super.key,
    required this.title,
    required this.state,
    required this.error,
    required this.onRetry,
    required this.child,
    this.action,
    this.showChildOnError = false,
  });

  final String title;
  final ViewState state;
  final AppError? error;
  final VoidCallback onRetry;
  final Widget child;

  /// Shown at the end of the heading (for example Create team), or null.
  final Widget? action;

  /// With true, [child] stays in place above the error row when [state] is [ViewState.error]: the section
  /// has loaded items and one of its sources failed (S171). With false the error replaces [child].
  final bool showChildOnError;

  @override
  Widget build(BuildContext context) {
    final body = switch (state) {
      ViewState.idle ||
      ViewState.loading => const LoadingView(skeleton: true, rowCount: 2),
      ViewState.error when showChildOnError => Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          child,
          _ErrorRow(error: error!, onRetry: onRetry),
        ],
      ),
      ViewState.error => _ErrorRow(error: error!, onRetry: onRetry),
      ViewState.ready => child,
    };
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          // The page gutter is the only side padding: section content lines up with the league cards.
          padding: const EdgeInsets.only(bottom: AppSpacing.sm),
          child: LayoutBuilder(
            builder: (context, constraints) => Row(
              crossAxisAlignment: CrossAxisAlignment.center,
              children: [
                // The title takes the free width and ellipsises first; the action keeps its own width
                // (capped, so a long label ellipsises) and sits at the row's end (S162).
                Expanded(
                  child: Semantics(
                    header: true,
                    child: Text(
                      title,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: Theme.of(context).textTheme.titleMedium,
                    ),
                  ),
                ),
                if (action != null) ...[
                  const SizedBox(width: AppSpacing.sm),
                  ConstrainedBox(
                    constraints: BoxConstraints(
                      maxWidth: constraints.maxWidth * 0.6,
                    ),
                    child: action!,
                  ),
                ],
              ],
            ),
          ),
        ),
        body,
      ],
    );
  }
}

class _ErrorRow extends StatelessWidget {
  const _ErrorRow({required this.error, required this.onRetry});

  final AppError error;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    return Row(
      children: [
        Expanded(child: Text(appErrorMessage(context, error))),
        TextButton(onPressed: onRetry, child: Text(l10n.commonRetry)),
      ],
    );
  }
}
