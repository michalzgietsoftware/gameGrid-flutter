# S93 Team roster and staff: schema, constraints and RLS

**Status:** Done | **Release:** v0.8.1 Teams core | **ID:** S93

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

- [x] Insert with `player` and no number or no position fails `team_people_player_fields`; a number without `player` fails too.
- [x] Same number twice in one team fails `team_people_jersey_unique`; the same number in two teams is allowed.
- [x] A second captain fails `team_people_one_captain`; a captain without `player` fails.
- [x] Empty roles and duplicated roles fail.
- [x] A person with `{board_member, statistician, player}` and number + position is accepted (multi-role).
- [x] `public_consent_by` is always the caller, whatever the client sends.
- [x] Anon, stranger and league owners read nothing; managers of another team read nothing; deleting the team profile deletes its people.
- [x] The 41st person is refused.
- [x] `team_person_is_minor`: checkbox true = minor at any age; birth year giving age 15 with threshold 15 = minor; age 16 = not minor; threshold changed to 18 in `app_config` changes the result without a migration; no birth year and no checkbox = not minor.

## Tests to write

- `supabase/tests/team_people.test.sql`: every constraint, RLS matrix, consent trigger, cascade, cap

## Open questions

- Jersey range 0-99 (amateur leagues often use 0 and 00 is not stored). Default 0-99; "00" is not supported.
- Role list: S90 section 7 (`president` and `board_member` both kept; owner may trim). Default: as listed.

## Done when

- [x] Acceptance criteria above all checked
- [x] `supabase db reset`, `supabase db lint`, `supabase test db` green
- [x] No new user-facing strings
- [x] `supabase/CLAUDE.md` and `agent_docs/error-codes.md` updated
- [x] Roadmap row status updated in `specification/roadmap.md`
- [ ] One PR for this spec only

## Notes from S91 (2026-12-16)

- The minor-age trigger and any helper that reads `app_config` (for example `app_config_int('minor_age_threshold', 15)`) must be `security definer` with `set search_path = ''`. `app_config_int` is executable by `service_role` only, and a security definer function runs as its owner, so the trigger needs no EXECUTE for `authenticated`. A security invoker trigger would fail for API roles.

## Backtrack

Deviations from this spec made during implementation (date 2026-12-17, migration `20261217100000_team_people.sql`, test `tests/team_people.test.sql`, 83 assertions):

- Migration timestamp `20261217100000` (the spec leaves `<ts>` open; S92 is `20261216120000`).
- `team_person_is_minor` is `security definer` with `set search_path = ''` (the spec gave only `stable`). Reason: it calls `app_config_int`, which is service_role only (S91), and the spec's own S91 note requires definer. Execute is revoked from PUBLIC and anon and granted to authenticated only.
- `team_roles_distinct` has `search_path = ''` as well (immutable, pure).
- Trigger names: `trigger_team_people_set_consent` (BEFORE INSERT OR UPDATE, spec: "before insert or update trigger"), `trigger_team_people_enforce_cap` (BEFORE INSERT), `trigger_team_people_guard_update` (BEFORE UPDATE, team_profile_id and updated_at). Functions `team_people_set_consent`, `team_people_enforce_cap`, `team_people_guard_update`.
- Consent trigger: the spec set `public_consent_by` only when `public_consent_at` changes from null. The migration sets it to `auth.uid()` on insert and whenever `public_consent_at` changes (a new attestation by another manager replaces the old one), and clears it when `public_consent_at` is null (withdrawal). This follows the S93 brief for this slice.
- Column-level grants instead of table-level writes: `authenticated` may insert and update the roster columns only. `public_consent_by`, `id`, `created_at` and `updated_at` have no client grant. `team_profile_id` is in the update grant on purpose, so the guard trigger raises `team_profile_immutable` (42501) and not a bare permission error. `select` and `delete` are table-level, with RLS.
- Error codes not in the spec: `team_profile_immutable` (42501, same style as the S92 guard codes). `team_roster_full` is `P0001`, the same SQLSTATE as the S92 limit (the spec did not name one).
- The cap is a constant 40 in the trigger (not an `app_config` value). The advisory lock is per team (`hashtextextended(team_profile_id::text, 0)`). The cap also holds for one multi-row insert (tested: 41 rows in one statement are refused).
- The unnamed column checks have PostgreSQL's default names (for example `team_people_jersey_number_check`); only the constraints the spec names are named explicitly.
- Four policies named `team_people_select`, `team_people_insert`, `team_people_update`, `team_people_delete`, all `to authenticated`.
- Clients can change `team_profile_id` in the update grant, but the trigger refuses every change, so the column is effectively immutable.
- Not in the spec, a plain function default: `team_roles_distinct` keeps the default EXECUTE for PUBLIC (a pure immutable check, used by a check constraint).

Iteration 2 (2026-12-17, verifier findings; same migration file, not yet applied anywhere, so edited in place):

- Major, NULL role elements: a CHECK passes when its expression is NULL, so `{NULL}`, `{NULL,captain}` and `{NULL,head_coach}` got through the role rules. Added the immutable helper `team_roles_no_null(team_role[])` (search_path '') and the named constraint `team_people_roles_no_null` (23514). Not in the spec; tested (three inserts refused). The verifier's example with jersey and position on `{NULL,head_coach}` would also fail `team_people_player_fields`; the test uses the no-jersey form so that only the NULL rule fails.
- Minor, consent forgery: the trigger `team_people_set_consent` now stamps the attestation on the server. On insert with consent, or when `public_consent_at` or `consent_text_version` changes, it sets `public_consent_at = now()` and `public_consent_by = auth.uid()`, so a client-sent timestamp is replaced. Withdrawal (`public_consent_at` null) clears `public_consent_at` and `public_consent_by`. The spec gave no rule for a client timestamp; this is the S93 hardening. Tested: a past timestamp on insert is replaced, and a text version change by another manager re-attests.
- Test plan count is now 83 (was 76). The S93 `supabase/CLAUDE.md` invariant and the error-codes row are updated.
