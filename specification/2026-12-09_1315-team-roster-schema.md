# S93 Team roster and staff: schema, constraints and RLS

**Status:** Draft | **Release:** v0.8.1 Teams core | **ID:** S93

**Depends on:** `2026-12-09_1310-team-profiles-and-managers-schema.md`

## TLDR

Backend. Table `team_people` holds the roster and staff of a team profile: first and last name, alias, height, gender, optional birth year (age), minor flag, public-display consent fields, and an array of predefined volleyball roles (`team_role[]`). The `player` role requires a jersey number and a position; numbers are unique within a team; one captain per team, who must be a player. All rules are database constraints, not only UI checks. Managers read and write; nobody else reads the table (public reads go through S95). Design record S90 sections 7 and 8.

## Goal

A validated roster with multi-role members and the minimum personal data, protected by RLS.

## Non-goals

- No photos (S103; `photo_path` column is added there).
- No public projection (S95), no UI (S97).
- No full date of birth, contact data or licence numbers (data minimisation, S90 section 8). Age is stored as a birth year (S90 D5).

## Legacy behaviour reference

NEW. Backlog "Team roster (players with name and number)".

## Files to create / change

| Path | Action | Purpose |
|---|---|---|
| `supabase/migrations/<ts>_team_people.sql` | create | enums, table, constraints, indexes, RLS, triggers (see Design notes) |
| `supabase/tests/team_people.test.sql` | create | pgTAP |
| `supabase/CLAUDE.md` | change | file map |
| `agent_docs/error-codes.md` | change | constraint names to `ConflictKind` |

## Design notes

```
create type team_role as enum ('player','captain','head_coach','assistant_coach','statistician',
  'physiotherapist','doctor','team_manager','board_member','president');
create type volleyball_position as enum ('setter','outside_hitter','opposite','middle_blocker',
  'libero','defensive_specialist');
create type person_gender as enum ('female','male','other');

team_people(
  id uuid pk default gen_random_uuid(),
  team_profile_id uuid not null references team_profiles(id) on delete cascade,
  first_name text not null check (char_length(btrim(first_name)) between 1 and 60),
  last_name  text not null check (char_length(btrim(last_name)) between 1 and 80),
  alias      text null check (alias is null or char_length(btrim(alias)) between 1 and 40),
  height_cm  smallint null check (height_cm is null or height_cm between 100 and 250),
  gender     person_gender null,
  birth_year smallint null check (birth_year is null or birth_year between 1900 and 2100),
  is_minor   boolean not null default false,                -- checkbox, always honoured (D5)
  roles      team_role[] not null,
  jersey_number smallint null check (jersey_number is null or jersey_number between 0 and 99),
  position   volleyball_position null,
  public_consent_at timestamptz null,
  public_consent_by uuid null references auth.users(id) on delete set null,
  consent_text_version text null,
  created_at, updated_at timestamptz not null default now(),
  constraint team_people_roles_not_empty check (cardinality(roles) >= 1),
  constraint team_people_roles_distinct check (team_roles_distinct(roles)),
  constraint team_people_player_fields check (
    ('player' = any(roles)) = (jersey_number is not null and position is not null)
    and (jersey_number is null) = (position is null)),
  constraint team_people_captain_is_player check (not ('captain' = any(roles)) or 'player' = any(roles)),
  constraint team_people_consent_fields check (
    (public_consent_at is null) = (consent_text_version is null))
)
create unique index team_people_jersey_unique on team_people(team_profile_id, jersey_number)
  where jersey_number is not null;
create unique index team_people_one_captain on team_people(team_profile_id)
  where 'captain' = any(roles);
```

- `team_person_is_minor(p team_people) returns boolean`, `stable`: `p.is_minor or (p.birth_year is not null and extract(year from now())::int - p.birth_year <= app_config_int('minor_age_threshold', 15))` (S90 D5; with only a year, a person who may still be below the threshold counts as a minor). Used by S95 and S103; no stored copy (time and the threshold change).
- `team_roles_distinct(team_role[])`: `immutable` SQL function (`cardinality(r) = cardinality(array(select distinct unnest(r)))`).
- `before insert or update` trigger: when `public_consent_at` changes from null, sets `public_consent_by = auth.uid()` (the client cannot attest for someone else).
- RLS: select, insert, update, delete only for `is_team_manager(team_profile_id)`; `team_profile_id` cannot change on update (trigger raises).
- Roster size cap: 40 people per team (trigger raises `team_roster_full`), against abuse.
- Erasure: `delete` is a hard delete; no soft delete, no history table (S90 section 8).

## Service API

None in this spec (S96).

## Controller API

None in this spec.

## l10n keys

None (no UI).

## Acceptance criteria

- [ ] Insert with `player` and no number or no position fails `team_people_player_fields`; a number without `player` fails too.
- [ ] Same number twice in one team fails `team_people_jersey_unique`; the same number in two teams is allowed.
- [ ] A second captain fails `team_people_one_captain`; a captain without `player` fails.
- [ ] Empty roles and duplicated roles fail.
- [ ] A person with `{board_member, statistician, player}` and number + position is accepted (multi-role).
- [ ] `public_consent_by` is always the caller, whatever the client sends.
- [ ] Anon, stranger and league owners read nothing; managers of another team read nothing; deleting the team profile deletes its people.
- [ ] The 41st person is refused.
- [ ] `team_person_is_minor`: checkbox true = minor at any age; birth year giving age 15 with threshold 15 = minor; age 16 = not minor; threshold changed to 18 in `app_config` changes the result without a migration; no birth year and no checkbox = not minor.

## Tests to write

- `supabase/tests/team_people.test.sql`: every constraint, RLS matrix, consent trigger, cascade, cap

## Open questions

- Jersey range 0-99 (amateur leagues often use 0 and 00 is not stored). Default 0-99; "00" is not supported.
- Role list: S90 section 7 (`president` and `board_member` both kept; owner may trim). Default: as listed.

## Done when

- [ ] Acceptance criteria above all checked
- [ ] `supabase db reset`, `supabase db lint`, `supabase test db` green
- [ ] No new user-facing strings
- [ ] `supabase/CLAUDE.md` and `agent_docs/error-codes.md` updated
- [ ] Roadmap row status updated in `specification/roadmap.md`
- [ ] One PR for this spec only

## Notes from S91 (2026-12-16)

- The minor-age trigger and any helper that reads `app_config` (for example `app_config_int('minor_age_threshold', 15)`) must be `security definer` with `set search_path = ''`. `app_config_int` is executable by `service_role` only, and a security definer function runs as its owner, so the trigger needs no EXECUTE for `authenticated`. A security invoker trigger would fail for API roles.
