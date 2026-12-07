import 'package:flutter/widgets.dart';

import '../domain/app_error.dart';
import '../l10n/generated/app_localizations.dart';

/// Localised, user-facing text for [error].
///
/// Never returns server text: `Validation.message` and `Unknown.cause` are for logging only.
/// The switch is exhaustive over the sealed hierarchy, so a new subtype fails to compile here.
String appErrorMessage(BuildContext context, AppError error) {
  final l10n = AppLocalizations.of(context);
  return switch (error) {
    Unauthenticated() => l10n.errorUnauthenticated,
    Forbidden() => l10n.errorForbidden,
    NotFound() => l10n.errorNotFound,
    Network() => l10n.errorNetwork,
    Validation() => l10n.errorValidation,
    Conflict() => l10n.errorConflict,
    Unknown() => l10n.errorUnknown,
  };
}
