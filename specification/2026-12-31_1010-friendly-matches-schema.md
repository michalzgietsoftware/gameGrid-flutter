# S186 Friendly matches: schema, invitation and access

**Status:** Draft | **Release:** v0.11.0 Team management | **ID:** S186

**Depends on:** `2026-12-31_0900-team-management-design-record.md`, `2026-12-31_0955-match-squad-schema.md`, `2026-12-31_0910-team-plan-flag-and-seats.md`, `2026-12-29_1127-match-rules-schema-and-contract.md`, `2026-12-29_1125-tournament-schema-and-rls.md`, `2026-12-09_1320-team-search-and-league-links.md`

## TLDR

Backend. A manager of a team organises a friendly match and invites another team (S172 T29, section 7.6). A friendly needs a squad, statistics, match rules and, later, a referee, all of which are keyed by a league and its entries today. The recommended model keeps that: a friendly is a hidden competition of the new format `friendly` with two entries and one match, created only through an RPC. The invitation of the opponent is the existing link request. Organising a friendly is a paid part; being invited is free.

## Goal

Friendly matches that reuse squads, statistics and match rules without a second code path.

## Non-goals

- No UI (S187). No referee assignment for a friendly in v0.11.0. No public page.
- No series, no tournament of friendlies, no standings.

## Legacy behaviour reference

NEW.

## Design notes

**Blocker: contact the VolleyRef session before any code.** This spec changes what VolleyRef receives or sends. The agent that implements or orchestrates it must follow S172 section 7.7: send the contract part of this spec to the Claude session working in the VolleyRef repository, wait for its written answer, and record the answer in this spec under `## VolleyRef coordination`. Without a running VolleyRef session or without an answer the work stops and goes back to the owner.

**Model options**

| Option | Verdict |
|---|---|
| A separate `friendly_matches` table | Rejected: squads (S183), statistics (S110), reports (S180), match rules (S158) and the VolleyRef RPCs would each need a second path. |
| `matches` rows without a league | Rejected: `league_id` is required, immutable for API roles and the base of every RLS policy on matches. |
| **A competition of format `friendly`** | Recommended: one new value of `competition_format` (S150); everything keyed by match and entry works as it is. The cost is that every league list must leave friendlies out. |

**Rules of a friendly competition**

- Created only by `create_friendly`; the direct insert into `leagues` refuses the format. The account role `organizer` (decision 0023) is not needed: the caller must be a manager of the organising team.
- Exactly two entries and one match. Schedule generation, start conditions (S132, minimum of 4 teams), the status cron, standings, tournaments and playoffs skip the format. It is never public (`is_public` false, change refused) and never appears in league lists, search, the public league page or the admin dashboards of leagues.
- The organiser's account is the league owner of the hidden competition, so the existing checks (`has_league_role`) allow squad, rules and result. No members can be added.
- The home entry is linked to the organising team at once. The away entry is either linked through a link request to the invited team (S94: accept or decline by its managers, shown in the notifications section), or has only a typed name.
- `friendly_details(match_id primary key references matches on delete cascade, place text null (max 120), organiser_team_profile_id, created_by)`.

| RPC | Caller | Effect |
|---|---|---|
| `create_friendly(p_team_profile_id uuid, p_opponent_team_profile_id uuid, p_opponent_name text, p_scheduled_at timestamptz, p_place text, p_rules jsonb)` | manager of the team | creates competition, entries, match, rules (S158) and the link request; exactly one of the two opponent arguments |
| `update_friendly(p_match_id, p_scheduled_at, p_place, p_rules)` | manager of the organising team | while SCHEDULED |
| `cancel_friendly(p_match_id)` | manager of the organising team | deletes the competition while the match is SCHEDULED |
| `my_friendlies(p_team_profile_id uuid)` | manager or member of the team | friendlies where the team is home or away, with the invitation state |
| `submit_friendly_result(p_match_id, p_sets jsonb)` | manager of the organising team | optional; uses the result rules of S69 |

- Declining the request keeps the friendly with the typed name of the invited team and no link.
- Statistics: statisticians of either linked team use the existing RPCs with the match id. Squads: S183 unchanged (the organiser is the league owner; a manager of each team sets the own squad).
- Paid: `create_friendly` and `update_friendly` call `require_team_feature(team, 'friendlies')`.
- A cap of open friendlies per team from `app_config` (`max_open_friendlies_per_team`, 20).
- Errors: `not_team_manager` (42501); `match_not_found` (P0002); `invalid_friendly` (22023); `friendly_limit_reached`, `friendly_not_editable`, `plan_required` (P0001).

**First step of the implementation:** list every query and policy that reads `leagues` and add the exclusion with a pgTAP check per place. If the list shows the exclusion is not safe, the spec goes back to the owner with option A.

## Files to create / change

Paths use the layout of today. If the regrouping of the app code by context (S172 T30) has landed, the files go to the matching context folder.

| Path | Action | Purpose |
|---|---|---|
| `supabase/migrations/<ts>_friendly_format_value.sql` | create | the enum value (own migration, as for the account role values) |
| `supabase/migrations/<ts>_friendly_matches.sql` | create | guards, `friendly_details`, RPCs, exclusions |
| `supabase/tests/friendly_matches.test.sql` | create | pgTAP |
| `supabase/tests/` (league lists, public pages, lifecycle, standings) | change | a friendly is left out |
| `docs/referee-app-contract.md` | change | a friendly match in `my_synced_teams` matches, statistics for a friendly |
| `supabase/CLAUDE.md`, `agent_docs/supabase-rls-rbac.md`, `agent_docs/error-codes.md` | change | file map, rules, identifiers |

## Service API

None in this spec (S187).

## Controller API

None in this spec.

## l10n keys

None (no UI).

## Acceptance criteria

- [ ] VolleyRef coordination done and recorded in `## VolleyRef coordination` before the first commit (blocker, S172 section 7.7).
- [ ] A manager creates a friendly against a team profile and against a typed name; a user who manages no team cannot.
- [ ] The invited team's managers accept or decline through the link request; a decline keeps the friendly without a link.
- [ ] A friendly never appears in `my leagues`, public league reads, team search results of leagues, standings or the status cron (one pgTAP check per place).
- [ ] The format cannot be created by a direct insert, cannot be made public, cannot get a third entry, a second match or a member.
- [ ] Squads (S183) and statistics (S110) work for a friendly with the existing RPCs.
- [ ] With the flag on and no plan, `create_friendly` raises `plan_required`; the invited team can still accept.
- [ ] S172 measures: `place` is the only free text; it is about the match, not a person, so M1 does not apply.

## Tests to write

- `supabase/tests/friendly_matches.test.sql`

## Open questions

1. The model: default, the hidden competition of format `friendly` described above; the owner confirms before implementation.
2. The defaults of S172 section 7.6: typed opponent name allowed, no referee, optional result by the organiser, never public, paid for the organiser.
3. May the invited team's manager also enter the result? Default: no, only the organiser.

## VolleyRef coordination

Not done yet. The implementing agent fills this in before any code: date, VolleyRef session, branches it read, what it confirmed or asked to change, and the id and file of the VolleyRef-side spec.

## Done when

- [ ] Acceptance criteria above all checked
- [ ] `supabase db reset`, `supabase db lint`, `supabase test db` green
- [ ] No new user-facing strings
- [ ] `supabase/CLAUDE.md` and the agent docs updated
- [ ] Roadmap row status updated in `specification/roadmap.md`
- [ ] One PR for this spec only
