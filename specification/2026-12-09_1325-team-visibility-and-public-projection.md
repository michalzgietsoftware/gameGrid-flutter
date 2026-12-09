# S95 Team visibility, seen state and the public team projection

**Status:** Draft | **Release:** v0.10.0 Teams & managers | **ID:** S95

**Depends on:** `2026-12-09_1315-team-roster-schema.md`, `2026-12-09_1320-team-search-and-league-links.md`

## TLDR

Backend. Effective visibility of a team page: the owner's stored default `is_public` OR a link to an ongoing (PLANNED or STARTED), public, non-archived league (S90 D7). When the last such league ends, the default applies again; nothing is copied, the value is computed on read. A manager sees a one-time notice when the effective state differs from what they last acknowledged (`team_managers.acknowledged_public`, server-side, per manager). Public readers never touch the tables: `get_public_team(id)` returns a minimised JSON (team fields, the leagues it plays in, roster: number and position only unless the person consented (D4)), or null when the team is not visible to the caller. Design record S90 sections 6 and 8.

## Goal

Correct, testable visibility rules and a public read path that cannot leak non-consented personal data.

## Non-goals

- No UI (S102), no photos (S103 extends the projection).
- No email or push notification of visibility changes (page notice only).

## Legacy behaviour reference

NEW. Mirrors the league visibility rule (`leagues.is_public`, S87) for teams.

## Files to create / change

| Path | Action | Purpose |
|---|---|---|
| `supabase/migrations/<ts>_team_visibility.sql` | create | functions below, `team_profiles` update guard |
| `supabase/tests/team_visibility.test.sql` | create | pgTAP |
| `supabase/CLAUDE.md` | change | file map |

## Design notes

- `team_profile_is_public(p_team uuid) returns boolean`, `stable`, `security definer`, `set search_path = ''`: `is_public or exists (select 1 from teams t join leagues l on l.id = t.league_id where t.team_profile_id = p_team and l.is_public and l.status in ('PLANNED','STARTED') and l.archived_at is null)`.
- `team_profile_forced_by(p_team)` returns the names and ids of the public leagues that force visibility (for the disabled toggle reason).
- `my_team_visibility(p_team)` (manager only) returns `{effective, manual, forced_by: [...], acknowledged}`; the notice is shown when `effective <> acknowledged`.
- `acknowledge_team_visibility(p_team)` (manager only) sets the caller's `acknowledged_public = team_profile_is_public(p_team)`.
- `get_public_team(p_team uuid) returns jsonb`, granted to `anon` and `authenticated`. Returns null unless `team_profile_is_public(p_team)` OR the caller manages the team OR the caller has `has_league_role(league, '{owner,admin,viewer}')` on a league the team is linked to. Shape:

```json
{
  "id": "...", "name": "...", "city": "...", "description": "...", "logo_url": "...",
  "leagues": [{"id": "...", "name": "...", "season_name": "...", "team_id": "<entry id>"}],
  "players": [{"display_name": "...", "jersey_number": 7, "position": "setter",
               "roles": ["player","captain"], "height_cm": null}],
  "staff":   [{"display_name": "...", "roles": ["head_coach"]}]
}
```

- `leagues` lists only public leagues for anon; for league members also their private league.
- `display_name` (D4, D5): consent and not `team_person_is_minor`: `alias` if set else `first_name || ' ' || last_name`; otherwise null (players show number and position only; staff show roles only). `height_cm` only with consent and not a minor. Gender, birth year, the minor flag, consent fields and person ids are never returned.
- Players sorted by jersey number, staff by role order of the enum then display name.

## Service API

None in this spec (S96 / S102).

## Controller API

None in this spec.

## l10n keys

None (no UI).

## Acceptance criteria

- [ ] Visibility cases (S90 section 6), each a pgTAP test:
  - default private, no link: anon gets null; manager gets the projection;
  - link to a public PLANNED league: public; same league STARTED: public; pending or declined requests do not count;
  - league FINISHED: back to the default (private);
  - league FINISHED while a second linked public league is STARTED: still public; after the second one finishes: private;
  - league made private, archived, entry unlinked, entry deleted: back to the default;
  - default public with no league: public;
  - default changed to public while forced, then the force ends: public; changed to private while forced, then the force ends: private;
  - a private (non-public) STARTED league never forces.
- [ ] `my_team_visibility.effective <> acknowledged` after a forced change; after `acknowledge_team_visibility` they are equal; another manager of the same team still sees the notice.
- [ ] A minor (checkbox, or age at or below the threshold) never has a name or height, even with consent; a non-consented adult has `display_name` null (number and position only); with consent, alias wins over the full name.
- [ ] No key outside the documented shape appears (pgTAP compares the key set).
- [ ] Anon still cannot select `team_profiles` or `team_people` directly.

## Tests to write

- `supabase/tests/team_visibility.test.sql`: every visibility transition, notice state, projection rules per field

## Open questions

None. Decided 2026-12-09 (S90 D4, D5, D7).

## Done when

- [ ] Acceptance criteria above all checked
- [ ] `supabase db reset`, `supabase db lint`, `supabase test db` green
- [ ] No new user-facing strings
- [ ] `supabase/CLAUDE.md` updated
- [ ] Roadmap row status updated in `specification/roadmap.md`
- [ ] One PR for this spec only
