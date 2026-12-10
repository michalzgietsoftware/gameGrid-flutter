# S105 Favourite referees per league and referee search

**Status:** Draft | **Release:** v0.9.0 Referee integration | **ID:** S105

**Depends on:** `2026-12-06_1410-match-referee-assignment-schema.md`

## TLDR

Backend + service (owner requirement A, 2026-12-09). League owners and admins keep a list of favourite referees per league; the picker (S64) shows them first. Table `league_favourite_referees(league_id, referee_user_id, added_by, added_at)` and the search RPC `search_referees(p_league_id, p_query)` that returns favourites first, then users with the `referee` role (S63) matching the name prefix, or exactly matching an email. Minimal fields: id, display name, avatar, favourite flag.

## Goal

Fast, private-by-default referee picking.

## Non-goals

- No UI (S64). No availability (Backlog).

## Legacy behaviour reference

NEW.

## Design notes

- Table: primary key `(league_id, referee_user_id)`, FKs cascade; RLS select/insert/delete for `has_league_role(league_id, '{owner,admin}')`; insert requires `has_capability(referee_user_id, 'referee')` (trigger raises `not_a_referee`).
- When a user drops the referee role, their favourite rows stay but are hidden from the RPC (they reappear if the role comes back).
- `search_referees(p_league_id uuid, p_query text default '')` (`security definer`, owner/admin of the league only): empty query returns the favourites; otherwise favourites plus referees whose `profiles.full_name` matches `ilike p_query || '%'` (3+ characters) or whose email equals `lower(p_query)` exactly. Returns `(user_id, display_name, avatar_url, is_favourite)`, max 20, favourites first then name. Emails are never returned (an exact email match only proves the typed address).
- Referees opted in to be found (S63 self-declaration), which is the privacy basis for listing them.

## Files to create / change

| Path | Action | Purpose |
|---|---|---|
| `supabase/migrations/<ts>_league_favourite_referees.sql` | create | table, RLS, trigger, RPC |
| `supabase/tests/league_favourite_referees.test.sql` | create | pgTAP |
| `lib/services/favourite_referee_service.dart` (+ Supabase implementation, fake) | create | `search`, `add`, `remove` |
| `lib/models/referee_candidate.dart` | create | model |
| `supabase/CLAUDE.md`, `lib/services/CLAUDE.md` | change | maps |

## Service API

```dart
abstract class FavouriteRefereeService {
  Future<Result<List<RefereeCandidate>>> search(String leagueId, {String query = ''});
  Future<Result<void>> add(String leagueId, String refereeUserId);
  Future<Result<void>> remove(String leagueId, String refereeUserId);
}
```

## Controller API

None (S64 uses the service).

## l10n keys

None (S64 owns the keys).

## Acceptance criteria

- [ ] Viewers and strangers cannot read or change favourites; owner and admin can.
- [ ] A user without the referee role cannot be added; a favourite who drops the role is not returned.
- [ ] Search: favourites first; name prefix needs 3+ characters; exact email match works; no email in the result.
- [ ] Execute denied to anon.

## Tests to write

- `supabase/tests/league_favourite_referees.test.sql`
- `test/services/supabase/supabase_favourite_referee_service_test.dart`

## Open questions

None.

## Done when

- [ ] Acceptance criteria above all checked
- [ ] `supabase test db` and `flutter test` green
- [ ] No new user-facing strings
- [ ] Relevant `CLAUDE.md` maps updated
- [ ] Roadmap row status updated in `specification/roadmap.md`
- [ ] One PR for this spec only
