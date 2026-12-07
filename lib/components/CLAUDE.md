# lib/components/ - shared UI widgets

**Responsibility:** small, reusable, presentation-only widgets (buttons, cards, empty/error states, QR display).

## File map

```
app_scaffold.dart - AppScaffold: app bar, AppBackdrop (painted by default, `flat: true` for the plain page colour; transparent scaffold when painted), SafeArea, content capped at 1100 dp, 16 dp gutter, VersionFooter under the body on every page
version_footer.dart - VersionFooter: one selectable line `<version> · <env>` (Dependencies.of(context).buildInfo, AppColors.textSecondary), one semantics label (versionFooterSemantics)
breakpoints.dart  - isWide(context): true at >= 840 dp
app_error_message.dart - appErrorMessage(context, AppError): exhaustive AppError -> l10n text (never server text)
error_view.dart  - ErrorView(error, onRetry?): localised message + Retry button
loading_view.dart - LoadingView(skeleton?, rowCount?): centred spinner or skeleton rows, labelled commonLoading
empty_view.dart  - EmptyView(icon, title, body, actionLabel?, onAction?): empty state
snackbar_service.dart - SnackbarService(showSuccess / showError(context, message), showSuccessOn(messenger, message)): 4 s floating snackbar via ScaffoldMessenger; showSuccessOn takes a captured messenger for messages shown across a redirect (S16)
confirm_dialog.dart - showConfirmDialog(context, ...): Future<bool>; onConfirm awaited, buttons disabled while pending, Err keeps the dialog open
app_logo.dart - AppLogo({size}): brand image (assets/images/volleyref_logo.png, brandLogoAsset), localised appLogoSemantics label
team_avatar.dart - TeamAvatar({logoUrl, size}): circular network logo; null/blank URL or load error falls back to the default brand image; one semantics node (label on the outer Semantics)
```

## Who calls whom

Pages -> components. Components depend on Flutter, `AppLocalizations`, `lib/domain/` (AppError, Result) and `lib/design/` only; they receive data and callbacks as parameters.

## Invariants

- No controller, service or Supabase access inside a component.
- No hardcoded user-facing strings; accept text parameters or use `AppLocalizations`.
- Each component gets a widget test in test/components when it has behaviour.

## Where new behaviour goes

A widget needed by two or more screens. Single-screen widgets stay next to their page.

Size: soft limit ~400 LOC per file.
