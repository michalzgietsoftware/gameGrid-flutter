# lib/pages/ - screens (views)

**Responsibility:** routable screens. Thin views: build widgets from controller state, forward user intents. No business logic, no Supabase calls.

## File map

```
landing_page.dart - LandingPage (S17, `/`): logo, app title, tagline, Get Started (to /register, hidden when flags.registerAccount is off) and Sign In (to /login); AppScaffold(showTopBar: false)
config_error_page.dart - shown instead of the app when build-time config is missing or invalid; lists the define names; no top bar
placeholder_page.dart - stand-in for a route whose screen is not built yet; shows the route pattern; showTopBar false for the policy pages (S17)
auth/login_page.dart - LoginPage (S12): email + password form, `?redirect=` (safeRedirectPath, else /dashboard) and `?error=` (plain text in the banner); state in LoginController, created in State from Dependencies.of(context).auth
auth/register_page.dart - RegisterPage (S13): email, password, confirm form; success state replaces the form with the "check your inbox" text (email shown) and a "Go to sign in" button; no automatic sign-in; state in RegisterController
auth/reset_password_page.dart - ResetPasswordPage (S14): email form, EN/PL, Enter submits; success replaces the form with the fixed `resetSent` text and a back-to-sign-in button; state in ResetPasswordController
auth/auth_callback_page.dart - AuthCallbackPage (S15, web `/auth/callback`): spinner (LoadingView) until AuthCallbackController decides; then replaces itself with `/update-password` (type=recovery), `/dashboard` (other types) or `/login?error=<provider text or authCallbackFailed>`; navigates once, the controller starts after the first frame
auth/update_password_page.dart - UpdatePasswordPage (S15, `/update-password`): new password and confirm (autofill newPassword), Enter submits; expired link replaces the form with `updatePasswordExpired` and a link to `/reset-password`; success shows `updatePasswordDone`, then `/dashboard` after 3 s; state in UpdatePasswordController
dashboard/dashboard_page.dart - DashboardPage (S19, `/dashboard`; S23 delete and archive): card actions from LeagueRules (Delete icon for PLANNED with deleteLeague, Archive icon for STARTED/FINISHED with lifecycle), disabled while the league is busy; confirm dialogs via showConfirmDialog, success snackbar and refresh, error snackbar (Delete Failed title for delete) besides the inline dialog error; AppScaffold with the header button Create New League (S20: opens showCreateLeague, then refresh and a success snackbar); controller created in State from Dependencies.of(context).leagues and loaded on each visit (a new page instance); LoadingView skeleton until the first list, ErrorView with Retry (load), EmptyView with the Create Your First League button (same action), RefreshIndicator (pull to refresh); with flags.lifecycle three sections (Planned / Active / Finished, empty ones left out), otherwise one flat list; cards in 1, 2 or 3 columns by width (600 and 900 dp)
dashboard/create_league_dialog.dart - showCreateLeague(context, {now}) (S20): Future<League?>; Dialog on wide (isWide), modal bottom sheet (isScrollControlled, drag handle, keyboard inset) on narrow; _CreateLeagueForm owns its CreateLeagueController and text fields (disposed on close, so the form resets); date picker with firstDate today; banner via AuthErrorBanner; Cancel and submit disabled while saving, PopScope (inside the ListenableBuilder) blocks back and barrier dismiss; the sheet has no drag or barrier dismiss (enableDrag/isDismissible false), the created league is reported by onCreated even if the route closes; Enter in season submits
league/league_detail_page.dart - LeagueDetailPage(leagueId, tab) (S21, S27 wires the Teams tab Add and Edit to showTeamDialog, S28 wires Delete to showDeleteTeamDialog, S32 creates the ScheduleController in State and its success callback switches to `?tab=schedule` and reloads the league, `/leagues/:leagueId`): AppScaffold titled with the league name (leagueTitle while loading); controller created in State from Dependencies.of(context).leagues (recreated when the id changes); backPath from `Routes.backPathFor(Routes.leaguePath(id))` (the back overlay on every state); loading view, _LeagueNotFoundView for NotFound (leagueNotFound + back to /dashboard, never the raw error), ErrorView with Retry for other errors; loaded: header, TabBar + TabBarView (Teams, Schedule, Standings) with the tab index in `?tab=` (tap or swipe does context.go with replace; URL changes animate the tab)
league/league_header.dart - LeagueHeader(league, showLifecycle): name (header semantics), StatusBadge, season, `Created: <date>`, and `Start Date` / `Finished` (finished only when set) only with lifecycle; intl DateFormat.yMMMd in the current locale
league/league_tabs.dart - LeagueStandingsTab(controller): placeholder showing the tab label until S39/S40 fill it; takes the page's LeagueDetailController by constructor
league/schedule_tab.dart - ScheduleTab(controller: ScheduleListController) (S33): loading, error with Retry, empty state, two date fields (Date from / Date to, platform date picker, bounded so from <= to), legend (Planned, Finished), match rows, scheduleNoMatchesInRange when the filter hides every match
league/match_row.dart - MatchRow(match) (S33): local date and time in the active locale, home logo and name, H:A or vs, set list for a finished match, away side, status pill; no tap (S36); MatchStatusPill(status) is the pill and the legend entry
league/teams_tab.dart - TeamsTab(controller: TeamsController, league, rules: LeagueRules, schedule: ScheduleController, onAdd, onEdit, onDelete, onScheduleCreated) (S26, S32; the page wires them): add button, the frozen reason as visible text under it, the schedule section (S32, below), a refreshError notice, loading / error (Retry) / empty / card list; Add, Edit and Delete disabled with the blocker's conflict text as tooltip when LeagueRules.canModifyTeams is false; Add and Edit open the team dialog (S27); Delete opens the confirm dialog (S28)
league/schedule_generate_section.dart - ScheduleGenerateSection(league, teamCount, teamsReady, rules, schedule, onCreated) (S32): Generate schedule (tonal, label Generating... while busy; enabled iff LeagueRules.canGenerateSchedule and not generating; the disabled hint is the tooltip), the info button, a blue box with scheduleMinTeams for 0 to 3 teams, a green inline success (scheduleGenerated) for 5 s (cancelled on dispose), mapped red error text until the next attempt; success also shows the snackbar on a messenger captured before the request and calls onCreated (the page switches to the Schedule tab and reloads the league)
league/schedule_info_tooltip.dart - ScheduleInfoTooltip (S32): IconButton with the title as tooltip; tap or Enter opens an AlertDialog with scheduleInfoTitle and scheduleInfoBody (Close from MaterialLocalizations); not tooltip-only
league/delete_team_dialog.dart - showDeleteTeamDialog(context, {teams, team}) (S28, hard delete): Future<bool>; the shared confirm dialog (S07) with the question (team name), the permanent-delete note and destructive Delete; the success snackbar (teamDeleted) on a messenger captured before the dialog; a failure (frozen league, Conflict) stays inline in the dialog; buttons and dismissal blocked while the request is in flight
league/team_dialog.dart - showTeamDialog(context, {teams, team}) (S27): Future<bool> (true when saved; the success snackbar is shown here through a messenger captured before the route opens); add form (no team) or edit form (prefilled); _TeamForm owns its TeamFormController and text fields; Dialog on wide screens, modal bottom sheet (isScrollControlled, drag handle, keyboard inset, enableDrag and isDismissible off) on narrow; banner via AuthErrorBanner, name field error (required, too long, teamAlreadyExists), logo field error (validationLogoUrl); Save and Cancel disabled and PopScope blocks back and barrier while saving
league/team_card.dart - TeamCard(team, editable, frozenMessage, onEdit, onDelete) (S26): TeamAvatar, name, Edit and Delete text buttons; disabled ones carry frozenMessage as a tooltip
dashboard/league_card.dart - LeagueCard(league, showLifecycle, actions): the text part is one InkWell to Routes.leaguePath (Enter and Space too), name, season, status badge and `Starts: <date>` (intl DateFormat.yMMMd in the current locale) only with lifecycle; `actions` (S23 buttons) sit below it, outside the InkWell, so their taps never navigate
profile/profile_page.dart - ProfilePage (S16, `/profile`, protected): wide (>= 840 dp) side NavigationRail with one section, narrow stacked sections; state of the change password form in ChangePasswordController (created in State); language section only when a LocaleController is passed (router passes it)
profile/account_section.dart - AccountSection: read-only email and user id (SelectableText), rebuilds from SessionController
profile/change_password_form.dart - ChangePasswordForm (S16): current, new, confirm; Enter submits; wrong current password clears that field (counter from the controller); success clears the form and shows the snackbar on a messenger captured before the submit (the sign-out moves the app to /login)
profile/language_section.dart - LanguageSection (S16): SegmentedButton system / English / Polski on LocaleController (the dev gallery toggle is English dev text and is not reused)
auth/auth_error_banner.dart - AuthErrorBanner: failure banner above an auth form, live region; shared by the auth pages
splash_page.dart - shown by the auth guard while the session status is unknown (S11): a centred spinner (LoadingView, labelled commonLoading)
not_found_page.dart - 404 for unknown paths, with a link to the landing page; no top bar (showTopBar false)
dev_gallery_page.dart - DEV ONLY (S79): /dev/gallery, registered only when ENV_NAME=local; StatefulWidget that owns the gallery-local Flat/Painted backdrop ValueNotifier (S80); shows the shared components, theme and the EN/PL/system toggle. English dev strings are allowed in this file and in dev_gallery/ (header comment in each file); every other user-facing string uses l10n
dev_gallery/ - sections of the gallery: gallery_section.dart (titled block), feedback_section.dart (snackbars, LoadingView, ErrorView per AppError kind, EmptyView, confirm dialog), locale_section.dart (LocaleController toggle), theme_section.dart (palette swatches, status colours, type samples, Flat/Painted backdrop toggle), avatar_section.dart (TeamAvatar, AppLogo)
```

Planned: one sub-folder per feature (pages/league holds the league page so far; pages/teams, pages/matches, pages/public_match; pages/auth holds login, register, reset password, update password and the auth callback so far; pages/profile holds the profile page), each with its own `CLAUDE.md` once it has more than ~5 files.

## Who calls whom

`lib/router/app_router.dart` (go_router) -> pages -> controllers + lib/components. Controllers are injected via constructor (no global singletons, no `GlobalKey`).

## Invariants

- All user-facing text comes from `AppLocalizations` (both ARB files updated).
- Every screen handles loading, empty and error states.
- Public pages (match page via QR) must work without a signed-in user.
- Layout works on phone and web widths.
- The dev gallery is the only exception to the l10n rule (English dev text, see its header comment). It must stay unreachable outside `ENV_NAME=local`.

## Where new behaviour goes

New screen -> a file here plus a `GoRoute` in `lib/router/app_router.dart` (replace its PlaceholderPage builder). Reusable widget used by 2+ screens -> lib/components.

Size: soft limit ~400 LOC per file; extract widgets into components or a feature widgets folder.
