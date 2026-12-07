# test/ - tests

**Responsibility:** automated tests. The test tree mirrors `lib/`.

## File map

```
app_smoke_test.dart   - boots GameGridApp: valid config shows the landing page (tagline), invalid config shows ConfigErrorPage on / and a deep route, locale change re-renders, stored locale applied
app_bootstrap_test.dart - bootstrapApp: league service is the Supabase one (also without config), stored locale restored, flags follow ENV_NAME (unknown or missing: all off), Supabase only for valid config, dev gallery enabled only for local, BuildInfo from APP_VERSION and ENV_NAME
pages/config_error_page_test.dart - ConfigErrorPage lists the problem define names
pages/landing_page_test.dart - LandingPage (S17): EN and PL texts, no top bar, Get Started to /register and Sign In to /login, Get Started hidden when registration is off, no overflow at 320 dp
pages/dev_gallery_page_test.dart - DevGalleryPage (S79): every section renders, snackbar buttons, confirm success/throwing flows, EN/PL toggle changes an l10n sample, Flat/Painted backdrop toggle (S80), no overflow at 360 and 1400 dp
services/app_config_test.dart - AppConfig: missing, TODO, bad URL, unknown ENV_NAME, validate(); appVersion default `unknown`, validate() unaffected by it
domain/league_validators_test.dart - LeagueValidators (S20): empty and blank, 100 ok and 101 too long, trimmed length, today ok, yesterday rejected with injected now, calendar-day comparison, required start date, leagueStartInstant 18:00 local with the UTC instant equal to DateTime(y,m,d,18).toUtc() on DST days
domain/validators/auth_validators_test.dart - AuthValidators.email (accepted and rejected formats, required), loginPassword (required, no minimum length), currentPassword (required), password (required, min 8), confirmPassword (required, equality)
domain/result_test.dart - Result: when, map, valueOrNull for Ok and Err
domain/feature_flags_test.dart - table env x flag: known envs all on, unknown env all off
domain/league_rules_status_test.dart - LeagueRules status overloads (S23): canDeleteStatus, canArchiveStatus and the blockers by status equal the League methods for the whole status x lifecycle x deleteLeague matrix
domain/league_rules_test.dart - LeagueRules (S22): status x lifecycle x deleteLeague matrix for canModifyTeams, canGenerateSchedule (3/4/30 teams), canDelete, canArchive and the three blockers; rules never mutate the league
services/error_mapper_test.dart - table-driven: each exception or code to its AppError
services/supabase_provider_test.dart - SupabaseProvider returns the injected client
services/supabase_league_service_test.dart - SupabaseLeagueService against a real PostgREST client on helpers/stub_http_server.dart (no mocks): listMine columns, owner and archived filters, order, grouping; getMine single row, PGRST116 NotFound and malformed id (22P02) NotFound for getMine, archive and delete; create payload with the three user columns; archive and delete re-read the status first (S23): PLANNED archive and STARTED/FINISHED delete are Conflict with no write request, the write is scoped by id, owner and status, zero rows NotFound; no user -> Unauthenticated without a request; PostgREST codes mapped
services/supabase_auth_service_test.dart - SupabaseAuthService on mocktail GoTrueClient (isWeb: true): generic signIn Validation, Network for fetch failures, signUp outcomes, callback redirect URL (S13), duplicate email (user_already_exists code, message, empty identities), signUp Validation for other 422s, reset redirect `/auth/callback` (no query, S14, trailing slashes stripped), reset Ok for unknown emails, changePassword order and oldPassword Validation, setNewPassword without sign-out
services/supabase_auth_events_test.dart - SupabaseAuthService.events mapping (split out for the LOC gate): auth event mapping incl. initialSession, userUpdated and mfa events ignored
services/supabase_auth_redirect_test.dart - SupabaseAuthService redirect targets per platform (S15): web sign-up and reset use `<siteUrl>/auth/callback`, mobile uses `io.gamegrid.app://auth-callback` (no query on either), the isWeb default is false on the VM
pages/dashboard/create_league_dialog_test.dart - showCreateLeague (S20): dialog on wide vs bottom sheet on narrow, EN and PL texts, required and 100-character messages, Enter in season submits, past days disabled in the picker (fixed clock), success closes and returns the league, failure keeps it open with the banner, button and Cancel disabled with a spinner while saving (gated fake), reopening starts empty, dismiss while saving (dialog barrier and back, sheet drag, barrier and back: the form stays open until the save completes), no overflow at 320 dp with the keyboard inset
pages/league/league_detail_page_test.dart - LeagueDetailPage (S21) in the real route table: header with lifecycle on/off (badge, start date, finished only when set), created line, EN and PL; tabs default to Teams, tap and swipe write ?tab= with no pushed route (canPop false), URL change moves the tab, unknown tab falls back, league id change on the same route loads the new league, malformed id NotFound; unknown and other users' league show 'League not found.' (EN and PL, no raw error); Retry after a network error; back to /dashboard; back overlay on the loaded and not-found pages goes to /dashboard, none on /dashboard, not in the app bar; nothing intersects the overlay (name, tab bar, not-found text, error view) at 320, 600, 800, 1400 dp; no overflow at 320 and 1000 dp
pages/dashboard/league_card_actions_test.dart - dashboard card actions (S23): visibility matrix status x lifecycle x deleteLeague, tooltips, tap on an action does not navigate (the card text still does), delete dialog ok (snackbar, refresh), failure keeps the dialog with the inline error and the Delete Failed snackbar, Conflict text, cancel, confirm and card button disabled while running, archive ok and failure, EN and PL, no overflow at 320 dp
pages/dashboard/dashboard_page_test.dart - DashboardPage (S19): sections with counts vs flat list (flags.lifecycle on/off), status badge and start date only with lifecycle, empty state with enabled CTA, error and Retry, card tap and Enter/Space go to /leagues/<id> through the real router, EN and PL, no overflow at 320 and 1000 dp
controllers/league_detail_controller_test.dart - LeagueDetailController (S21): load ok and loading state, unknown and other users' league NotFound, other errors kept, retry after error, reload keeps the league without loading, failed reload clears it, no notify after dispose
controllers/create_league_controller_test.dart - CreateLeagueController (S20): defaults, success with trimmed values, the 18:00 local instant received by the fake (UTC equal), failure banner, banner cleared on retry, invalid input makes no call, double submit in flight, setStartDate keeps the day, reset, no notify after dispose
controllers/dashboard_controller_test.dart - DashboardController (S19): grouping and order, other users and archived hidden, empty, error and retry, refresh keeps data and does not enter loading, failed refresh keeps groups, no notify after dispose
components/status_badge_test.dart - StatusBadge (S19): three statuses in EN and PL, text and semantics label
pages/profile/profile_page_test.dart - ProfilePage (S16): EN and PL sections, email and selectable user id, narrow stack and wide rail without overflow (320 and 1000 dp), wrong current password flags and clears the field, required messages, Enter submits, network banner, language selector on LocaleController (no section without one), success signs out through the real router and lands on /login with the snackbar
pages/auth/reset_password_page_test.dart - ResetPasswordPage (S14): EN and PL labels, autofill hint, invalid and required email messages, success replaces the form with the resetSent text and a back button, network banner, Enter submits
pages/auth/auth_callback_page_test.dart - AuthCallbackPage (S15) in a router with label routes: error query and fragment go to /login?error=, type=recovery with a session or after the recovery event goes to /update-password, signup goes to /dashboard, signed out and the 10 s timeout go to /login with the generic text (PL too), navigates once, unmount cancels the timer
pages/auth/update_password_page_test.dart - UpdatePasswordPage (S15): EN and PL labels, autofill hints, short, mismatch and required messages, expired link replaces the form and links to /reset-password, network banner, spinner while saving (gated fake), success then /dashboard after 3 s, Enter submits
pages/auth/register_page_test.dart - RegisterPage (S13): EN and PL labels, autofill hints, required, too-short and mismatch messages, success state shows the email and "Go to sign in", duplicate-email banner, network banner, Enter submits
pages/auth/login_page_test.dart - LoginPage (S12): EN and PL labels, ?error= as plain text, required and format messages, rejected login banner, disabled button with spinner while signing in, Enter submits, autofill hints; full app: external and protocol-relative redirects land on /dashboard, in-app redirect lands on its path
components/app_scaffold_test.dart - AppScaffold gutter and 1100 dp content cap (360 and 1400 dp); painted backdrop by default, flat option, both brightnesses; version footer below the body, no overflow at 320 dp (bundled Roboto); top bar by default, showTopBar false gives the plain AppBar or none; back overlay only with backPath (both app bars, 8 dp inset in the side margin), body identical with and without backPath where clearance is zero (1400, 1900 dp) and shifted 64 dp below the button on narrow widths (320, 600, 800 dp), body never intersects the button, no leading back button in either app bar, no overflow at 320 dp with a long title
components/app_top_bar_test.dart - AppTopBar (S17): signed out Sign In and Sign Up (Sign Up hidden when registration is off), navigation, signed in shows UserMenu, session change swaps menu and buttons, actions before the menu, separator only with a title, no top bar on / and /policies/* (full router), 320 dp with a long email and both buttons; back button overlay (S17 backtrack 15): absent without backPath, no leading back button in the top bar, shown with backPath (tap goes to it, tooltip Back, 48 dp target), works without a title, long title at 320 dp (EN and PL, bundled Roboto)
components/user_menu_test.dart - UserMenu (S17): email label and disabled header, Profile goes to /profile, Logout disables the menu with Logging out..., ends on /; failed sign-out shows the error and re-enables the menu (gated fake sign-out)
components/version_footer_test.dart - VersionFooter: label, selectable, EN and PL semantics label, `unknown` without APP_VERSION, wraps at 320 dp
domain/build_info_test.dart - BuildInfo: exact tag, ahead of tag, dev-suffixed tag, dirty, bare sha, unknown, empty
scripts/version_sh_test.dart - scripts/version.sh in a temp git repo: unknown without commits, tag, ahead, dirty, bare sha (skipped without git)
scripts/demo_data_test.dart - S82 demo data: supabase/demo_data.sql fixed ids, idempotency markers, no hosted URLs or keys, not in config.toml or the migrations; scripts/demo_data.sh executable, and with stubbed docker/supabase on PATH: clear failures (docker or supabase missing, stack down, psql failure), SQL piped to docker exec psql, accounts printed without keys
components/breakpoints_test.dart - isWide threshold at 840 dp
components/error_view_test.dart - ErrorView: one message per AppError subtype, Conflict generic message, Retry callback
components/app_error_message_test.dart - appErrorMessage per ConflictKind: the three lifecycle kinds in EN and PL, other kinds fall back to the generic conflict text (EN and PL)
components/confirm_dialog_test.dart - showConfirmDialog: destructive line, buttons disabled while pending, closes on success, stays open on failure, cancel
components/feedback_views_test.dart - LoadingView (spinner, skeleton), EmptyView (action, no label hides it, label without callback shows it disabled), SnackbarService (4 s auto-dismiss, error colour)
components/app_logo_test.dart - AppLogo: renders the registered asset, size, EN and PL semantics label
components/team_avatar_test.dart - TeamAvatar: null, empty, blank (default asset), URL (network), HTTP 404 via debugNetworkImageHttpClientProvider (default asset), one semantics node in every state
design/backdrop_test.dart - AppBackdrop: painted (AppBackdropPainter) vs flat (page colour) in both brightnesses, toggling flat keeps a stateful child's State, painter shouldRepaint
design/app_theme_test.dart - both brightnesses: scaffold, ColorScheme, card, buttons, chip, dialog, sheet, list tile, input, navigation bar/rail, app bar, snackbar (radii, colours, Roboto)
design/palette_test.dart - every shared palette token vs the referee values at c88b4dfc (literal table), WCAG contrast rules for text, borders, status colours, white on fills
design/palette_usage_test.dart - no Color(0x...) literal and no ColorScheme.fromSeed outside lib/design/palette.dart (exceptions: none)
design/tokens_test.dart - WCAG AA contrast for the success snackbar token and error colours in light and dark
controllers/league_actions_controller_test.dart - LeagueActionsController (S23): delete and archive Ok, PLANNED archive and STARTED/FINISHED delete Conflict without a service call, service error passthrough, thrown error Unknown, busyIds per id (notify on start and end), duplicate call for a busy id returns without a call, different ids in parallel, busyIds read-only, no notify after dispose
controllers/locale_controller_test.dart - LocaleController: default null, set/persist/restore via FakePreferencesService
controllers/session_controller_test.dart - SessionController: unknown -> signedIn -> signedOut, stored user at start, recovery flag, tokenRefreshed, notify only on change, signOut delegates, successful signOut applies signedOut at once, failed signOut keeps the session, dispose cancels
controllers/reset_password_controller_test.dart - ResetPasswordController (S14): invalid and empty email (no call), trimmed email, success sent, network and unknown banners, banner cleared on retry, double submit in flight, submit after success, completion after dispose
controllers/register_controller_test.dart - RegisterController (S13): validation matrix (order, one submit with all errors, trimmed email), verification-needed and signed-in success, duplicate email, network, generic failure, submit guard (in flight, after success, dispose)
controllers/update_password_controller_test.dart - UpdatePasswordController (S15): validation matrix, success sets the password and clears recoveryPending, Validation and Unauthenticated give linkExpired, network and unknown banners, double submit in flight, submit after success, completion after dispose
controllers/auth_callback_controller_test.dart - AuthCallbackController (S15): error in query and fragment (clipped, trimmed, malformed escape), recovery and signup outcomes, signed out and timeout fail, outcome decided once, dispose stops waiting
controllers/change_password_controller_test.dart - ChangePasswordController (S16): validation matrix (current required, min 8, mismatch, all errors at once, no call when invalid), wrong current password (flag and counter), success, Validation without oldPassword and Unauthenticated as unknown, network banner, double submit in flight, submit after success, completion after dispose
controllers/login_controller_test.dart - LoginController (S12): valid, invalid email, empty password, short password accepted, trimmed email, Validation -> invalid credentials, Network, generic, submit guard (double submit, dispose), ?error= clipping and clearing
controllers/base_controller_test.dart - LoadableController: idle, loading -> ready, loading -> error, clears error, dispose safety, showLoading false (no loading state, notifies once at the end)
helpers/pump_app_test.dart - pumpApp smoke: EN and PL locales, Dependencies.of returns the injected deps
models/league_test.dart - League and LeagueStatus json round trip, unknown status throws FormatException, copyWith and equality; LeagueSummary; GroupedLeagues grouping
l10n/arb_sync_test.dart - EN and PL ARB files: identical message keys, identical placeholder names, every EN key has a @key description
fakes/fake_supabase_helpers.dart - ok / okVoid / err shorthands for Result, and CallRecorder (records fake calls: method + args, countOf)
fakes/fake_preferences_service.dart - FakePreferencesService: in-memory PreferencesService with an inspectable values map
fakes/fake_auth_service.dart - FakeAuthService (S10): emit() auth events, settable currentUser and canned Results per method, calls via CallRecorder
fakes/fake_league_service.dart - FakeLeagueService (S18, S23): in-memory leagues with the owner and state rules (listMine hides archived, other users' rows NotFound, archive refuses PLANNED and delete refuses non-PLANNED with Conflict), per-method canned AppError, calls via CallRecorder
router/routes_test.dart - Routes.backPathFor: league page and its tabs (encoded ids too) -> dashboard; every other path (landing, dashboard, auth, profile, policies, matches, /leagues, extra segments) -> null
router/app_router_test.dart - route table: placeholder paths resolve to their placeholder (reset-password, update-password, register, the callback, profile and dashboard (S19) have real pages), /leagues/:id shows LeagueDetailPage (S21, ?tab= selects the tab), Routes.leaguePath encoding, login/register/reset/update-password pages shown, /auth/callback shows the callback page, unknown path shows NotFoundPage, ?tab= parsed (LeagueTab.fromQuery), /dev/gallery 404 by default and present with enableDevGallery
router/auth_guard_test.dart - authRedirect table: status x path x flags x recoveryPending (unknown -> splash, public pages while unknown, /auth/callback never redirected, protected -> login with redirect, signed-in auth pages, register flag, recovery)
router/safe_redirect_test.dart - safeRedirectPath: accepted in-app paths; rejected protocol-relative, absolute, backslash, scheme, encoded `//`, control and whitespace, over 512, /login, malformed escapes
router/auth_guard_widget_test.dart - whole app with a fake session (logout from /profile and /dashboard ends on / through the real guard, S17): register flag off sends /register to /, on shows RegisterPage; unknown shows SplashPage, signed-out /dashboard lands on /login?redirect=, signed-in /login ends on /dashboard, a session change re-evaluates the location
helpers/pump_app.dart - pumpApp(tester, child, {deps, locale}): Dependencies + MaterialApp with l10n delegates and AppTheme; default locale EN
helpers/bundled_fonts.dart - loadBundledRoboto(): loads the bundled Roboto for width checks (flutter_test would use Ahem, roughly twice as wide); call from setUpAll
helpers/test_dependencies.dart - fakeDependencies(...): AppDependencies with fakes (FakeAuthService + SessionController, FakeLeagueService by default or passed in); testAppDependencies(): the same with all flags on and a BuildInfo, for whole-tree tests
helpers/pump_router.dart - pumpTestRouter(tester, deps, location, routes): a GoRouter with the test routes inside Dependencies, l10n and AppTheme; currentLocation(router); labelledRoute(path, label) as a navigation target
helpers/stub_http_server.dart - StubHttpServer (S18, S23): loopback HttpServer that records each request (method, path, query, Prefer, JSON body) and answers with `queue` (one StubReply per request, in order) and then the settable `reply`, for tests that drive a real HTTP client
branding/launcher_icons_test.dart - generated icons: PNG IHDR sizes of favicon, web and PWA icons (16/192/512, maskable) and iOS 1024 without alpha
```

Planned folders: fakes (more shared fake services, once two tests need the same fake; a fake service implements its interface and records calls through CallRecorder).

## Who calls whom

Controller tests use fake services from the fakes folder (or `mocktail`). Domain tests are plain `test()`. Widget tests pump pages with fake controllers. No test talks to a real Supabase; database behaviour is covered by pgTAP in `supabase/tests/`.

## Invariants

- New logic ships with tests in the same PR; bug fixes start with a failing test.
- Tests are deterministic (inject clocks/random); no external network (a loopback `127.0.0.1` stub server is allowed, see `test/helpers/stub_http_server.dart`).
- `flutter test --coverage` must pass in CI.

## Where new behaviour goes

Mirror the path of the file under test: lib/controllers/x.dart -> test/controllers/x_test.dart.

Size: soft limit ~400 LOC per file; split by scenario group.
