import 'package:flutter/material.dart';

import 'tokens.dart';

/// Style of `FilledButton.tonal` / `tonalIcon` (S162). The global FilledButton theme is gold and
/// tonal buttons read the same theme, so they set this style to stay blue (accentFill, white text).
ButtonStyle tonalButtonStyle(BuildContext context, {Size? minimumSize}) =>
    FilledButton.styleFrom(
      backgroundColor: AppColors.accentFill(context),
      foregroundColor: AppColors.textOnFill,
      disabledBackgroundColor: AppColors.border(context),
      disabledForegroundColor: AppColors.textTertiary(context),
      minimumSize: minimumSize,
    );
