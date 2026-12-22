import 'package:flutter/material.dart';

import '../design/component_tokens.dart';
import '../design/tokens.dart';
import '../l10n/generated/app_localizations.dart';
import '../models/match_referee.dart';

/// The referee of a match, as the schedule and the match page show it (S64).
///
/// Pending: the avatar greyed out, labelled `refereePending`. Confirmed: the normal avatar, labelled
/// `refereeConfirmed`. Declined and expired: a chip with the state text instead of the picture. Revoked:
/// nothing (the owner removed the referee, so the slot shows no sign of them). The label is the only
/// semantics node in every state.
class RefereeAvatar extends StatelessWidget {
  const RefereeAvatar({
    super.key,
    required this.referee,
    this.size = AppLayout.logoSize,
  });

  final MatchReferee referee;

  /// Edge length of the circle in logical pixels.
  final double size;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    return switch (referee.status) {
      RefereeStatus.revoked => const SizedBox.shrink(),
      RefereeStatus.declined => _Chip(label: l10n.refereeDeclined),
      RefereeStatus.expired => _Chip(label: l10n.refereeExpired),
      RefereeStatus.pending => Semantics(
        label: l10n.refereePending,
        image: true,
        child: ColorFiltered(
          colorFilter: const ColorFilter.matrix(_greyscale),
          child: Opacity(
            opacity: AppComponentTokens.pendingOpacity,
            child: _Picture(url: referee.avatarUrl, size: size),
          ),
        ),
      ),
      RefereeStatus.confirmed => Semantics(
        label: l10n.refereeConfirmed,
        image: true,
        child: _Picture(url: referee.avatarUrl, size: size),
      ),
    };
  }
}

/// Luminance matrix that turns the picture grey (pending assignments).
const List<double> _greyscale = <double>[
  0.2126, 0.7152, 0.0722, 0, 0, //
  0.2126, 0.7152, 0.0722, 0, 0, //
  0.2126, 0.7152, 0.0722, 0, 0, //
  0, 0, 0, 1, 0, //
];

class _Picture extends StatelessWidget {
  const _Picture({required this.url, required this.size});

  final String? url;
  final double size;

  @override
  Widget build(BuildContext context) {
    final trimmed = url?.trim();
    final fallback = Container(
      width: size,
      height: size,
      color: AppColors.surfaceVariant(context),
      alignment: Alignment.center,
      child: ExcludeSemantics(
        child: Icon(
          Icons.person_outline,
          size: size * 0.6,
          color: AppColors.textSecondary(context),
        ),
      ),
    );
    final Widget image = (trimmed == null || trimmed.isEmpty)
        ? fallback
        : Image.network(
            trimmed,
            width: size,
            height: size,
            fit: BoxFit.cover,
            excludeFromSemantics: true,
            errorBuilder: (context, error, stackTrace) => fallback,
          );
    return ClipOval(
      child: SizedBox(width: size, height: size, child: image),
    );
  }
}

/// The declined or expired state as text, in the look of the match status pill.
class _Chip extends StatelessWidget {
  const _Chip({required this.label});

  final String label;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Semantics(
      label: label,
      excludeSemantics: true,
      child: DecoratedBox(
        decoration: BoxDecoration(
          color: AppColors.surfaceVariant(context),
          border: Border.all(color: AppColors.border(context)),
          borderRadius: BorderRadius.circular(AppComponentTokens.chipRadius),
        ),
        child: Padding(
          padding: const EdgeInsets.symmetric(
            horizontal: AppSpacing.sm,
            vertical: AppSpacing.xs,
          ),
          child: Text(
            label,
            style: theme.textTheme.labelSmall?.copyWith(
              color: AppColors.textPrimary(context),
              fontWeight: FontWeight.w600,
            ),
          ),
        ),
      ),
    );
  }
}
