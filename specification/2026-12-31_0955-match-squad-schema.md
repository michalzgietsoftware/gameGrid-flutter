# S183 Match squad: schema and RPCs for the league admin and the team

**Status:** Draft | **Release:** v0.11.0 Team management | **ID:** S183

**Depends on:** `2026-12-31_0900-team-management-design-record.md`, `2026-12-31_0905-team-member-links.md`, `2026-12-31_0935-volleyref-team-sync-and-event-teams.md`

## TLDR

Backend and contract. A team may have up to 30 players, a match squad has up to 14 (FIVB). The squad of a team for a league match is chosen in the web app, by the league owner or admin on the match screen or by a manager of the linked team in the team panel, until the match starts (S172 T20, T28, section 7.5). VolleyRef receives it ready: both answers of S179 gain the squad. Match squads are a free part.

## Goal

One stored squad per team and match that the referee and the statistician receive without choosing players on the phone.

## Non-goals

- No UI (S184). No friendly matches (S186 reuses this spec).
- No starting six, no rotation, no substitutions (VolleyRef owns the match).

## Legacy behaviour reference

NEW.

## Design notes

**Blocker: contact the VolleyRef session before any code.** This spec changes what VolleyRef receives or sends. The agent that implements or orchestrates it must follow S172 section 7.7: send the contract part of this spec to the Claude session working in the VolleyRef repository, wait for its written answer, and record the answer in this spec under `## VolleyRef coordination`. Without a running VolleyRef session or without an answer the work stops and goes back to the owner.

**Table** `match_squad_members(match_id references matches on delete cascade, team_id references teams, person_id references team_people on delete cascade, primary key (match_id, person_id))`, RLS on, no policy (RPC only). `team_id` is the league entry.

**Rules** (enforced in `set_match_squad`):

- The entry is the home or away team of the match and is linked to a team profile.
- Every person belongs to that profile and has the role `player`.
- At most 14 people.
- The match is SCHEDULED and has not been started in VolleyRef (`start_match`); otherwise `squad_locked`.
- The call replaces the whole squad; an empty list removes it. Without a squad, readers get the whole roster.

| RPC | Caller | Returns |
|---|---|---|
| `set_match_squad(p_match_id uuid, p_team_id uuid, p_person_ids uuid[])` | league owner or admin, or a manager of the linked team profile | the stored squad |
| `get_match_squad(p_match_id uuid, p_team_id uuid)` | the callers above, a linked member of the team, the confirmed referee of the match, a statistician of the team | `{locked, candidates: [{person_id, name, jersey_number, position, selected}]}` |
| `list_team_upcoming_matches(p_team_profile_id uuid)` | manager or member of the team | SCHEDULED league matches of the team's entries: match id, entry id, league name, opponent, time, squad size |

- `get_match_squad` is the only way a league admin reads a linked team's players, and only name, number and position. A minor has no name for a caller who is not a manager or member of the team (T19).
- Deleting a roster entry removes it from squads (cascade).
- Errors: `not_authenticated`, `not_allowed` (42501); `match_not_found` (P0002); `invalid_squad` (22023: wrong entry, a person of another team or without the player role, more than 14); `team_not_linked`, `squad_locked` (P0001).

**VolleyRef (S179 answers, additive).**

- `my_event_teams`: each event gains `matches: [{match_id, home_team_id, away_team_id, home_squad, away_squad}]` for the caller's confirmed matches; a squad is a list of `player_id` or null.
- `my_synced_teams`: each team gains `matches: [{match_id, team_id, opponent_name, scheduled_at, squad}]` for its upcoming league matches.
- `docs/referee-app-contract.md` and the guide are updated; `format_version` stays 1 (additive).

## Files to create / change

Paths use the layout of today. If the regrouping of the app code by context (S172 T30) has landed, the files go to the matching context folder.

| Path | Action | Purpose |
|---|---|---|
| `supabase/migrations/<ts>_match_squads.sql` | create | table, RPCs, replaced `my_event_teams` and `my_synced_teams` |
| `supabase/tests/match_squads.test.sql` | create | pgTAP |
| `supabase/tests/volleyref_team_sync.test.sql` | change | squads in both answers |
| `docs/referee-app-contract.md`, `docs/referee-integration-guide.md` | change | squad fields |
| `supabase/CLAUDE.md`, `agent_docs/supabase-rls-rbac.md`, `agent_docs/error-codes.md` | change | file map, rules, identifiers |

## Service API

None in this spec (S184).

## Controller API

None in this spec.

## l10n keys

None (no UI).

## Acceptance criteria

- [ ] VolleyRef coordination done and recorded in `## VolleyRef coordination` before the first commit (blocker, S172 section 7.7).
- [ ] A league owner, a league admin and a manager of the linked team each set the squad; a viewer, a manager of the other team, a player, a stranger and anon cannot.
- [ ] 15 people, a person of another team, a staff-only entry and an unlinked entry are refused.
- [ ] After `start_match`, or for a FINISHED match, the squad cannot change.
- [ ] A league admin gets only name, number and position, and no name for a minor.
- [ ] Both VolleyRef answers carry the squad of the caller's matches, and null when none is set.
- [ ] Existing pgTAP files for matches and referee RPCs pass unchanged.
- [ ] S172 measures: none applies.

## Tests to write

- `supabase/tests/match_squads.test.sql`

## Open questions

1. T20 names the owner of the linked team. Default: owner and managers of the team profile (`is_team_manager`), as for every other team edit.
2. Are both writers equal? Default: yes, the last write wins. Who changed the squad last is not stored.

## VolleyRef coordination

Not done yet. The implementing agent fills this in before any code: date, VolleyRef session, branches it read, what it confirmed or asked to change, and the id and file of the VolleyRef-side spec.

## Done when

- [ ] Acceptance criteria above all checked
- [ ] `supabase db reset`, `supabase db lint`, `supabase test db` green
- [ ] No new user-facing strings
- [ ] `supabase/CLAUDE.md` and the agent docs updated
- [ ] Roadmap row status updated in `specification/roadmap.md`
- [ ] One PR for this spec only
