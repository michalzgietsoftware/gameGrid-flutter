# lib/services/ - Supabase access wrappers

**Responsibility:** the ONLY place that talks to Supabase (PostgREST, Auth, Storage, Edge Functions). Thin and injectable.

## File map

```
app_config.dart   - AppConfig: SUPABASE_URL, SUPABASE_ANON_KEY, SITE_URL, ENV_NAME read from --dart-define; optional APP_VERSION (default `unknown`, not validated); validate() lists missing/invalid defines; parses ENV_NAME into AppEnv (enum in lib/domain/app_env.dart)
supabase_provider.dart - SupabaseProvider: owns the one SupabaseClient (only class reading Supabase.instance); test seam via constructor; report(AppError, {endsSession}) (S52) calls onUnauthenticated (bootstrap wires SessionController.expire) for an Unauthenticated error unless endsSession is false (update password), and onNetworkFailure (bootstrap wires ConnectivityController.onNetworkFailure) for a Network error; returns the error; initialize() passes TimedHttpClient to Supabase
timed_http_client.dart - TimedHttpClient (S52): the http.Client every Supabase request uses; requestTimeout 15 s on the response headers only (the body is not bounded, known limit); a stalled request throws http.RequestAbortedException (postgrest rethrows it without retrying GET requests)
connectivity_probe.dart - ConnectivityProbe interface (S52): isOnline() -> Future<bool>, true when the server answered; tests pass a fake
file_download.dart - FileDownloadService interface (S116): isSupported, saveBytes(bytes, fileName, mimeType) and printPage(png, title, url) -> Future<bool>; tests pass FakeFileDownloadService
file_download_stub.dart - StubFileDownloadService (non-web): isSupported false, both methods false; also the createFileDownloadService() factory for non-web
file_download_web.dart - WebFileDownloadService (web only, S116): dart:js_interop and dart:js_interop_unsafe only (no dart:html, no package:web): saveBytes makes a Blob, an object URL and a clicked, removed <a download> (URL revoked after 10 s); printPage puts a hidden iframe with srcdoc (the PNG as data URL, title and URL as escaped text), waits for its load, calls print() and removes it; every failure is false; also createFileDownloadService()
file_download_factory.dart - conditional export: the web file when dart.library.js_interop, the stub otherwise; app_bootstrap.dart calls createFileDownloadService() once
preferences_service.dart - PreferencesService interface (getString/setString/remove) and SharedPreferencesService, the only code importing shared_preferences
error_mapper.dart - mapError(Object, StackTrace) -> AppError: maps PostgrestException (PGRST301 or 'JWT expired' -> Unauthenticated, S52), AuthException (AuthRetryableFetchException -> Network, S52), network and timeout errors incl. http.RequestAbortedException (S52); anything else -> Unknown; mapRefereeRpcError (S86) reads the raised message of the referee RPCs first (match_started, match_finished, not_league_owner, ...) and falls back to mapError
profile_service.dart - ProfileService interface (S104): setPreferredLocale(languageCode) writes profiles.preferred_locale of the signed-in user (en or pl; no session is Unauthenticated, other codes Validation); implemented by supabase/supabase_profile_service.dart
league_member_service.dart - LeagueMemberService interface (S58): list(leagueId) (members, oldest first), changeRole(leagueId, userId, LeagueRole), remove(leagueId, userId), leave(leagueId); all return Result; the service applies no role rules (RLS and LeagueRules do); writes have no client grant or policy yet, so they are Forbidden until a later spec (S58 Backtrack)
league_service.dart - LeagueService interface (S18): listMine (grouped by status; S58: every league the caller is a member of, via an inner join to league_members, not archived), getMine, getPublic (S45: no user filter, is_public required, private or unknown is NotFound), create (CreateLeagueInput), archive(id, expectedVersion) (S24 compare-and-set), transitionStatus(id, expectedVersion, to) (S24, RPC wrapper, not in UI), delete; all return Result; archive refuses PLANNED and delete refuses non-PLANNED with Conflict (S23)
team_service.dart - TeamService interface (S25, S28): list (by name), add and update (duplicate name -> Conflict(duplicateTeamName), update needs one field), delete (S28 hard delete: SQL DELETE by id; a team with matches fails with 23503, which error_mapper leaves Unknown); all return Result; the league status is not checked here
schedule_service.dart - ScheduleService interface (S31, options S84): generate(leagueId, {required options}) -> Result<int> (matches created); checks 4..30 teams and no FINISHED match, then the S83 window check (Conflict(scheduleWindowInvalid)), then one RPC generate_league_schedule; the league status is not checked here
match_live_service.dart - MatchLiveService interface (S86): getLive(matchId) -> Result<MatchLive?> (the match_live row, null when not live), createRefereeInvite(matchId) -> Result<RefereeInvite> (owner, RPC create_referee_invite), abortLiveMatch(matchId) (owner, RPC abort_live_match); only the owner RPCs have a Dart wrapper
match_service.dart - MatchService interface: listByLeague(leagueId, {status}) (S33) -> Result<List<Match>>, ordered by scheduled_at ascending with both teams embedded; a malformed league id is NotFound; getDetail(matchId) (S42) -> Result<MatchDetail>: the match with both teams and the embedded league, works signed out; unknown, malformed or hidden (private league, non-owner) is NotFound, checked by domain/match_visibility.dart; submitResult(leagueId, matchId, ResultInput, {allowOverwrite = kAllowResultOverwrite}) (S35) -> Result<Match>, S34 checks first (Validation, nothing sent), NotFound on zero rows, a second entry refused by the database -> Conflict(resultAlreadySubmitted) (S69, no pre-read); correctResult(leagueId, matchId, input, {reason}) (S69, owner only: blank reason is Validation, scope check, RPC correct_match_result)
standings_view_service.dart - StandingsViewService interface (S39, test and parity only, not in AppDependencies): listByLeague(leagueId) -> Result<List<StandingsViewRow>> reading the SQL view league_standings (one row per team; null numbers map to 0); a malformed league id is NotFound
auth_service.dart - AuthService interface (S10): currentUser, events (AuthEvent stream), signIn, signUp, signOut, requestPasswordReset, setNewPassword, changePassword; all return Result
supabase/         - the only folder for Supabase implementations of the interfaces above (one README.md, then supabase_<area>_service.dart per area, e.g. supabase_auth_service.dart); every service error goes through provider.report(mapError(...)) (S52); supabase_connectivity_probe.dart (S52) sends one GET to the PostgREST root with its own http.Client, closed after each probe (5 s timeout aborts it); any HTTP answer is online, no answer is offline; every method returns Future<Result<T>>; supabase_schedule_service.dart (S31, S84) checks the league exists, reads team ids (by id) and FINISHED matches, builds pairs in Dart and the dates from ScheduleOptions (S83 window, UTC ISO), and makes one RPC call (p_league_id, p_matches); a window that cannot hold the matches is Conflict(scheduleWindowInvalid); a not-owned league is NotFound, RPC success=false with an RLS message is Forbidden, other failures Unknown(message); supabase_league_service.dart takes the owner id from a `String? Function()` (no user -> Unauthenticated, no query), every owner-scoped query keeps its explicit `user_id` filter. supabase_auth_service.dart picks the email redirect target by `isWeb` (default kIsWeb): web `<siteUrl>/auth/callback`, mobile `io.gamegrid.app://auth-callback` (S15); reset uses the same target (no query, S15 Backtrack item 8 as amended) supabase_standings_view_service.dart (S39) reads the view with the caller RLS (select of the view columns, eq league_id); test and parity only, no production screen uses it.
```

Pattern: one abstract interface per area here (e.g. league_service.dart), with its Supabase implementation in supabase/ (supabase_league_service.dart). supabase_team_service.dart (S25) pre-checks duplicates with `limit(1)` lists, not `maybeSingle` (postgrest-dart 2.9 would hide a 22P02 code).

## Who calls whom

Controllers -> services (through abstract interfaces). Services (`supabase/`, `supabase_provider.dart`, `error_mapper.dart`) -> `supabase_flutter`, and `lib/models/`. Nothing outside `lib/services/` imports `supabase_flutter`. Services may import `lib/domain/` only for `Result` and `AppError`; they never import controllers, pages or the rule files of `lib/domain/`.

## Invariants

- No business rules here: map rows to models, translate errors, nothing else.
- Each service has an abstract interface so controllers are unit-tested with hand-written fakes or `mocktail` mocks.
- Never use the service-role key in the client. The anon key plus RLS is the security boundary.
- Row-to-model mapping lives next to the model (`fromJson`) or in the service, not in the page.
- Service methods return `Result<T>`; a thrown Supabase or network error becomes `Err(mapError(e, st))`. Controllers never see a raw exception.
- `error_mapper.dart` must not import `dart:io` (breaks Flutter web). Socket and http client errors are matched by their `toString()` prefix.

## Where new behaviour goes

New table / RPC / edge function call -> a method on the matching service (or a new service) plus an interface entry. A new migration it depends on -> `supabase/` (see `supabase/CLAUDE.md`).

Size: soft limit ~400 LOC per file. Tests: test/services with a mocked client.
