# S52 Error handling, offline and session-expiry behaviour

**Status:** Draft | **Release:** v0.7.0 Parity hardening (e2e, polish, cutover) | **ID:** S52

**Depends on:** `2026-12-06_0945-auth-service-and-session-controller.md`, `2026-12-06_0930-feedback-components.md`

## TLDR

Consistent behaviour for network loss, token refresh failure and `Unauthenticated` results: retry affordances, banner when offline, automatic redirect to login with return path when the session dies, no infinite spinners.

## Goal

Close the gap between the old cookie-based middleware and supabase_flutter's client-side session handling.

## Non-goals

- No offline caching or write queue.

## Legacy behaviour reference

See [`docs/legacy/behaviour-inventory.md`](../docs/legacy/behaviour-inventory.md) (search the ids below).

- Section 1 middleware rules, Q-11, `refetchOnReconnect` in the old query client.

## Files to create / change

| Path | Action | Purpose |
|---|---|---|
| `lib/controllers/connectivity_controller.dart` | create | uses `connectivity_plus` or failed-request heuristics |
| `lib/components/offline_banner.dart` | create | banner |
| `lib/controllers/base_controller.dart` | change | route `Unauthenticated` to `SessionController` |
| `lib/router/auth_guard.dart` | change | session-expired reason |

## Service API

None in this spec.

## Controller API

None in this spec.

## l10n keys

None new (reuse existing keys; no hardcoded strings).

## Acceptance criteria

- [x] `Unauthenticated` from any service signs out and shows the login page with 'Your session has expired'.
- [ ] Offline banner appears within 5 s of connectivity loss and disappears when restored; lists refetch on reconnect.
- [x] Every controller exposes retry; no screen can stay in `loading` for more than the request timeout (15 s) without an error state.

## Tests to write

- `test/controllers/connectivity_controller_test.dart`: state changes
- `test/controllers/unauthenticated_handling_test.dart`: expiry path

## Backtrack

Iteration 1 (implementation, not committed):
- Extra files (not in the table): `lib/services/connectivity_probe.dart` (abstract probe), `lib/services/supabase/supabase_connectivity_probe.dart` (PostgREST read, retry off), `lib/services/timed_http_client.dart` (15 s request timeout for every Supabase request). `lib/controllers/connectivity_controller.dart` and `lib/components/offline_banner.dart` are as listed.
- Plugin: no `connectivity_plus`. Detection is a probe (schedule superseded by iteration 2 below). The failed-request heuristic was not built as a heuristic; iteration 2 uses the failed request only as a trigger for a probe.
- ~~Cost: while the app is open, one small request every about 2 s.~~ Superseded by iteration 2.
- `lib/router/auth_guard.dart` is unchanged. There is no `BaseController` class (only the `LoadableController` mixin, unchanged). The central hook is `SupabaseProvider.report(AppError)`: every Supabase service returns `Err(provider.report(mapError(e, st)))`, and bootstrap wires `onUnauthenticated` to `SessionController.expire`. `expire()` signs out once (single flight, failed sign-out still ends the local session) and sets `sessionExpired`. The login page shows `errorUnauthenticated` while that flag is set; the reason is read from the session, not carried in the URL, so no localised text goes into a route.
- l10n: one new key `offlineBanner` (EN and PL), the spec said none. The expiry text reuses `errorUnauthenticated`.
- Timeouts: centralised in `TimedHttpClient` (passed to `Supabase.initialize`), not per service call. It fails a stalled request with `http.RequestAbortedException`, because postgrest retries GET requests that throw an `Exception` (up to 3 times) but rethrows an abort at once; a plain `TimeoutException` would have made a hung read take about 60 s. `mapError` maps the abort, `AuthRetryableFetchException` (auth transport failure) and PostgREST `PGRST301` / `JWT expired` (to `Unauthenticated`). `pubspec.yaml` gains `http` as a direct dependency (already in the lock).
- Reconnect hook: `ConnectivityController.addReconnectListener`. `DashboardController` and `LeagueDetailController` take an optional `connectivity` and reload silently on offline to online. Other list controllers are not wired yet.
- Retry audit: no code change. Every LoadableController error state already has `ErrorView` with a Retry wired to `load()`/`refresh()` (dashboard, league detail, teams tab, standings, schedule tab, match page, public page). The league NotFound view has no retry on purpose.
- Acceptance: criteria 1 and 3 are ticked on unit and widget tests. Criterion 2 is left unticked (see iteration 2).
- Not covered by a test: `SupabaseConnectivityProbe` (it builds its own `http.Client`, so no client can be injected; a test would need a loopback stub server or an injectable client) and the wiring of `provider.report` in each Supabase service (covered by the existing service tests through the mapper, not for the hook itself).
- Roadmap row left at Draft; the status flips when the PR is merged.

Iteration 2 (verifier findings, not committed). Supersedes the iteration 1 probe schedule and the 2 s probe:
- Schedule (`ConnectivityController`): online, one probe every 20 s. A failed periodic probe goes offline only after 2 failures in a row (retried after 3 s). Offline, one probe every 3 s, and one success clears the banner at once. A probe that gets no answer within 5 s is a failure.
- Failed request as a trigger: `SupabaseProvider.report` calls `onNetworkFailure` for every Network error (bootstrap wires `ConnectivityController.onNetworkFailure`). That probes at once, and one failed probe is enough to show the banner. `check()` and `resume()` behave the same way.
- One probe at a time: a call while a probe is unfinished returns that probe. The guard covers the whole request, not only the controller's wait.
- Probe request (`SupabaseConnectivityProbe`): no longer a PostgREST table read through the Supabase client, because `TimedHttpClient` waits 15 s and cannot cancel one request. The probe sends one GET to `<url>/rest/v1/` with its own `http.Client`, closed when the probe ends, so the request is aborted at 5 s. The constructor takes `supabaseUrl` and `anonKey` (bootstrap passes the config values), since the Supabase client does not expose them. Any HTTP answer counts as online.
- Lifecycle: `ConnectivityFrame` (in `components/offline_banner.dart`, not in `app.dart`) observes the app lifecycle. Anything but `resumed` calls `pause()`, which cancels every timer. `resumed` calls `resume()`, which probes at once. Flutter web reports a hidden tab as `hidden`; that is not checked in a browser yet.
- Update password: `setNewPassword` and `changePassword` report with `endsSession: false` (`SupabaseProvider.report(error, {endsSession})`). An Unauthenticated answer from the update returns to the form, which shows `linkExpired`, and does not sign out the recovery session. Covered by `supabase_auth_service_test.dart` and `supabase_provider_test.dart`. Iteration 1 is therefore no longer exact: `setNewPassword` Unauthenticated does NOT end the session.
- Banner inset: `ConnectivityFrame` removes the navigator's top padding while offline, because the banner's SafeArea already covers the status bar. Test: `components/offline_banner_test.dart`.
- l10n: `@offlineBanner` moved after `@errorNetwork` in `app_en.arb` and its description corrected. `app_pl.arb` has no metadata for `errorNetwork`, so its order is unchanged. `flutter gen-l10n` run.
- Timeouts: `TimedHttpClient` doc now says that only the wait for response headers is bounded. A body that stalls after the headers is not cut off, and the inner request is not cancelled on timeout. Known limit, not fixed: criterion 3 holds for the headers only.
- Tests changed: `connectivity_controller_test.dart` renamed `interval` to `onlineInterval` and `offlineInterval`, and gained tests for threshold, pause/resume, failed-request trigger and no overlapping probes. `reconnect_refetch_test.dart` and the banner tests are unchanged: `check()` decides on one failure, so they still hold.
- Acceptance criterion 2 stays unticked, and it cannot be guaranteed by this design. Worst cases: a request that hangs is reported only after the 15 s header timeout, then the probe needs up to 5 s. With no request in flight the periodic path needs up to about 28 s (20 s, 3 s retry, 5 s probe timeout). Only a fast-failing connection (refused, DNS) shows the banner within 5 s of a loss.
- Cost: online, one probe every 20 s per open tab (about 4,300 a day). Offline, one every 3 s until restored (about 28,800 a day per tab). No probe runs while the tab or app is not resumed.
- Not covered by a test: `SupabaseConnectivityProbe` (it builds its own `http.Client`, so no client can be injected; a test would need a loopback stub server or an injectable client) and the real web lifecycle.

## Open questions

None.

## Done when

- [ ] Acceptance criteria above all checked
- [ ] `flutter analyze` clean and `flutter test` green
- [ ] New strings present in both ARB files, `flutter gen-l10n` run, no hardcoded user-facing strings
- [ ] Relevant micro maps (`lib/**/AGENTS.md`) and `CLAUDE.md` updated if files/ownership changed
- [ ] Roadmap row status updated in `specification/roadmap.md`
- [ ] One PR for this spec only
