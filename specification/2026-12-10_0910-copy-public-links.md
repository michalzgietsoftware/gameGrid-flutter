# S115 Copy the public link of a league and of a match

**Status:** Done | **Release:** v0.7.1 Branding and sharing | **ID:** S115

**Depends on:** `2026-12-06_1240-public-league-page.md`, `2026-12-08_1100-league-visibility-toggle.md`, `2026-12-08_1110-two-match-qr-codes.md`

## TLDR

The owner's league page and match page get a "Copy link" button. It copies the absolute public URL (`<SITE_URL>/public/leagues/<id>` for a league, `<SITE_URL>/matches/<id>` for a match) to the clipboard and confirms with a snackbar. For a private league there is nothing to share, so the button is replaced by a short hint that points to the visibility switch (S87). Owner request 2026-12-10: the owner could not find how to share a league.

## Goal

Sharing a public page takes one tap, without typing or editing the address bar.

## Non-goals

- QR download and print: S116.
- No native share sheet (`share_plus`) and no new dependency: the clipboard is `Clipboard.setData` from Flutter.
- No short links, no tracking parameters, no link for a private league or for an archived one.

## Legacy behaviour reference

- SCR-LEAGUE and SCR-MATCH (owner views); the Backlog row "QR download/print, shareable public links" (SCR-MATCH) is closed by S115 and S116. NEW scope.

## Behaviour

- `publicLeagueUrl(siteUrl, leagueId)` in `lib/domain/` next to `matchPublicUrl` (same trailing-slash rule through `siteBaseUrl`, built with `Routes.publicLeaguePath`). Empty `SITE_URL`: no button, same as the spectator QR (S88).
- `CopyLinkButton(url, label)` in `lib/components/`: a tonal button with an icon. On tap it copies the URL and shows the snackbar `linkCopied`; when the clipboard write fails it shows `linkCopyFailed` and selects the text in a read-only field in a dialog (fallback for browsers that deny clipboard access, plain HTTP and old WebViews).
- League page (owner): the button sits in the league header, visible when the league is public and not archived. A private league shows the hint `leagueShareHintPrivate` with a link-styled action that scrolls to or opens the S87 visibility switch.
- Match page (owner): the button sits next to the spectator QR code, visible when the league is public. A private league shows the same hint.
- Visitors and non-owners never see the button.

## Files to create / change

| Path | Action | Purpose |
|---|---|---|
| `lib/domain/public_league_url.dart` | create | `String publicLeagueUrl(String siteUrl, String leagueId)` |
| `lib/components/copy_link_button.dart` | create | button, clipboard write, snackbar, fallback dialog |
| `lib/pages/league/**` | change | place the button and the private hint |
| `lib/pages/match/match_page.dart` | change | place the button next to the spectator QR |
| `lib/l10n/app_en.arb`, `lib/l10n/app_pl.arb` | change | keys below |
| `lib/components/CLAUDE.md`, `lib/domain/CLAUDE.md` | change | docs rule |

## Service API and Controller API

None. The page passes `Dependencies.of(context).siteUrl` and the league visibility it already has.

## l10n keys

| Key | EN | PL |
|---|---|---|
| `shareCopyLink` | Copy link | Kopiuj link |
| `linkCopied` | Link copied | Skopiowano link |
| `linkCopyFailed` | Could not copy. Select the link below. | Nie udało się skopiować. Zaznacz link poniżej. |
| `leagueShareHintPrivate` | This league is private. Make it public to share a link. | Ta liga jest prywatna. Ustaw ją jako publiczną, aby udostępnić link. |
| `matchShareHintPrivate` | The league is private, so the match page cannot be shared. | Liga jest prywatna, więc strony meczu nie można udostępnić. |

## Acceptance criteria

- [ ] The copied text equals `<SITE_URL>/public/leagues/<id>` (league) and `<SITE_URL>/matches/<id>` (match) exactly; tests cover a trailing slash and an empty `SITE_URL`.
- [ ] The button is in the tree only for the owner and a public league; a private league shows the hint, an archived one shows neither.
- [ ] A clipboard failure shows the fallback dialog with the URL selectable.
- [ ] No overflow at 320 dp or text scale 2; the button has a 48 dp tap target and a semantics label.
- [ ] A widget test with a fake clipboard (`TestDefaultBinaryMessengerBinding` platform channel mock) asserts the copied value.

## Tests to write

- `test/domain/public_league_url_test.dart`
- `test/components/copy_link_button_test.dart`
- `test/pages/league/league_share_link_test.dart`
- `test/pages/match/match_page_share_link_test.dart`

## Open questions

1. Placement on the league page: header next to the visibility badge (default) or in the actions menu.
2. Does the copy also work for a started league that is public but has no matches yet? Default: yes, the public page shows an empty state.

## Done when

The standard checklist; both ARB files; docs rule; the owner copies a link on the deployed site and opens it in a private window.

## Backtrack

Slice A (`CopyLinkButton`, `publicLeagueUrl`, l10n keys):

- The fallback dialog shows the URL in a `SelectableText`, not in a read-only `TextField`. The text is selectable either way; the field added nothing for a single line.
- The dialog's dismiss button reuses `commonCancel` (no new key), so it reads "Cancel" in EN and "Anuluj" in PL.

Slice B (league page and match page):

- League page: the private hint is plain text under the S87 switch, not a link-styled `TextButton`. The switch sits in the same header, so the hint points to it without scrolling or navigation (the allowed fallback). No new navigation.
- League page: the share control is a new optional `shareSection` slot on `LeagueHeader`, placed under the switch (not next to the visibility badge, the open question 1 default). The header stays generic: the page builds the widget.
- League page owner check: the page is the owner view by construction (`LeagueDetailController` loads through `getMine`, which RLS limits to the owner; anyone else gets NotFound). No separate `isOwner` check was added.
- League page archived: `league.archivedAt != null` hides both the button and the hint.
- Match page: the share control and the private hint sit next to the spectator QR inside `MatchOwnerSection` (new `leagueIsPublic` parameter). They are built only when `SITE_URL` is set, the same condition as the spectator QR, so the private hint is also hidden without `SITE_URL`.
- Match page archived: now handled. The match detail select embeds `archived_at` in the league (`league:league_id(...,archived_at)`) and `LeagueInfo.archivedAt` (`isArchived`) reads it. `MatchOwnerSection` gets a `leagueIsArchived` flag and builds neither the share button nor the private hint for an archived league. The spectator QR is unchanged.
- A11y test (`test/a11y/semantics_test.dart`, teams tab): the private-league hint made the header about 24 px taller, which moved the centred empty state and the generate box into the bottom-right swoosh of `AppBackdrop`. `textContrastGuideline` then took the backdrop blend as the text colour and failed at about 1.55:1. The real ratio is `textPrimary` 0F1722 on the blend 98adf1, about 8:1, so this is a false positive of the checker, not a product defect, and the teams tab was not restyled. The teams-tab test now uses a public fixture (the copy-link state). The private state has its own test ("league page, private hint meets the guidelines") on a 360x1000 surface, where the four guidelines pass.
