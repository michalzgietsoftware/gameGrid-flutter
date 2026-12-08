# S42 Public match detail service and anonymous access

**Status:** Done | **Release:** v0.6.0 Public pages | **ID:** S42

**Depends on:** `2026-12-06_1140-match-model-and-schedule-list.md`, `2026-12-06_0950-route-guard-and-redirects.md`

## TLDR

`MatchService.getDetail(matchId)` returning the match with teams and league info (`id, name, season_name, user_id, is_public`) for signed-in and anonymous callers, plus the pure `MatchVisibility` rule (public league or owner, otherwise not found). RLS already limits anonymous reads to public leagues; the explicit check is the second layer, as in the old page.

## Goal

Data layer and rule for the public match page.

## Non-goals

- No UI (S43), no QR (S44).

## Legacy behaviour reference

See [`docs/legacy/behaviour-inventory.md`](../docs/legacy/behaviour-inventory.md) (search the ids below).

- SCR-MATCH (data and visibility), API-MATCH-GET, DB-RLS visibility matrix, e2e `public-league-rls.spec.ts`, `reference-code/services/matches.service.ts#getMatchById`.

## Files to create / change

| Path | Action | Purpose |
|---|---|---|
| `lib/models/match_detail.dart` | create | `MatchDetail {Match match, LeagueInfo league}`, `LeagueInfo {id,name,seasonName,ownerId,isPublic}` |
| `lib/domain/match_visibility.dart` | create | `bool canView(LeagueInfo l, String? viewerId)`, `bool isOwner(...)` |
| `lib/services/match_service.dart` | change | `getDetail` |
| `lib/services/supabase/supabase_match_service.dart` | change | single select with embedded league |

## Service API

```dart
Future<Result<MatchDetail>> getDetail(String matchId);
```

## Controller API

None in this spec.

## l10n keys

None new (reuse existing keys; no hardcoded strings).

## Acceptance criteria

- [x] Works with the anonymous Supabase session (no auth required).
- [x] Private league + non-owner (including anonymous) -> `NotFound` (never `Forbidden`), so existence is not revealed.
- [x] Unknown id -> `NotFound`.
- [x] `isOwner` compares `league.user_id` with the current user id.

## Tests to write

- `test/domain/match_visibility_test.dart`: public/private x owner/other/anon
- `test/services/supabase_match_detail_test.dart`: mapping, not found

## Open questions

- Q-06/Q-12: depends on RLS; S49 proves it against a real database.

## Done when

- [x] Acceptance criteria above all checked
- [x] `flutter analyze` clean and `flutter test` green
- [x] New strings present in both ARB files, `flutter gen-l10n` run, no hardcoded user-facing strings (no new strings)
- [x] Relevant micro maps (`lib/**/AGENTS.md`) and `CLAUDE.md` updated if files/ownership changed
- [x] Roadmap row status updated in `specification/roadmap.md`
- [ ] One PR for this spec only

## Backtrack

Recorded during implementation (S42, round 1):

- Constructor: `SupabaseMatchService({required provider, currentUserId})` takes an optional `String? Function()? currentUserId` (same shape as `SupabaseLeagueService`), wired in `lib/app_bootstrap.dart` to `auth.currentUser?.id`. Without it the viewer is signed out. Existing call sites that pass only `provider` keep compiling.
- Extra model constructor: `MatchDetail.fromJson` (reads the match columns and the nested `league` object) and `LeagueInfo.fromJson`. No `toJson`: nothing writes these objects.
- Extra rule in `getDetail`: an embedded `league` that is null (the leagues RLS hid it from the caller) is NotFound, before the visibility check. RLS already hides private matches from non-owners (the `leagues` subquery in `matches_select` runs under the caller's RLS), so this null check and `canView` are defence in depth, not the primary guard.
- Fake: `FakeMatchService.detailResult` (one canned `Result<MatchDetail>` for every `getDetail` call; default NotFound), no per-id lookup, since the fake has no league data.
- Files beyond the table: `test/controllers/schedule_list_controller_test.dart` (its inline `MatchService` stub needs the new `getDetail` to compile) and `lib/app_bootstrap.dart` (wiring of `currentUserId`).
- Tests: the two listed files, plus the existing service tests unchanged.
