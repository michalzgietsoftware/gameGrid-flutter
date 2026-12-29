# Supabase RLS and planned RBAC

## Principles

- RLS is enabled on every table; no table is readable or writable without an explicit policy.
- The client is untrusted. Policies decide, the UI only reflects.
- Public match pages read through narrow public policies or views exposing only public columns.
- Never edit applied migrations; changes arrive as new timestamped migrations with pgTAP tests.
- Grant rule (S120, migration `20261214160000_revoke_truncate_api_roles.sql`): `anon` and `authenticated` hold no TRUNCATE, REFERENCES or TRIGGER on any relation in `public`, and the default privileges of `postgres` do not give them these for new tables. TRUNCATE is not subject to RLS, so the policies alone do not stop it. SELECT, INSERT, UPDATE and DELETE remain granted and are limited by RLS only.

## Current state

The legacy schema scopes data by league owner (see `supabase/migrations/`, especially the RLS setup and `fix_public_rls_policies` migrations). Until S56 the policies read `leagues.user_id`; since S56 they use `league_members` through the helpers.

Implemented in S54 (`20261214120000_league_members.sql`):

- enum `league_role` (`owner`, `admin`, `viewer`) and table `league_members` (PK `league_id, user_id`; `role`; `created_at`; index on `user_id`).
- at most one owner per league: partial unique index `league_members_one_owner_idx`. The DB does not force at least one owner; the backfill and the insert trigger keep it.
- backfill: one `owner` row per existing league from `leagues.user_id`; AFTER INSERT trigger on `leagues` adds the owner row in the same transaction.
- RLS on, one minimal policy `league_members_select_own` (`user_id = auth.uid()`), no anon privilege. This is a placeholder; S56 replaces it.
- `handle_profile_deletion` also moves owner rows to the archive user and deletes the other memberships of the deleted user.

Implemented in S92 (`20261216120000_team_profiles.sql`): `team_profiles` and `team_managers` (team-scoped roles `owner` and `manager`, enum `team_manager_role`), not `league_members`. Helper `is_team_manager(team, roles)`. Rules in `supabase/CLAUDE.md`, spec `specification/2026-12-09_1310-team-profiles-and-managers-schema.md`.

Implemented in S93 (`20261217100000_team_people.sql`): `team_people` (roster and staff of a team profile). Its only access rule is `is_team_manager(team_profile_id)` (owner or manager of that team); no league role reads or writes it. Spec `specification/2026-12-09_1315-team-roster-schema.md`.
Implemented in S94 (`20261217110000_team_links.sql`): a league entry links to a team profile (`teams.team_profile_id`) through five RPCs only. The league owner or admin requests (`has_league_role`); a manager of the profile accepts or declines; the requester's league admin role decides revoke and unlink, a manager of the linked profile may also unlink. `team_link_requests` is readable by the league owner and admin of the entry and by the managers of the profile, and has no write grant. Spec `specification/2026-12-09_1320-team-search-and-league-links.md`.

Implemented in S108 (`20261222170000_statistician_role.sql`): the statistician is a system role that is derived, not stored. `is_statistician(user)` is true while a `team_people` entry with role `statistician` (S93) is linked to the account (`team_people.user_id`) and the team has a manager; `has_capability(user, 'statistician')` (S63) delegates to it. The account is linked only by the manager (`link_staff_self`, the manager's own entry) or by a single-use staff link (`create_staff_link` for the manager, `claim_staff_link` for the statistician; hash only, 7 days, 5 failed attempts per user in 10 minutes return `{"error": "rate_limited"}`). `unlink_staff` by the manager or the linked account. Removing the role clears the link (trigger), deleting the entry or the account and the team losing its last manager revoke the role at once. `is_match_statistician(match)` gives the statistics access of the home or away team's statistician (S110). Spec `specification/2026-12-09_1410-statistician-role-schema.md`, tests `supabase/tests/statistician_role.test.sql`.

Implemented in S110 (`20261222190000_match_statistics.sql`): the statistics of a match are readable only by the statisticians of the team, its managers (owner and manager, implicit), and users with a grant in `team_statistics_grants` (team-wide or one match, granted by a statistician or the owner). League owners, admins, referees and other teams get no automatic access. `my_match_access` tells VolleyRef which tabs to open; GameGrid enforces every write. Spec `specification/2026-12-09_1420-match-statistics-and-volleyref-access.md`, tests `supabase/tests/match_statistics.test.sql`.

Implemented in S137 (`20261228100000_account_role_values.sql`, `20261228100100_account_roles.sql`, decision 0023): account roles `organizer`, `team_owner` and `referee` in `user_capabilities` (enum `user_capability`). Only the platform owner grants them, in SQL: `admin_set_account_role(email, role, on)` (security definer, not executable by anon, authenticated or service_role). `leagues_insert` needs `has_capability(uid, 'organizer')` and `team_profiles_insert` needs `has_capability(uid, 'team_owner')`, both on top of their old conditions. `set_referee_capability(true)` raises `role_granted_by_admin`; `false` withdraws and declines through `decline_open_referee_assignments` (no API execute), which also queues the S106 mails. `my_account_roles()` (invoker, authenticated) lists the stored roles plus `statistician` when derived. `user_capabilities.source` is `self_declared` (rows before S137), `granted` or `backfill`. Checked in `supabase/tests/account_roles.test.sql`; map in `docs/rbac.md`.

Implemented in S143 (`20261229100000_platform_admin_value.sql`, `20261229100100_admin_panel.sql`, decision 0024): account role `platform_admin`, granted only in the SQL editor. `is_platform_admin()` (security definer, authenticated) is `has_capability(auth.uid(), 'platform_admin')`. `admin_search_users`, `admin_set_user_role` and `admin_audit_entries` (security definer, search_path empty, authenticated) raise `not_admin` (42501) unless it holds; `admin_set_user_role` refuses `platform_admin` with `role_not_assignable` (P0001) and answers `granted`, `revoked`, `unchanged` or `no_user`. `admin_audit_log` has RLS (select for admins) and no insert, update or delete grant for clients; `admin_log` (no API execute) is its only writer. `apply_account_role` (no API execute) is the body shared with the SQL helper `admin_set_account_role`, whose contract and grants are unchanged. pgTAP: `supabase/tests/admin_panel.test.sql`. S144 (`20261229110000_admin_account_actions.sql`): `admin_update_full_name` (authenticated, `not_admin` without the role, logs `full_name_changed`); `admin_log` takes an optional actor and is executable by `service_role` only (the Edge Function `admin-account` has no `auth.uid()`); `note_admin_action_attempt` and `admin_end_user_sessions` are service-role only. pgTAP: `supabase/tests/admin_account_actions.test.sql`.

Implemented in S63 (`20261222100000_referee_role_and_assignment_states.sql`): the referee role is a system capability (`user_capabilities`, enum `user_capability` = `referee`); before S137 a user declared it for themself in the profile (`set_referee_capability`), and since S137 only the platform owner grants it. A match-scoped assignment (`match_referees`) has the states `pending` (owner or admin assigned), `confirmed` (referee agreed; may start, push, submit, flag statistics), `declined`, `expired` (cron at the scheduled start, every 15 minutes) and `revoked` (owner removed). One active (pending or confirmed) referee per match. Owner or admin use `assign_match_referee`, `unassign_match_referee`; the referee uses `respond_match_referee`. Switching the role off declines the open, not started assignments. The QR claim (S86) needs the role and creates a confirmed assignment. The spec and tests: `specification/2026-12-06_1410-match-referee-assignment-schema.md`, `supabase/tests/referee_assignment_states.test.sql`.

Implemented in S55 (`20261214130000_role_helpers.sql`): `is_league_member(uuid)`, `league_role(uuid)`, `has_league_role(uuid, league_role[])`. Call them with a uuid-typed argument (column or `::uuid`): an untyped literal in `league_role('...')` is parsed as a cast to the enum type.

Implemented in S56 (`20261214140000_rls_league_members.sql`, `20261214140100_harden_league_rpcs.sql`): all league, team, match, result-log and referee-owner policies and the five league RPCs decide by role (`owner`/`admin` write; `leagues_select` also admits the creator, see `supabase/CLAUDE.md`). `leagues.user_id` stays the creator and is immutable. The permission matrix is in `docs/rbac.md`.
S69 (one-time results, migration 20261214150000): a FINISHED match cannot change status or scores by a direct update (trigger guard_finished_result, P0001 result_already_submitted, also for the owner). The owner alone corrects a result through correct_match_result (not admin; reason required; log kind corrected). Schedule columns stay editable.
S124 (migration `20261214190000_finished_match_guards.sql`): a FINISHED match cannot be deleted by an API role (P0001 `finished_match_protected`; a league cascade stays allowed), its teams cannot change (`finished_match_teams_locked`), `league_id` of a match never changes for an API role (42501 `match_league_immutable`), and an API insert must be SCHEDULED without scores (P0001 `match_insert_not_scheduled`). The guards apply when `current_user` is authenticated or anon; postgres and service_role maintenance is not guarded.

Implemented in S122 (`20261214180000_league_member_rpcs.sql`): the write path of `league_members` is five security definer RPCs (`add_league_member_by_email`, `change_league_member_role`, `remove_league_member`, `leave_league`, `list_league_members`). `league_members` still has no write policy and no write grant for API roles. The rate limit for adds lives in `league_member_add_attempts` (RLS on, no policy, no API privilege). The invitation flow (S59, S60, S62) is not built. The S57 matrix covers the league RPCs; the permission matrix is in `docs/rbac.md`.

## Planned model: `league_members` (schema implemented in S54)

> Decided 2026-12-06 (`docs/decisions/0008-roles.md`): the league roles are `owner`, `admin` and `viewer` only; the `referee` role is scoped to ONE match through `match_referees` (specs S54, S63), not a league-wide role. The sketch below is the older idea and is superseded by those specs.

```
league_members(
  league_id  uuid references leagues(id) on delete cascade,
  user_id    uuid references auth.users(id) on delete cascade,
  role       text check (role in ('owner','referee','viewer')),
  created_at timestamptz default now(),
  primary key (league_id, user_id)
)
```

Roles:

| Role | Can |
|---|---|
| owner | everything in the league: settings, members, teams, schedule, results, delete |
| referee | enter / confirm results for assigned matches; read league |
| viewer | read league (private leagues); public data is readable by anyone |

Team management is not a league role: a manager is a row in `team_managers` (S92), scoped to a team profile, not to a league.

## Helper idea

```sql
create function public.has_league_role(p_league uuid, p_roles text[])
returns boolean language sql stable security definer set search_path = public as $$
  select exists (
    select 1 from league_members
    where league_id = p_league and user_id = auth.uid() and role = any (p_roles)
  );
$$;
```

Policies then read `using (has_league_role(league_id, array['owner','referee']))`. A trigger inserts the creator as `owner`. Existing owner-based policies are migrated in a dedicated migration with a data backfill.

## Tests

pgTAP in `supabase/tests/`: for each table and operation test anon, authenticated non-member, and each role (allowed and denied). `supabase test db` runs in CI.

## Referee integration (planned)

The referee app writes results through the narrow RPC `submit_match_result` (S65), as the user assigned to that match in `match_referees` (S63); it signs in with Supabase Auth only (decision `docs/decisions/0010-referee-app-identity-complete-switch.md`). Results are one-time entries; only the owner can correct them (S69).
