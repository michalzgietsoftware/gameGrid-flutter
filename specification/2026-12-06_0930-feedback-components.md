# S07 Feedback components: snackbar service, loading, error, empty state, confirm dialog

**Status:** Draft | **Release:** v0.1.0 Foundation | **ID:** S07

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

- [ ] `ErrorView` renders a distinct message per `AppError` subtype and `Conflict` kind.
- [ ] `showConfirmDialog` disables both buttons while `onConfirm` runs and stays open when it returns an error.
- [ ] Snackbar service has a success and error style and auto-dismiss of 4 s.

## Tests to write

- `test/components/error_view_test.dart`: one case per subtype, retry callback
- `test/components/confirm_dialog_test.dart`: disabled while pending, closes on success, stays on failure

## Open questions

- Conflict-kind messages are added by the spec that introduces the kind (S22, S25, S31) to keep this spec small.

## Done when

- [ ] Acceptance criteria above all checked
- [ ] `flutter analyze` clean and `flutter test` green
- [ ] New strings present in both ARB files, `flutter gen-l10n` run, no hardcoded user-facing strings
- [ ] Relevant micro maps (`lib/**/AGENTS.md`) and `CLAUDE.md` updated if files/ownership changed
- [ ] Roadmap row status updated in `specification/roadmap.md`
- [ ] One PR for this spec only
