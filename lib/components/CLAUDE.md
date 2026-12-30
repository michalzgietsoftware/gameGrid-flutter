# lib/components/ - shared UI widgets

**Responsibility:** small, reusable, presentation-only widgets (buttons, cards, empty/error states, QR display).

## File map

```
app_scaffold.dart - AppScaffold: app bar (AppTopBar, S17; `showTopBar: false` gives a plain AppBar with the actions only, or none without actions; S113: `title` never feeds the bar, it sets the `Title` widget (`SMYLE-volley - <title>`, the plain brand when null) and the page's semantics label), AppBackdrop (painted by default, `flat: true` for the plain page colour; transparent scaffold when painted), SafeArea, content capped at 1100 dp, 16 dp gutter, VersionFooter under the body on every page; `backPath` overlays BackOverlayButton at the viewport's top-left (in the side margin, just left of the column (bodyLeft - 48 - 4 dp) when the margin has room, else 8 dp from the edge; S162; not in the app bar); when the body's left edge is inside the button's column (narrow viewports, < 56 dp), the body gets a 64 dp top inset (`backButtonClearance`) so no content intersects the button; with zero clearance the body layout is unchanged
back_overlay_button.dart - BackOverlayButton(path) (S17 backtrack 15): IconButton arrow_back (48 dp, tooltip backButtonTooltip) on a semi-opaque surface circle; context.go(path); focusable and labelled; geometry constants backButtonInset / backButtonExtent / backButtonRight / backButtonClearance (used by AppScaffold)
app_top_bar.dart - AppTopBar (S17, S113; S51: the brand link is at least 48 dp tall): PreferredSizeWidget AppBar replacement; never a back button, not even on a pushed route (`automaticallyImplyLeading: false`, no leading; owner rule 2026-12-08; the back button is BackOverlayButton on the content); logo + brand text `appTitle` (link to /) on the left, nothing else (S113: no page title, no separator, so the bar does not change while a page loads); actions, then UserMenu when signed in or Sign In / Sign Up (hidden when registerAccount is off) when not; rebuilds on SessionController; compact text buttons; S51: below 480 dp or at a text scale above 1.3 the signed-out Sign In / Sign Up collapse into one 48 dp menu (`_AuthMenu`, tooltip userMenuAccount), and each page action takes at most 40 % of the bar width
user_menu.dart - UserMenu(email) (S17): PopupMenuButton labelled with the email (semantics: userMenuAccount); disabled email header, My teams (/teams, S97), My refereeing (/referee-assignments, S106: only when the account holds the referee role, read from AccountRolesController through Dependencies.accountRoles when the menu is built, S138), Profile (/profile) and Logout; Logout calls SessionController.signOut, shows Logging out... and disables the button meanwhile, then goes to /; a failed sign-out shows the error text; S143: Admin panel (/admin) only with the platformAdmin account role.
version_footer.dart - VersionFooter: one selectable line `<version> · <env>` (Dependencies.of(context).buildInfo, AppColors.textPrimary: 4.5:1 over every backdrop colour behind it, S168), one semantics label (versionFooterSemantics), then the PolicyLink (S101)
policy_link.dart - PolicyLink() (S101): TextButton "Privacy policy" (l10n privacyPolicyLink, underlined, AppColors.textPrimary) to Routes.policyGamegrid or policyGamegridPl by locale, context.go; used by the footer, the register page and the team editor
breakpoints.dart  - isWide(context): true at >= 840 dp
standings_table.dart - StandingsTable(rows, scrollVertically = true) (S40, also for S45; S51 scrollVertically false: the league tabs' TabScrollView scrolls it, no inner vertical scroll): columns #, Team, M, W, L, SW, SL, Pts (bold) in the order given (rank = position); narrow (< 840 dp) pins the rank and team columns and scrolls the numeric ones horizontally, wide shows the team column at full width; one row height that grows with the text scale; header cells show the abbreviation with a Tooltip and a Semantics label with the full name; zebra rows from AppColors; no logos
app_error_message.dart - appErrorMessage(context, AppError): exhaustive AppError -> l10n text (never server text); Conflict is an exhaustive switch over ConflictKind: the three lifecycle kinds (S22), the four schedule kinds (S31, S84) and the three live-match kinds (S86: matchAlreadyStarted, matchNotStarted, matchFinished) have their own text, the member kinds (S123: userNotFound, alreadyMember, rateLimited) and the invitation kinds (S62, S61 duplicate pending) have their own text, the other kinds (referee claim and stats kinds, ownerRowLocked included) explicitly fall back to errorConflict
offline_banner.dart - OfflineBanner(connectivity) (S52): strip above the whole app while offline (Semantics live region, wraps at 320 dp, text scale 2); nothing while online. ConnectivityFrame(connectivity, child) (S52): the root column (banner, then the navigator with its top padding removed while offline), pauses the connectivity probes when the app is not resumed and resumes them; mounted once by GameGridApp; S138: optional onResumed runs on every resume (the account roles are read again)
error_view.dart  - ErrorView(error, onRetry?): localised message + Retry button
loading_view.dart - LoadingView(skeleton?, rowCount?): centred spinner or skeleton rows, labelled commonLoading
empty_view.dart  - EmptyView(icon, title, body, actionLabel?, onAction?): empty state; a non-null actionLabel always shows the button, disabled when onAction is null (S19)
status_badge.dart - StatusBadge(LeagueStatus) (S19): pill with the status label (statusPlanned/Started/Finished); status colour (AppColors.planned/started/finished) as a dot, label in primary text; one semantics node with the label
app_tonal_button.dart - AppTonalButton({onPressed, label, icon, minimumSize}) (S167, replaces tonalButtonStyle of S162): blue tonal button (accentFill, white text; disabled border fill) because Flutter has no theme slot for FilledButton.tonal and the FilledButton theme is gold; with icon it is tonalIcon
visibility_badge.dart - VisibilityBadge(isPublic) (S87, S167): pill with the Public (gold tint, onGold text, globe) or Private (surfaceVariant, textSecondary, lock) label, one semantics node with the label
copy_link_button.dart - CopyLinkButton({url, label}) (S115): tonal button with link icon (48 dp target); copies via Clipboard.setData, linkCopied snackbar; on failure linkCopyFailed snackbar and a dialog with the URL as SelectableText (cancel button); text is the accessible label.
qr_actions.dart - QrActions({url, caption, fileBaseName, leading}) (S116, S118, S168): Download QR and Print QR (tonal buttons, 48 dp, centred Wrap; `leading` widgets such as Copy link share the row and stay when downloads are unsupported) under a public owner QR code; Download and Print only when Dependencies.fileDownload.isSupported (web), and with no `leading` and no support it builds nothing; QrActionRunner (one busy flag, renderQrPng, then saveBytes (smyle-<kebab>-qr.png, image/png) or printPage; failures show qrDownloadFailed or qrPrintUnavailable) is the one implementation; QrDownloadButton and QrPrintButton are the buttons on a runner (the league share row builds them too)
snackbar_service.dart - SnackbarService(showSuccess / showError(context, message), showSuccessOn(messenger, message), showErrorOn(messenger, message) (S98)): 4 s floating snackbar via ScaffoldMessenger; showSuccessOn takes a captured messenger for messages shown across a redirect (S16)
confirm_dialog.dart - showConfirmDialog(context, ...): Future<bool>; onConfirm awaited, buttons disabled while pending, Err keeps the dialog open
pinned_tab_bar_delegate.dart - PinnedTabBarDelegate(tabBar) (S51): SliverPersistentHeader delegate that pins a TabBar in a NestedScrollView header on an opaque background; the league and public league pages use it so the header scrolls away and the tab content keeps its height
app_logo.dart - AppLogo({size}): brand image (assets/images/volleyref_logo.png, brandLogoAsset), localised appLogoSemantics label
qr_dialog.dart - showQrDialog(context, {url, caption, title, fileBaseName, displayCaption, copyLinkLabel}) (S118; S166 copyLinkLabel adds a CopyLinkButton above the code, null leaves it out, and the dialog is at most qrDialogMaxWidth = 480 dp wide): Future<void>; a plain Dialog (not AlertDialog: the QR image lays out with a LayoutBuilder, which AlertDialog cannot measure) with the title, MatchQrCode of url (caption displayCaption), QrActions under it, scrolling content, Close (qrClose); 16 dp inside the screen edges
match_qr_code.dart - MatchQrCode({data, semanticsLabel, caption}) (S44, S88): QrImageView 200 px, quiet zone 2 modules (padding computed from the module count), error correction M, black modules on white in every theme; optional caption under the code (labelLarge, 200 px wide, wraps); the match page builds it for the owner only
request_card.dart - RequestCard(text, actions) (S141): full-width Card (the parent stretches it): the text, then the actions in a wrapping row; the dashboard Notifications section and the My teams League requests use it
test_id.dart - TestId(id, child) (S48): `Semantics(identifier:)` wrapper; on the web the id is the `flt-semantics-identifier` attribute the e2e tests (e2e/) locate by; no layout, no text; the ids are the legacy data-testid names (table in e2e/README.md)
team_avatar.dart - TeamAvatar({logoUrl, size}): circular network logo; null/blank URL or load error falls back to the default brand image; one semantics node (label on the outer Semantics)
referee_avatar.dart - RefereeAvatar(referee: MatchReferee, size) (S64): pending = greyscale and dimmed (label refereePending), confirmed = normal picture (refereeConfirmed), declined and expired = a text chip, revoked = nothing; image falls back to a person icon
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
page_heading.dart - PageHeading(text) (S113): the page title as a headline at the top of a page body, for pages whose title is no longer in the bar; a header for screen readers
