# S07 Feedback components: snackbar service, loading, error, empty state, confirm dialog

**Status:** Done | **Release:** v0.1.0 Foundation | **ID:** S07

**Depends on:** `2026-12-06_0900-app-shell-theme-layout.md`, `2026-12-06_0905-l10n-en-pl-and-locale-controller.md`, `2026-12-06_0915-result-and-app-error-types.md`

## TLDR

Reusable widgets that replace sonner toasts, `LoadingState`, `ErrorState`, empty states and the three confirmation dialogs of the old app.

## Goal

One implementation of each feedback pattern so feature specs never re-invent them.

## Non-goals

- No feature-specific copy (callers pass l10n strings).

## Legacy behaviour reference

See [`docs/legacy/behaviour-inventory.md`](../docs/legacy/behaviour-inventory.md) (search the ids below).

- Section 3 (toasts, dialogs disabled while in flight), `LoadingState`, `ErrorState`, `EmptyState`, DLG-DELETE-LEAGUE / DLG-ARCHIVE-LEAGUE / DLG-DELETE-TEAM structure.

## Files to create / change

| Path | Action | Purpose |
|---|---|---|
| `lib/components/snackbar_service.dart` | create | `SnackbarService` with `showSuccess/showError(String)` using a `GlobalKey<ScaffoldMessengerState>` created in `app.dart` (the only GlobalKey; documented exception) or `ScaffoldMessenger.of` |
| `lib/components/loading_view.dart` | create | centred progress + optional skeleton list variant |
| `lib/components/error_view.dart` | create | message from `AppError` via `appErrorMessage(context, error)` + Retry button |
| `lib/components/empty_view.dart` | create | icon, title, body, optional action |
| `lib/components/confirm_dialog.dart` | create | `Future<bool> showConfirmDialog(context, {title, message, confirmLabel, destructive, onConfirm})` where `onConfirm` is awaited and the button shows progress |
| `lib/components/app_error_message.dart` | create | maps `AppError` subtypes to l10n strings |

## Service API

None in this spec.

## Controller API

None in this spec.

## l10n keys

Add to BOTH `lib/l10n/app_en.arb` and `lib/l10n/app_pl.arb`, then `flutter gen-l10n`.

| Key | EN | PL |
|---|---|---|
| `errorUnauthenticated` | Your session has expired. Please sign in again. | Sesja wygasła. Zaloguj się ponownie. |
| `errorForbidden` | You do not have access to this. | Brak dostępu. |
| `errorNotFound` | Not found. | Nie znaleziono. |
| `errorNetwork` | Connection error. Check your internet connection. | Błąd połączenia. Sprawdź internet. |
| `errorUnknown` | Something went wrong. Please try again. | Coś poszło nie tak. Spróbuj ponownie. |
| `commonConfirm` | Confirm | Potwierdź |
| `commonCannotUndo` | This operation cannot be undone. | Tej operacji nie można cofnąć. |

## Acceptance criteria

- [x] `ErrorView` renders a distinct message per `AppError` subtype and `Conflict` kind.
- [x] `showConfirmDialog` disables both buttons while `onConfirm` runs and stays open when it returns an error.
- [x] Snackbar service has a success and error style and auto-dismiss of 4 s.

## Tests to write

- `test/components/error_view_test.dart`: one case per subtype, retry callback
- `test/components/confirm_dialog_test.dart`: disabled while pending, closes on success, stays on failure

## Open questions

- Conflict-kind messages are added by the spec that introduces the kind (S22, S25, S31) to keep this spec small.

## Done when

- [x] Acceptance criteria above all checked
- [x] `flutter analyze` clean and `flutter test` green
- [x] New strings present in both ARB files, `flutter gen-l10n` run, no hardcoded user-facing strings
- [x] Relevant micro maps (`lib/**/AGENTS.md`) and `CLAUDE.md` updated if files/ownership changed
- [x] Roadmap row status updated in `specification/roadmap.md`
- [ ] One PR for this spec only

## Backtrack

Deviations from this spec made during implementation (date 2026-12-07):

- Two extra l10n keys beyond the table: `errorConflict` (generic message for every `Conflict` kind, the spec had none) and `errorValidation` (generic message for `Validation`; the server text is never shown). Both added to `app_en.arb` and `app_pl.arb`.
- Acceptance criterion "distinct message per `Conflict` kind" is met with one generic `errorConflict` message for all ten kinds. Kind-specific messages arrive with the specs that add them (see Open questions).
- `SnackbarService` methods take a `BuildContext`: `showSuccess(context, message)` / `showError(context, message)`. This uses `ScaffoldMessenger.of`, the option the spec allows, so there is no `GlobalKey` and `app.dart` is unchanged.
- `lib/design/tokens.dart` gained `AppColors.success` / `onSuccess` (snackbar colours) and `AppLayout.feedbackIconSize` / `skeletonRowHeight`, so components contain no literal colour or size numbers. The spec's file table did not list tokens.
- `ConfirmDialog` shows the `Err` message inline inside the dialog (the spec only required the dialog to stay open), shows `commonCannotUndo` when `destructive` is true, and defaults the confirm label to `commonConfirm`.
- Extra test file `test/components/feedback_views_test.dart` covers `LoadingView`, `EmptyView` and `SnackbarService`; the spec listed only the error and confirm tests.
- Snackbar auto-dismiss is asserted behaviourally (visible at 3 s, gone after the 4 s duration plus animations), because the countdown starts after the enter animation.
- The spec's "micro maps (`lib/**/AGENTS.md`)" is read as `lib/**/CLAUDE.md`, as in the earlier specs.
- `ErrorView` takes an optional `onRetry`; the Retry button is shown only when it is non-null (the spec said "+ Retry button" unconditionally). Reason: some errors have no meaningful retry.
- `LoadingView` gained a `rowCount` parameter (default 3) for the skeleton variant; the spec named only the skeleton option.
- `showConfirmDialog` uses `PopScope(canPop: !pending)`, so system back and barrier taps are blocked while `onConfirm` is pending. The spec did not state this; the legacy rule "dialogs cannot be closed while a request is in flight" is the reason.
- `showConfirmDialog`: a thrown exception from `onConfirm` is converted to `Err(Unknown(e))` and shown as `errorUnknown` inline, and the dialog is re-enabled. Without this a throw left the dialog stuck in the pending state.
- `SnackbarService` is a `const` class with a `displayDuration` constant (4 s), `showCloseIcon: true` and `SnackBarBehavior.floating`. The spec gave the 4 s duration and the success/error styles, not these API choices.
- `AppColors.success` is `#2E7D32` (was `finished` `#43A047`). White text on `#43A047` is about 3.3:1, below WCAG AA (4.5:1). `#2E7D32` is about 5.1:1. `AppColors.finished` itself is unchanged. The contrast is asserted in `test/design/tokens_test.dart` for the success token and the light and dark error colours.
