# S116 Download and print the QR codes

**Status:** Done | **Release:** v0.7.1 Branding and sharing | **ID:** S116

**Depends on:** `2026-12-08_1110-two-match-qr-codes.md`, `2026-12-10_0910-copy-public-links.md`

## TLDR

The spectator QR code of a match (and a new QR code of the public league page) can be saved as a PNG and printed. The owner puts the printout on the hall wall so people can follow the league and the match. The referee QR code (S86) is not downloadable: it is a credential-like link with an expiry. Owner request 2026-12-10, closing the Backlog row "QR download/print".

## Goal

A printable, scannable QR code with a caption, in two taps, on web and mobile.

## Non-goals

- No PDF generation and no multi-page poster.
- The referee QR code (S86) is excluded on purpose: its payload is a one-time link that must not end up in a downloaded file.
- No custom colours or logo inside the code (the quiet zone and black on white of `MatchQrCode` stay).

## Legacy behaviour reference

- SCR-MATCH, Backlog row "QR download/print, shareable public links". NEW scope.

## Behaviour

- A `QrActions` row under a spectator or league QR code: **Download PNG** and **Print**. Shown to the owner only, for a public league (same rule as S115).
- PNG: `MatchQrCode` content is rendered with `QrPainter` to a 1024 px image, white background, quiet zone 2 modules, with the caption (league or match name) drawn under the code. File name: `gamegrid-<kebab-name>-qr.png`.
- Web only (owner decision 2026-12-10, question 2: no new packages): the PNG is handed to the browser as a download through a conditional import (`lib/services/file_download_web.dart`, `file_download_stub.dart`) using `dart:js_interop` from the SDK (no `dart:html`, no new package; `package:web` is not in `pubspec.lock` and is not added). Print uses `window.print()` on a print-only layout (the code, the caption and the URL as text, no app chrome) through the same conditional import.
- Android and iOS builds: `QrActions` is not shown (the stub service returns false); the code stays on screen and S115 copies the link.
- A `SITE_URL` that is empty hides both actions.

## Files to create / change

| Path | Action | Purpose |
|---|---|---|
| `lib/components/qr_actions.dart` | create | Download and Print buttons |
| `lib/domain/qr_png.dart` | create | render a QR payload and caption to PNG bytes (pure Dart plus `dart:ui`, the only `dart:ui` use in `domain` is documented) |
| `lib/services/file_download.dart`, `file_download_web.dart`, `file_download_stub.dart` | create | save and print bytes behind an interface; web implementation |
| `lib/pages/match/match_page.dart`, `lib/pages/league/**` | change | place `QrActions`; league QR code for the public page |
| `lib/l10n/app_en.arb`, `lib/l10n/app_pl.arb` | change | keys below |
| `lib/components/CLAUDE.md`, `lib/services/CLAUDE.md`, `lib/domain/CLAUDE.md` | change | docs rule |

## Service API

```dart
abstract class FileDownloadService {
  /// Offers [bytes] as a file named [fileName]; false when the platform cannot.
  Future<bool> saveBytes(Uint8List bytes, String fileName, String mimeType);
  /// Opens the print dialog for the print-only layout of [title] and [url]; false when unavailable.
  Future<bool> printPage({required Uint8List png, required String title, required String url});
}
```

## Controller API

None; the actions are called from the page through the injected service (`Dependencies`).

## l10n keys

| Key | EN | PL |
|---|---|---|
| `qrDownload` | Download PNG | Pobierz PNG |
| `qrPrint` | Print | Drukuj |
| `qrDownloadFailed` | Could not save the file. | Nie udało się zapisać pliku. |
| `qrPrintUnavailable` | Printing is not available here. | Drukowanie nie jest tu dostępne. |
| `leagueQrLabel` | QR code of the league page | Kod QR strony ligi |
| `leagueQrCaption` | Follow the league | Śledź ligę |

## Acceptance criteria

- [ ] The PNG decodes to exactly `<SITE_URL>/matches/<id>` or `<SITE_URL>/public/leagues/<id>` (test decodes with the same QR library or compares the module matrix).
- [ ] The referee code has no download or print action in any state.
- [ ] Actions only for the owner, only for a public league, only on web builds, hidden when `SITE_URL` is empty. `pubspec.yaml` has no new dependency.
- [ ] A fake `FileDownloadService` is used in every test; failure paths show the snackbars above.
- [ ] No overflow at 320 dp or text scale 2.

## Tests to write

- `test/domain/qr_png_test.dart`
- `test/components/qr_actions_test.dart`
- `test/pages/match/match_page_qr_actions_test.dart`
- `test/pages/league/league_qr_test.dart`

## Open questions

1. DECIDED 2026-12-10 (owner): no new dependencies (`share_plus`, `printing` not allowed). Download and print are web only; a mobile download or print is a Backlog thread if it is ever wanted.
2. Should the downloaded PNG carry the league name as the caption? Default: yes, the league name, and the match title for a match.

## Done when

The standard checklist; both ARB files; docs rule; the owner prints a code and scans it from the sheet.

## Backtrack

Slice A (domain, services, fake):

- `lib/domain/qr_png.dart` imports `package:flutter/painting.dart` (TextPainter for the caption) and `dart:ui` (PictureRecorder, PNG encoding). This is the one documented Flutter exception in `lib/domain/`; the rest of the folder stays pure Dart.
- Colours come from `AppPaletteFixed` (black and white), not from the theme, so printed and downloaded codes do not change with dark mode.
- `FakeFileDownloadService` is the test default (`testAppDependencies` passes it), so no test reaches the real web implementation.
- No QR decoder is in the project and the spec forbids a new package. The criterion "the PNG decodes to exactly the URL" is therefore covered by checking that the painter uses the same `QrCode` matrix for the URL as `MatchQrCode` and by pixel checks (quiet zone white, first finder module black, equal payloads give equal bytes), not by scanning the image.
- `WebFileDownloadService.printPage` (`lib/services/file_download_web.dart`) removes the print iframe on its `afterprint` event, with a 60 s timer as fallback, instead of right after `print()` returns: Safari (and maybe Firefox) can return from `print()` before the preview is built. The immediate removal stays for the failure path only. Not run in a browser here; needs a manual check in Safari and Firefox.

Slice B (QrActions, placement, l10n):

- The spectator actions live in `_SpectatorCode` inside `lib/pages/match/match_owner_section.dart`, not in `match_page.dart`: the owner section already builds the spectator QR and the referee QR, so the actions go next to the code they belong to.
- The league QR block is built by `leagueShareSection(context, league)` in a new file `lib/pages/league/league_share_section.dart` (a function returning `Widget?`, null builds nothing, as the header expects). The S115 `_shareSection` moved there unchanged in behaviour; `league_detail_page.dart` lost the method and the two imports.
- The league QR appears only in the owner's share slot. The public league page has no QR block (it is not owner-only UI and the spec places the code in the owner's header).
- `QrActions` checks `Dependencies.fileDownload.isSupported` itself (no flag passed from the page), and disables both buttons while an action runs (one busy flag, `mounted` checks after the await).
- `QrActions` catches any error from rendering or the browser call and reports it through the failure snackbar, so no exception reaches the tap handler.
