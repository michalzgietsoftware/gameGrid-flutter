# lib/controllers/ - controllers (ChangeNotifier)

**Responsibility:** all screen logic and state. Pages are thin views that listen to a controller and forward user intents to it.

## File map

```
base_controller.dart - LoadableController mixin: ViewState {idle, loading, ready, error}, AppError? error, run(action, {showLoading = true}) maps Err to error (showLoading false keeps the state until the result: background refresh), no notify after dispose
dashboard_controller.dart - DashboardController (S19): groups (GroupedLeagues from LeagueService.listMine), total, hasLoaded; load() shows loading, refresh() runs without the loading state and keeps the groups on screen; error keeps the AppError, retry is load()
league_detail_controller.dart - LeagueDetailController(LeagueService, leagueId) (S21): league (null while loading or after a failed fetch), load() shows loading and is the retry, reload() runs without the loading state; NotFound (also another user's league) and other errors are kept in error and clear the league
create_league_controller.dart - CreateLeagueController(LeagueService, clock) (S20): setStartDate, setPublic, submit({name, season}) -> Future<League?> (validates first, no call when invalid, trims, sends leagueStartInstant as startDate, double-submit guard), reset(); fieldErrors (typed CreateLeagueErrors), bannerError (AppError), isSubmitting; one controller per opening of the form, no notify after dispose
league_actions_controller.dart - LeagueActionsController(LeagueService, LeagueRules) (S23): delete(id, status) and archive(id, status) -> Future<Result<void>>; state-forbidden actions return Conflict before any call; busyIds (unmodifiable) per id, a duplicate call for a busy id returns at once without a call, different ids run in parallel; no notify after dispose
team_form_controller.dart - TeamFormController(TeamsController, {team}) (S27): create mode when team is null, edit mode otherwise; fields submit({name, logoUrl}) -> Future<TeamSubmitOutcome> {notSent, unchanged, saved, failed}; validates first (no call when invalid), trims, a blank logo is null; edit sends only changed fields (clearLogo when a logo is removed) and nothing changed is unchanged with no call; Conflict(duplicateTeamName) -> fieldErrors.name = duplicate, other errors -> bannerError; a submit in flight returns notSent; fieldErrors (TeamFormErrors), isSubmitting, isEdit; no notify after dispose
teams_controller.dart - TeamsController(TeamService, leagueId) (S26): teams (unmodifiable, ordered by the service), load() shows loading and is the retry; add(name, logoUrl), update(team, {name, logoUrl, clearLogo}) (S27: clearLogo wins over logoUrl) and remove(team) (S28: hard delete, a second call for a team in flight returns businessRuleViolation with no call) delegates and refreshes in the background on Ok (a failed mutation returns its Err and keeps the list; a failed refresh after an Ok mutation keeps the list, stays ready and sets refreshError); no notify after dispose
schedule_list_controller.dart - ScheduleListController(MatchService, leagueId) (S33): all (kick-off order), fullRange (first match's local day .. day after the last; null without matches), filter (chosen range or fullRange, null without matches), visible (local-day filter, both ends inclusive), setFilter(DateTimeRange), load() is the first fetch and the retry; a reload resets the filter; refresh() is the silent reload (no loading state, no-op while loading, keeps filter and list, a failure keeps the list; the token moves only on success)
set_entry_controller.dart - SetEntryController(MatchService, leagueId, Match) (S36): five SetDrafts preloaded from match.setScores, sets, homeWins, awayWins, matchWon, isSetEnabled(index, homeSide) (all off after 3 sets), canSave (validateMatch valid), setErrors (always), formError (after the first submit attempt only), setScore(index, {home, away}) (digits, clamp 99), focusSet(index) / blurSet(index) (a focused row does not count toward the lock), onBlur(index) autofill, clearSet(index), formHint (MatchFormError once a set is filled, no attempt rule), matchWon counts complete valid sets outside the focused row, submit() -> Future<Result<Match>> (Validation without a call when invalid; the sets won and filled sets sent; a second call while in flight returns the pending result); isSubmitting; no notify after dispose
simple_result_controller.dart - SimpleResultController(MatchService, leagueId, Match) (S37): FinalScore enum (the six legal scores, home and away sets won), selected, select(score), locked (match has set scores; blocks selection and submit), canSave, isSubmitting, submit() -> Future<Result<Match>> sends ResultInput with the final score and no setScores; no selection or locked gives Validation without a call; a second call while in flight returns the pending result; no notify after dispose
schedule_controller.dart - ScheduleController(ScheduleService) (S31, options S84): isGenerating, error (cleared on success), lastCreated (match count of the last success); generate(leagueId, ScheduleOptions) -> Future<Result<int>>; a call while one is in flight returns businessRuleViolation with no service call; no notify after dispose
schedule_options_controller.dart - ScheduleOptionsController(now, leagueStartDay, teamCount) (S84): dialog state: options (defaults: league start if today or later, else today; Saturday, 18:00, 90 min), window (S83), startInPast, windowError, plan (null on error), canGenerate; setters: setStartDay, setEndDay (null = open), setWeekday (last one cannot be removed), setFirstMatch, setSlotMinutes (ArgumentError outside 60/75/90/120); no I/O
locale_controller.dart - LocaleController: language override (null = system), persisted under `pref_locale` via PreferencesService
register_controller.dart - RegisterController (S13): validates email, password (min 8) and confirmation (domain validators, no service call when invalid), submit({email, password, confirm}), one submit in flight and none after success; typed field errors (AuthFieldError), banner RegisterBanner {emailAlreadyRegistered, network, unknown}; succeeded + submittedEmail (verification needed or signed in both succeed)
reset_password_controller.dart - ResetPasswordController (S14): validates the email (domain validator, no service call when invalid), submit(email), double-submit guard, sent after success (same for known and unknown emails), banner ResetBanner {network, unknown}
login_controller.dart - LoginController (S12): validates email and password (domain validators, no service call when invalid), submit(email, password) -> bool, one submit in flight, banner LoginBanner {invalidCredentials, network, unknown}, `?error=` text clipped to 200 chars
session_controller.dart - SessionController (S10): SessionStatus {unknown, signedIn, signedOut}, user, recoveryPending; start() once, listens to AuthService.events; signOut() returns Result<void> and applies signedOut at once on success (S17); clearRecoveryPending()
update_password_controller.dart - UpdatePasswordController (S15): validates password (min 8) and confirm (domain validators, no call when invalid), submit({password, confirm}), double-submit guard; typed passwordError/confirmError; banner UpdatePasswordBanner {network, unknown}; Validation or Unauthenticated sets linkExpired; success clears the session's recoveryPending
change_password_controller.dart - ChangePasswordController (S16): validates current (required), new (min 8) and confirm (domain validators, no call when invalid), submit({oldPassword, newPassword, confirm}), double-submit guard; typed currentError/passwordError/confirmError; currentWrong + currentWrongCount (page clears the field); banner ChangePasswordBanner {network, unknown}; succeeded (the service signs the user out)
auth_callback_controller.dart - AuthCallbackController (S15): reads type, error and error_description from the query and the fragment; start() waits for the SessionController (10 s timeout); AuthCallbackOutcome {recovery, dashboard, failed} decided once; errorDescription clipped to 200 chars (untrusted text); no navigation (the page navigates)
```

Planned: auth_controller.dart, matches_controller.dart, standings_controller.dart (one controller per feature, named `<feature>_controller.dart`).

## Who calls whom

- Pages -> controllers (listen via `ListenableBuilder` / `ValueListenableBuilder`, call methods).
- Controllers -> `lib/services/` (data access, injected through the constructor) and `lib/domain/` (pure rules).
- Controllers never import `package:supabase_flutter` or any widget; they never touch `BuildContext`.

## Invariants

- State: `ChangeNotifier` for multi-field state, `ValueNotifier` for single values. No Riverpod, no Bloc.
- Every dependency is a constructor parameter (an abstract service interface) so tests pass fakes.
- Expose loading / error / data explicitly; never swallow errors silently.
- Authorization is enforced by RLS, not by the controller; controllers may hide UI but must not rely on it.

## Where new behaviour goes

New feature logic -> a new `<feature>_controller.dart` here. A rule with no I/O (standings, schedule, validation) -> `lib/domain/`. Anything that talks to Supabase -> `lib/services/`.

Size: soft limit ~400 LOC per file; split by responsibility before 500. Tests: test/controllers with fakes (see `test/CLAUDE.md`).
