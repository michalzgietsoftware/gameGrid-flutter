# S87 League visibility: indicator and toggle

**Status:** Done | **Release:** v0.6.0 Public pages | **ID:** S87

**Depends on:** `2026-12-06_1240-public-league-page.md`

## TLDR

Show whether a league is public on the dashboard card and on the league page, and let the owner switch it (public / private) after creation. Today the flag can only be set in the create dialog and is not visible afterwards. Owner feedback 2026-12-08.

## Goal

The owner sees at a glance which leagues are public and can publish or hide a league without recreating it.

## Non-goals

- No schema or RLS change: `leagues_update` already allows the owner to update their rows (`supabase/migrations/20260101000200_rls.sql`).
- No share link or copy-URL button (Backlog).
- No role-based publishing by members (S54+).

## Files to create / change

| Path | Action | Purpose |
|---|---|---|
| `lib/services/league_service.dart` | change | add `Future<Result<League>> setPublic(String leagueId, bool isPublic)` |
| `lib/services/supabase/supabase_league_service.dart` | change | `update({'is_public': v}).eq('id', id).eq('user_id', currentUserId)` then `.select().single()`; no row (PGRST116) is `NotFound` |
| `test/fakes/fake_league_service.dart` | change | `setPublic` fake with call log and scripted result |
| `lib/controllers/league_visibility_controller.dart` | create | `setPublic(leagueId, value)`; busy ids; drops notifications after dispose (same shape as `LeagueActionsController`) |
| `lib/components/visibility_badge.dart` | create | small chip: public (globe icon) or private (lock icon) with text |
| `lib/pages/dashboard/league_card.dart` | change | show `VisibilityBadge` next to the status badge; a switch in the card footer (outside the InkWell) calls the controller |
| `lib/pages/dashboard/dashboard_page.dart` | change | own the controller, refresh the list after success, error snackbar on failure |
| `lib/pages/league/league_header.dart` | change | `VisibilityBadge` plus a `SwitchListTile`-style toggle for the owner |
| `lib/pages/league/league_detail_page.dart` | change | wire the toggle; update the loaded league without a full reload spinner |
| `lib/l10n/app_en.arb`, `lib/l10n/app_pl.arb` | change | keys below, then `flutter gen-l10n` |

## Service API

`Future<Result<League>> setPublic(String leagueId, bool isPublic)`: owner only (explicit `user_id` filter plus RLS). A league that is not the caller's, or does not exist, is `NotFound`. Returns the updated league.

## Controller API

`LeagueVisibilityController(LeagueService)`: `Future<Result<League>> setPublic(String leagueId, bool value)`, `Set<String> busyIds`. A second call for a busy id returns at once without a service call.

## l10n keys

| Key | EN | PL |
|---|---|---|
| `leagueVisibilityPublic` | Public | Publiczna |
| `leagueVisibilityPrivate` | Private | Prywatna |
| `leagueVisibilityToggleLabel` | Public league (visible to everyone) | Liga publiczna (widoczna dla wszystkich) |
| `leagueVisibilityToggleHint` | Anyone with the link can see standings, schedule and matches. | Każdy z linkiem zobaczy tabelę, terminarz i mecze. |
| `leagueVisibilityMadePublic` | League is now public. | Liga jest teraz publiczna. |
| `leagueVisibilityMadePrivate` | League is now private. | Liga jest teraz prywatna. |

## Acceptance criteria

- [ ] The dashboard card and the league page header show Public or Private for every league.
- [ ] The owner can flip the flag from both places; the badge and the switch update after success.
- [ ] While a request is in flight the switch is disabled; a failure shows an error snackbar and leaves the old value.
- [ ] Going private makes the public league and match pages answer NotFound for others (existing S42/S45 behaviour, covered by a service test).
- [ ] No hard-coded strings; both ARB files in sync.
- [ ] Layout does not overflow at 320 dp or text scale 2.

## Tests to write

- `test/services/supabase_league_set_public_test.dart` (loopback stub: request body, filters, NotFound)
- `test/controllers/league_visibility_controller_test.dart`
- `test/components/visibility_badge_test.dart`
- widget tests for the dashboard card and the league header (badge text, toggle calls the service, error path)

## Backtrack

- `lib/controllers/league_detail_controller.dart` (not in the file table): added `replaceLeague(League)` so the league page updates the loaded league after a visibility change without a reload (no loading state; no-op without a loaded league). Covered in `test/controllers/league_detail_controller_test.dart`.
- `lib/pages/dashboard/league_card.dart`: the switch is a `Switch` with its label text merged into one semantics node (`MergeSemantics`), shown in the footer Wrap next to the action buttons; the card takes `onVisibilityChanged` (null leaves the switch out) and `visibilityBusy`. The dashboard builds cards through one `_card` method, so `_CardGrid` takes a `cardFor` builder instead of `showLifecycle` and `actionsFor`.
- `lib/pages/league/league_header.dart`: the badge is always shown (public page too); the owner `SwitchListTile` is only added when `onVisibilityChanged` is given.
- `test/fakes/fake_league_service.dart`: `setPublic` also has `setPublicGate` (holds a request in flight), beyond the call log and error field.
- Going public confirms with `showConfirmDialog` and the existing `commonConfirm` label (no new key).
- Existing tests in `test/pages/dashboard/dashboard_page_test.dart` (three) and `test/pages/league/team_dialog_from_tab_test.dart` (two) now set a 800x1600 view at devicePixelRatio 1: the owner header and the card footers are taller, so the cards and the Edit or Delete buttons they use were below the fold of the default view.
- Extra widget tests live in `test/pages/dashboard/league_card_visibility_test.dart` and `test/pages/league/league_header_visibility_test.dart`; the error path for the league page is covered by the controller and the header tests, not by a full page test.

## Open questions

- Should going public ask for confirmation? Recommended default: yes for public (it exposes data), no for private.
