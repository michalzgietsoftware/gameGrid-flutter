# S42 Public match detail service and anonymous access

**Status:** Draft | **Release:** v0.6.0 Public pages | **ID:** S42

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

- [ ] Works with the anonymous Supabase session (no auth required).
- [ ] Private league + non-owner (including anonymous) -> `NotFound` (never `Forbidden`), so existence is not revealed.
- [ ] Unknown id -> `NotFound`.
- [ ] `isOwner` compares `league.user_id` with the current user id.

## Tests to write

- `test/domain/match_visibility_test.dart`: public/private x owner/other/anon
- `test/services/supabase_match_detail_test.dart`: mapping, not found

## Open questions

- Q-06/Q-12: depends on RLS; S49 proves it against a real database.

## Done when

- [ ] Acceptance criteria above all checked
- [ ] `flutter analyze` clean and `flutter test` green
- [ ] New strings present in both ARB files, `flutter gen-l10n` run, no hardcoded user-facing strings
- [ ] Relevant micro maps (`lib/**/AGENTS.md`) and `CLAUDE.md` updated if files/ownership changed
- [ ] Roadmap row status updated in `specification/roadmap.md`
- [ ] One PR for this spec only
