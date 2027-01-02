# S179 VolleyRef contract: team sync and event teams for referees

**Status:** Draft | **Release:** v0.11.0 Team management | **ID:** S179

**Depends on:** `2026-12-31_0900-team-management-design-record.md`, `2026-12-31_0905-team-member-links.md`, `2026-12-31_0910-team-plan-flag-and-seats.md`, `2026-12-29_1125-tournament-schema-and-rls.md`, `2026-12-09_1425-referee-app-contract-v3.md`

## TLDR

Backend and contract. VolleyRef gets two read RPCs (S172 sections 7.1, 7.2 and 7.4). `my_synced_teams` returns the teams where the signed-in user is manager, staff or player, with roster and staff. `my_event_teams` returns, for a referee with a confirmed assignment, the teams of the event with match-sheet fields only, and the date after which the device deletes them. Both return a full snapshot. The contract document gains the roster, which it lists as out of scope today. Both RPCs are free parts.

## Goal

VolleyRef shows the user's teams after sign-in and gives a referee the rosters of the assigned matches, without storing more than the match sheet needs.

## Non-goals

- No VolleyRef code (specs in the VolleyRef repository, S172 section 7.4).
- No notes in VolleyRef (T16). No write from the device to a team.
- No match squad yet (S183 adds it to both answers).

## Legacy behaviour reference

NEW. Contract conventions: `docs/referee-app-contract.md` section 2 (identifier in `message`, 42501 for rights, additive changes).

## Design notes

**Blocker: contact the VolleyRef session before any code.** This spec changes what VolleyRef receives or sends. The agent that implements or orchestrates it must follow S172 section 7.7: send the contract part of this spec to the Claude session working in the VolleyRef repository, wait for its written answer, and record the answer in this spec under `## VolleyRef coordination`. Without a running VolleyRef session or without an answer the work stops and goes back to the owner.

**`my_synced_teams()` returns jsonb**

```json
{"format_version": 1, "server_time": "...", "teams": [{
  "team_id": "<team profile id>", "name": "...", "short_name": null,
  "primary_color": null, "secondary_color": null, "logo_url": "...", "updated_at": "...",
  "my_access": "manager|staff|player", "entitled": true,
  "players": [{"player_id": "<team_people.id>", "name": "...", "jersey_number": 7, "position": "setter", "is_me": false}],
  "staff": [{"member_id": "<team_people.id>", "name": "...", "roles": ["assistant_coach"]}]
}]}
```

- Teams: every team where `team_access_level` is not null.
- `name` of a person: the alias when set, otherwise first and last name.
- `short_name` and the colours do not exist on `team_profiles`; they are sent as null in v0.11.0, so VolleyRef can rely on the keys.
- `position`: `setter`, `outside_hitter`, `middle_blocker`, `opposite`, `libero` or null; `defensive_specialist` is sent as null until VolleyRef supports it. `jersey_number` 0 to 99 or null (open question 1).
- `entitled`: `team_has_feature(team, 'notes')`. Never an error for a team without a plan.
- `updated_at`: the latest change of the profile or of any of its people.
- Error: `not_authenticated` only.

**`my_event_teams()` returns jsonb**

```json
{"format_version": 1, "server_time": "...", "events": [{
  "event_id": "<league id>", "kind": "league|tournament", "name": "...", "ends_at": "...", "purge_after": "...",
  "teams": [{"team_id": "<league entry id>", "team_profile_id": "...", "name": "...", "short_name": null,
    "players": [{"player_id": "...", "jersey_number": 7, "name": "...", "position": "setter", "is_captain": false}]}]
}]}
```

- Events: leagues and tournaments in which the caller has at least one referee assignment with the status `confirmed`, that are not archived, and for which `purge_after` has not passed.
- Teams (T21): for a league, the home and away entries of the caller's confirmed matches; for a one-day tournament (S150), every entry.
- `team_id` is the league entry id (`teams.id`), the same as `home.id` and `away.id` of the claim header and `p_team_id` of the statistics RPCs.
- Players: the entries with the role `player` of the linked team profile. An entry without a linked profile has an empty list. A minor has `name: null` (T19). No birth year, gender, height, photo, notes or account data.
- `ends_at`: `finished_at` when the league is FINISHED, otherwise the time of its last scheduled match; null when it has no match. `purge_after`: `ends_at` plus `event_teams_grace_days` (`app_config`, default 3); for a null `ends_at`, `server_time` plus 30 days.
- An event or team missing from the answer is deleted on the device. Revoking the assignment removes the event from the next answer.
- Error: `not_authenticated` only. A user without the referee role gets an empty list.

**Documents.** `docs/referee-app-contract.md`: new sections for both RPCs, the two kinds of team id, the changelog, and the "Teams and players roster" line removed from the out-of-scope list. `docs/referee-integration-guide.md`: flow and test plan. The error identifiers go to the VolleyRef session for its shared vectors file.

## Files to create / change

Paths use the layout of today. If the regrouping of the app code by context (S172 T30) has landed, the files go to the matching context folder.

| Path | Action | Purpose |
|---|---|---|
| `supabase/migrations/<ts>_volleyref_team_sync.sql` | create | both RPCs, `event_teams_grace_days` |
| `supabase/tests/volleyref_team_sync.test.sql` | create | pgTAP |
| `docs/referee-app-contract.md`, `docs/referee-integration-guide.md` | change | contract and guide |
| `supabase/demo_data.sql` | change | a linked player, a coach and a confirmed referee for the hand-off test |
| `supabase/CLAUDE.md`, `agent_docs/referee-app-handoff.md` | change | file map, test steps |

## Service API

None (the web app does not call these RPCs).

## Controller API

None.

## l10n keys

None (no UI).

## Acceptance criteria

- [ ] VolleyRef coordination done and recorded in `## VolleyRef coordination` before the first commit (blocker, S172 section 7.7).
- [ ] `my_synced_teams` returns exactly the teams where the caller is manager, staff or player, with `my_access` and `entitled`; a stranger and a user without teams get an empty list.
- [ ] The answer holds no birth year, gender, height, minor flag, consent field or account id of another person.
- [ ] `my_event_teams` returns a league only for a confirmed assignment (not pending, declined, expired or revoked), and for a league only the teams of the caller's matches; for a one-day tournament every team.
- [ ] A minor has no name in `my_event_teams`.
- [ ] `team_id` of an event team equals `home.id` or `away.id` of the claim header of the same match.
- [ ] `purge_after` follows `ends_at` and the grace value; after it the event is not returned.
- [ ] The contract document describes both RPCs and both kinds of team id.
- [ ] S172 measures: none applies.

## Tests to write

- `supabase/tests/volleyref_team_sync.test.sql`

## Open questions

1. The web allows the jersey number 0; VolleyRef treats 0 as "no number". Default: 0 is sent as 0 and the VolleyRef spec shows it as a number.
2. Names of minors on a referee's device: default none (T19), pending the lawyer (S182).

## VolleyRef coordination

Not done yet. The implementing agent fills this in before any code: date, VolleyRef session, branches it read, what it confirmed or asked to change, and the id and file of the VolleyRef-side spec.

## Done when

- [ ] Acceptance criteria above all checked
- [ ] `supabase db reset`, `supabase db lint`, `supabase test db` green
- [ ] No new user-facing strings
- [ ] `supabase/CLAUDE.md` and the agent docs updated
- [ ] Roadmap row status updated in `specification/roadmap.md`
- [ ] One PR for this spec only
