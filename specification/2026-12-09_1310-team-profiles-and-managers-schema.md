# S92 Team profiles and team managers: schema, limit and RLS

**Status:** Done | **Release:** v0.8.1 Teams core | **ID:** S92

**Depends on:** `2026-12-09_1305-app-config-remote-values.md`

## TLDR

Backend. New manager-owned team identity `team_profiles` (independent of leagues) and team-scoped membership `team_managers(team_profile_id, user_id, role)` with enum `team_manager_role ('owner','manager')`. Inserting a team profile adds the creator as `owner` in the same transaction; a trigger on `team_managers` enforces the per-user limit from `app_config` (S91). The creator's declaration ("I represent this team") is stored with its text version. Existing `teams` (league entries) are not touched. Design record S90 sections 1 to 4.

## Goal

Managers can own teams, and the database enforces who may change them and how many each user may manage.

## Non-goals

- No roster (S93), no league link or search (S94), no public read path (S95; until then only managers read their teams).
- No co-manager invitations (Backlog; the `manager` role exists for them).
- No change to `league_role` or to `teams`, `matches`, standings, referee RPCs.

## Legacy behaviour reference

NEW. Supersedes the `team_manager` league role sketch in `agent_docs/supabase-rls-rbac.md` (decision 0008).

## Files to create / change

| Path | Action | Purpose |
|---|---|---|
| `supabase/migrations/<ts>_team_profiles.sql` | create | see Design notes |
| `supabase/tests/team_profiles.test.sql` | create | pgTAP |
| `supabase/CLAUDE.md` | change | file map, invariant for team tables |
| `agent_docs/supabase-rls-rbac.md` | change | replace the `team_manager` sketch by a pointer to `team_managers` |
| `agent_docs/error-codes.md` | change | `team_limit_reached` row |

## Design notes

```
team_profiles(
  id uuid pk default gen_random_uuid(),
  name text not null check (char_length(btrim(name)) between 2 and 80),
  city text null check (city is null or char_length(btrim(city)) between 2 and 60),
  description text null check (description is null or char_length(description) <= 2000),
  logo_url text null,
  is_public boolean not null default false,          -- owner's chosen default (D7); S95 computes the effective value
  declaration_version text not null,                  -- e.g. 'team-declaration-2027-01'
  declared_at timestamptz not null default now(),
  created_by uuid not null references auth.users(id) default auth.uid(),
  created_at, updated_at timestamptz not null default now()
)
team_managers(
  team_profile_id uuid references team_profiles(id) on delete cascade,
  user_id uuid references auth.users(id) on delete cascade,
  role team_manager_role not null,
  acknowledged_public boolean not null default false,  -- seen state, used by S95
  created_at timestamptz not null default now(),
  primary key (team_profile_id, user_id)
)
```

- `after insert` trigger on `team_profiles` inserts `(new.id, new.created_by, 'owner')`.
- `before insert` trigger on `team_managers`: `pg_advisory_xact_lock(hashtextextended(new.user_id::text, 0))`, then `count(*) >= app_config_int('max_teams_per_manager', 3)` raises `team_limit_reached` (`errcode 'P0001'`). The raise rolls back the profile insert too.
- `created_by` must equal `auth.uid()` for client inserts (policy `with check`), and the caller's email must be confirmed: the policy calls the security definer helper `current_user_email_confirmed()`, which reads `auth.users.email_confirmed_at` (the JWT claims are not used for this).
- Helper `is_team_manager(p_team uuid, p_roles team_manager_role[] default '{owner,manager}')`: `security definer`, `stable`, `set search_path = ''`, false for anon.
- RLS `team_profiles`: select / update for managers; insert for authenticated with confirmed email and `created_by = auth.uid()`; delete for `owner` only. `declaration_version`, `declared_at`, `created_by` cannot change on update (`before update` trigger raises).
- RLS `team_managers`: select for managers of the same team (a manager sees co-managers; user ids only); no client insert (the trigger and the S99 RPC insert); update only of `acknowledged_public` through the S95 RPC (no update policy); delete own row allowed except the last `owner` (trigger raises `last_team_owner`).
- Last manager gone (account deleted, cascade): `after delete` trigger on `team_managers` sets `is_public = false` on a team with no managers left (S90 D8; it stays findable by search, D6).
- `updated_at` trigger like the existing tables.

## Service API

None in this spec (S96).

## Controller API

None in this spec.

## l10n keys

None (no UI).

## Acceptance criteria

- [x] Creating a team adds exactly one `owner` row for the creator (pgTAP).
- [x] With `max_teams_per_manager = 3`, the fourth create raises `team_limit_reached` and leaves no profile row; changing the value to 4 allows it without a migration.
- [x] Two concurrent creates at the limit cannot both succeed (advisory lock; pgTAP with two sessions or a documented manual test).
- [x] A user with an unconfirmed email cannot create a team.
- [x] Stranger and anon read nothing from both tables; a manager reads and updates their team; only the owner deletes it; the last owner cannot leave.
- [x] Account deletion cascades `team_managers`; a team left without managers becomes private.
- [x] Existing pgTAP files pass unchanged; no applied migration edited.

## Tests to write

- `supabase/tests/team_profiles.test.sql`: create, limit, unconfirmed email, RLS matrix (anon, stranger, manager, owner), last owner, cascade

## Open questions

None. Decided 2026-12-09 (S90 D1, D3): any registered user with a confirmed email; 3 teams, every managed team counts.

## Done when

- [x] Acceptance criteria above all checked
- [x] `supabase db reset`, `supabase db lint`, `supabase test db` green; `flutter test` green
- [x] No new user-facing strings
- [x] `supabase/CLAUDE.md` and the agent docs updated
- [x] Roadmap row status updated in `specification/roadmap.md`
- [ ] One PR for this spec only

## Notes from S91 (2026-12-16)

- The limit trigger and any helper that reads `app_config` (for example `app_config_int('max_teams_per_manager', 3)`) must be `security definer` with `set search_path = ''`. `app_config_int` is executable by `service_role` only, and a security definer function runs as its owner, so the trigger needs no EXECUTE for `authenticated`. A security invoker trigger would fail for API roles.

## Backtrack

Deviations from this spec made during implementation (date 2026-12-16, migration `20261216120000_team_profiles.sql`):

- Migration timestamp `20261216120000` (the spec leaves `<ts>` open; the latest applied file is `20261216110000`, S91).
- `created_by` is nullable with `on delete set null` (the spec has `not null references auth.users(id)`, no action). With a not-null FK and no action, deleting any account that created a team would fail, and the cascade test could never pass. The S86 referee fixes use the same pattern. `team_profiles_guard_update` lets `created_by` become null only when the creator no longer exists in `auth.users`; every other change of `created_by` is refused (42501 `team_creator_immutable`).
- The select policy `team_profiles_select` admits `created_by = auth.uid()` as well as `is_team_manager(id)`. Reason: `insert ... returning` is checked before the AFTER INSERT trigger adds the owner row (the same reason as `leagues_select`). Effect: a creator who later left the team still reads its profile row; `team_managers` stays limited to current managers.
- `declaration_version` has the non-empty check `char_length(btrim(declaration_version)) > 0` (added; the spec had only `not null`).
- Column-level grants instead of table-level writes: `authenticated` may insert only `name, city, description, logo_url, is_public, declaration_version, created_by` and update only `name, city, description, logo_url, is_public`. `team_managers` has table-level SELECT and DELETE only.
- `updated_at` is set inside `team_profiles_guard_update` (the BEFORE UPDATE trigger that already guards the declaration fields) instead of a separate trigger.
- Two guard errors are added to the spec's "raise": `team_declaration_immutable` and `team_creator_immutable`, both 42501.
- Acceptance "anon reads nothing": anon holds no privilege on either table, so a read raises 42501 (permission denied) instead of returning zero rows. Tested that way.
- Concurrency (acceptance 3): pgTAP runs one session, so the file checks the lock in the catalogue (the trigger source contains `pg_advisory_xact_lock`) and documents the two-session manual test in the file header. The spec allowed this option.
- `team_managers.team_profile_id` and `user_id` are `not null` (implied by the primary key; the spec did not repeat it).
