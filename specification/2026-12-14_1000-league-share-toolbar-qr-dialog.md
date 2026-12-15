# S118 League share toolbar and QR dialog

**Status:** Done | **Release:** v0.7.2 UI polish | **ID:** S118

**Depends on:** `2026-12-10_0910-copy-public-links.md`, `2026-12-10_0915-qr-download-and-print.md`

## TLDR

On the owner's league page the share block (S115, S116) takes too much vertical space: the copy button, a 200 dp QR code and two more buttons stacked. It becomes one row of four actions: **Copy link | Display QR | Download QR | Print QR**. "Display QR" opens a modal dialog with the QR code and, under it, **Download QR | Print QR**. Owner request 2026-12-14, after the first production use of v0.7.1.

## Goal

The league header stays short, and the QR code is one tap away.

## Non-goals

- No change of the match page (S115, S116 stay as they are there: spectator QR with its actions).
- No change of who sees the block, of the URLs, of the PNG renderer or the file service (S116 engine).
- The referee QR (S86) is still excluded.

## Legacy behaviour reference

- SCR-LEAGUE owner view. NEW scope: owner request.

## Behaviour

- League header share block (owner, public, not archived, `SITE_URL` set, as in S115/S116): a single `Wrap` row, in this order: Copy link, Display QR, Download QR, Print QR. The row wraps to a second line only when the width is too small (320 dp, text scale 2); it never overflows. Download and Print are shown only when `FileDownloadService.isSupported` (web); on mobile the row is Copy link and Display QR.
- Private league: the hint of S115 as today (no row). Archived: nothing.
- Download QR and Print QR in the row act on the league URL directly (same code as the buttons under the spectator QR: `renderQrPng`, `saveBytes`, `printPage`; caption and file name are the league name).
- Display QR opens a modal dialog (`showDialog`): title `leagueQrLabel`, the `MatchQrCode` of the public league URL with the caption `leagueQrCaption`, under it Download QR and Print QR (same `QrActions` widget as on the match page, same busy flag and failure snackbars), and a Close button. The dialog scrolls when the screen is short and never overflows at 320 dp and text scale 2.
- The inline QR code under the copy button is removed from the league header.
- Button labels: `qrDownload` becomes "Download QR" / "Pobierz QR" and `qrPrint` becomes "Print QR" / "Drukuj QR" everywhere they are used (the match page too, one wording across the app).

## Files to create / change

| Path | Action | Purpose |
|---|---|---|
| `lib/pages/league/league_share_section.dart` | change | one-row toolbar instead of the stacked block |
| `lib/components/qr_dialog.dart` | create | `showQrDialog(context, url, caption, title, fileBaseName)`: the modal with the code and `QrActions` |
| `lib/components/qr_actions.dart` | change | optional compact variant or reusable pieces so the row and the dialog share the download and print logic (one implementation) |
| `lib/l10n/app_en.arb`, `lib/l10n/app_pl.arb` | change | keys below |
| `lib/components/CLAUDE.md`, `lib/pages/CLAUDE.md`, `test/CLAUDE.md` | change | docs rule |

## Service API and Controller API

None.

## l10n keys

| Key | EN | PL |
|---|---|---|
| `qrShow` | Display QR | Pokaż QR |
| `qrDownload` (value changes) | Download QR | Pobierz QR |
| `qrPrint` (value changes) | Print QR | Drukuj QR |
| `qrClose` | Close | Zamknij |

`shareCopyLink` ("Copy link") stays. `leagueQrLabel` is the dialog title and the semantics label.

## Acceptance criteria

- [ ] The owner league header shows one row with the four actions on web and two actions (Copy link, Display QR) on mobile; no QR code inline.
- [ ] Display QR opens a dialog with the league QR, its caption and Download QR and Print QR under it; Close dismisses it. The dialog payload equals `<SITE_URL>/public/leagues/<id>`.
- [ ] Download and Print from the row and from the dialog call the same service methods with the same arguments (file name `gamegrid-<league>-qr.png`).
- [ ] The header is visibly shorter than in v0.7.1 (the stacked QR block is gone); no overflow at 320 dp and text scale 2, in EN and PL, for the row and the dialog.
- [ ] Hidden or reduced exactly as before: private hint, archived nothing, empty `SITE_URL` nothing.
- [ ] The e2e identifiers are untouched and no header or label `Semantics` sits inside a `TestId` subtree (S113 lesson); `test/a11y` stays green.

## Tests to write

- `test/components/qr_dialog_test.dart`
- `test/pages/league/league_qr_test.dart` (updated: row instead of inline QR, dialog opens)
- `test/components/qr_actions_test.dart` (labels updated)
- `test/pages/match/match_page_qr_actions_test.dart` (labels updated)

## Open questions

1. Default decided: Download and Print stay hidden on mobile builds (S116 owner decision: web only), so the row there has two actions.

## Done when

The standard checklist; both ARB files; docs rule; the owner opens the dialog on the deployed site and downloads and prints from both places.

## Backtrack

- `showQrDialog` has one more optional parameter, `displayCaption` (the text under the code in the dialog, `leagueQrCaption`). The PNG and the print layout keep `caption` (the league name), so one caption could not serve both. Signature in code: `showQrDialog(context, {url, caption, title, fileBaseName, displayCaption})`.
- The dialog is a plain `Dialog` with its own title and Close action, not an `AlertDialog`. `AlertDialog` measures its content with intrinsic dimensions, and the QR image (qr_flutter) lays out through a `LayoutBuilder`, which throws in that case. The scroll, the 16 dp screen inset and the 320 dp layout are as specified.
- The row toolbar and the dialog's `QrActions` each own a separate `QrActionRunner` (busy flag), so a download started in the dialog does not disable the row buttons, and the reverse. The modal blocks the row while the dialog is open, so the two cannot overlap in practice; one implementation is shared.
