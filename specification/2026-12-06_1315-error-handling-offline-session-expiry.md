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

- [ ] `Unauthenticated` from any service signs out and shows the login page with 'Your session has expired'.
- [ ] Offline banner appears within 5 s of connectivity loss and disappears when restored; lists refetch on reconnect.
- [ ] Every controller exposes retry; no screen can stay in `loading` for more than the request timeout (15 s) without an error state.

## Tests to write

- `test/controllers/connectivity_controller_test.dart`: state changes
- `test/controllers/unauthenticated_handling_test.dart`: expiry path

## Open questions

None.

## Done when

- [ ] Acceptance criteria above all checked
- [ ] `flutter analyze` clean and `flutter test` green
- [ ] New strings present in both ARB files, `flutter gen-l10n` run, no hardcoded user-facing strings
- [ ] Relevant micro maps (`lib/**/AGENTS.md`) and `CLAUDE.md` updated if files/ownership changed
- [ ] Roadmap row status updated in `specification/roadmap.md`
- [ ] One PR for this spec only
