# RBAC: league roles and permission matrix (DRAFT)

**Status: DRAFT for the league roles.** The account roles (organizer, team owner, referee) are settled by decision 0023 and S137: see "Account roles" below. Written in S54 (schema). The matrix is a proposal to be finalised by S55 (helper functions) and S56 (policy rewrite). S56 shipped: RLS decides by `league_members` through the helpers. Admin may edit league settings, status and visibility, teams (while PLANNED), schedule and results; only the owner archives or deletes a league. Member management (S122): the owner adds a confirmed user by e-mail as admin or viewer, changes admin and viewer roles and removes members; a non-owner member leaves; the admin lists the members (names, no e-mail addresses). Invitations of people without an account are not built (S59, S60, S62).

Sources: `specification/2026-12-06_1325-league-members-schema.md` (S54), `docs/decisions/0008-roles.md`, `agent_docs/supabase-rls-rbac.md`.

## Role definitions

| Role | Scope | Stored in | Meaning |
|---|---|---|---|
| `owner` | one league | `league_members` (role `owner`) | Creator of the league. Exactly one per league. Mirrors `leagues.user_id`. |
| `admin` | one league | `league_members` (role `admin`) | Runs the league with the owner (members added by the owner, S55/S56). |
| `viewer` | one league | `league_members` (role `viewer`) | Reads a league that is not public (private leagues). Public leagues are readable by everyone. |
| `referee` | one match | `match_referees` (S63, not a league role) | Enters live data and results of one assigned match. Never a row in `league_members`. |
| team manager | one team | `team_managers` (S92, not a league role) | Edits own team, proposes results for own matches. Decision 0008. |

## Account roles (S137, decision 0023)

System roles of an account, stored in `user_capabilities` (enum `user_capability`). They sit next to the scoped roles above and do not replace them.

| Account role | Gates | Granted by | Stored in |
|---|---|---|---|
| `organizer` | creating a league (`leagues_insert`, with the owner row created as before) | the platform owner | `user_capabilities` |
| `team_owner` | creating a team profile (`team_profiles_insert`; the team limit `max_teams_per_manager` still applies) | the platform owner | `user_capabilities` |
| `referee` | an assignment (`assign_match_referee`) and a QR claim (`claim_match_referee`) | the platform owner | `user_capabilities` |
| `platform_admin` (S143, decision 0024) | the admin panel (`/admin`): account search, grant and revoke of `organizer`, `team_owner` and `referee`, the audit log | the platform owner, in the SQL editor only | `user_capabilities` |

- Only the platform owner grants or revokes an account role, in SQL as postgres: `select public.admin_set_account_role('<e-mail>', 'organizer' | 'team_owner' | 'referee', true);` (`false` revokes; it answers `granted`, `revoked`, `unchanged` or `no_user`). No API role can execute it. The same three roles are also granted and revoked by a platform admin in the admin panel (`/admin`, S143); `platform_admin` itself is only ever granted this way, in SQL.
- The client cannot grant a role: `set_referee_capability(true)` raises `role_granted_by_admin`. A user can still withdraw their own referee role (`set_referee_capability(false)`), which declines their open assignments of unstarted matches.
- Scoped roles are not account roles: a league admin, a team manager, a match referee and a statistician (derived, S108) keep their own rules. Accepting a league invitation, a statistician link or a team link request needs no account role.
- Backfill (S137): league owners hold `organizer`, team owners hold `team_owner`, and existing referee rows keep `referee`.
- The admin panel (S143) grants and revokes `organizer`, `team_owner` and `referee` for the platform admin: `admin_set_user_role` (`not_admin` without `platform_admin`). It refuses `platform_admin` (`role_not_assignable`), so the panel cannot create admins; the owner grants that role in the SQL editor with `admin_set_account_role`. Every grant and revoke is written to `admin_audit_log` (admins read it with `admin_audit_entries`; no client writes it). `admin_search_users` returns e-mail, name, confirmed flag, dates and stored roles, at most 100 rows. S144 (decision 0024): the platform admin also sends a user a password reset link (the account's own recovery mail; the admin never sets or sees a password), changes the full name (`admin_update_full_name`, `not_admin` without the role) and changes the e-mail (Edge Function `admin-account`: the caller's `is_platform_admin()` is checked before the service-role key is used; the new address is confirmed at once and the user is signed out everywhere). Each action is logged in `admin_audit_log` (`password_reset_sent`, `email_changed`, `full_name_changed`); the function writes through `admin_log`, executable by `service_role` only.
- `my_account_roles()` returns the caller's stored roles plus `statistician` when derived, so the app asks once.

The `league_role` enum holds only `owner`, `admin` and `viewer`. Referees and team managers are scoped to a match or a team, so a league-wide row for them would grant too much.

## Permission matrix (draft)

Legend: **Y** allowed, **N** denied, **own** only for rows the user owns or is assigned to, **pub** what anyone (including anon) sees of a public league.

| Area | Operation | anon | viewer | admin | owner | referee (own match) | team manager (own team) |
|---|---|---|---|---|---|---|---|
| League | read public league | pub | pub | pub | pub | pub | pub |
| League | read private league | N | Y | Y | Y | N (only the assigned match, S63) | N (proposed: read own team's league) |
| League | create | N | N | N | Y (creates, becomes owner) | N | N |
| League | edit settings (name, season, dates, visibility) | N | N | Y (proposed) | Y | N | N |
| League | change status (PLANNED/STARTED/FINISHED) | N | N | Y (proposed) | Y | N | N |
| League | archive | N | N | N | Y | N | N |
| League | delete | N | N | N | Y | N | N |
| Teams | read (follows league visibility) | pub | Y | Y | Y | N | Y |
| Teams | create / rename / delete | N | N | Y (proposed) | Y | N | rename own team (proposed) |
| Matches | read (follows league visibility) | pub | Y | Y | Y | own match | Y |
| Matches | generate schedule | N | N | Y (proposed) | Y | N | N |
| Matches | edit fixture (teams, time) | N | N | Y (proposed) | Y | N | N |
| Results | enter a result (once; S69) | N | N | Y | Y | Y, own match, during the live lock (S86) | propose only (proposed) |
| Results | correct a FINISHED result, with a reason (S69, `correct_match_result`) | N | N | N | Y | N | N |
| Results | read result log (`match_result_log`) | N | N | Y (proposed) | Y | N | N |
| Tournament data (S150: stages, groups, draw log, group teams, bracket nodes) | read (follows league visibility) | pub | Y | Y | Y | N | Y |
| Tournament data (S150) | write | N | N | N (direct write; through the S151 RPCs: owner or admin) | N (direct write; through the S151 RPCs: owner or admin) | N | N (service role and the S151 RPCs only; no client policy or privilege) |
| Members | read own membership rows | N | Y | Y | Y | Y | Y |
| Members | read all members of a league (`list_league_members`: name for all, e-mail for the owner only) | N | N | Y | Y | N | N |
| Members | add an existing user by e-mail (admin or viewer, `add_league_member_by_email`, 20 attempts per owner per hour, failing lookups included) | N | N | N | Y | N | N |
| Members | change role (admin or viewer, `change_league_member_role`) / remove (`remove_league_member`) | N | N | N | Y | N | N |
| Members | leave (`leave_league`, any member except the owner) | N | Y | Y | N (owner cannot leave) | N | N |
| Members | change owner | N | N | N | N (ownership transfer not in v0.8.0, proposed) | N | N |

S123 UI: the league page's Members tab is shown to the owner and admins (`LeagueRules.canViewMembersAsRole`); the add, role and remove controls only to the owner (`canManageMembersAsRole`). The RPCs decide; the UI only mirrors the table. Every member (owner, admin, viewer) opens the league page since S133 (`getMine` by membership, role in `myRole`). The non-owner member's "Leave" action is not placed yet (see the S123 Backtrack).
| Invitations | create | N | N | Y (proposed: viewer and admin only) | Y | N | N |
| Invitations | accept (own invitation) | N | Y | Y | Y | Y | Y |
| Referee links | create referee invite (QR) | N | N | Y (proposed) | Y | N | N |
| Visibility | toggle `is_public` | N | N | Y (proposed) | Y | N | N |

Notes:

- **Owner-only is the safe default.** Where the draft says "proposed", S55/S56 decide. Rows marked N for admin are the conservative reading until the owner confirms.
- **The database is the boundary.** Hiding a button is not authorization; each row above must have a pgTAP test (anon, non-member, each role) when S56 lands.
- **Public data stays public.** Public leagues, their teams and matches are readable by anon, as today.
- **Referee and team manager columns** describe the planned scope only. Their policies come with S63 and S92.

## Tournament tables (S150)

`league_stages`, `league_groups`, `league_draws`, `league_group_teams` and `bracket_nodes` (migration `20261229130000`) have RLS with one select policy each: a row is readable when the league it belongs to is readable (the same rule as `matches_select`, so `anon` reads a public league's groups and bracket, a viewer reads a private one). They have no insert, update or delete policy and no client privilege, no TRUNCATE (S120); only the service role and the S151 RPCs write them. `leagues.format` changes only while the league is PLANNED and has no match and no stage; once the first stage has `drawn_at`, teams can no longer be added or removed (`tournament_teams_frozen`; the S140 cleanup at league start still passes, details in `supabase/CLAUDE.md`). `matches.stage_id`, `group_id` and `court` are not client-writable (column privileges). pgTAP: `tournament_schema.test.sql`, `rls_tournament.test.sql`.

## Finished matches (S124)

Applies to every API role (authenticated and anon; postgres and service_role maintenance is not guarded):

- A FINISHED match cannot be deleted (`finished_match_protected`), not even by the owner. Deleting a league still works: the cascade removes its matches (decision: the owner can delete the whole league, and the audit rows go with it).
- The home and away team of a FINISHED match cannot change (`finished_match_teams_locked`). A SCHEDULED match can still swap or change teams.
- `league_id` of a match never changes for an API role (`match_league_immutable`).
- An API insert creates only a SCHEDULED match without scores (`match_insert_not_scheduled`). A result comes only from the result paths (S65 `submit_match_result`, S69 `correct_match_result`).

## Open points for S55/S56

1. Whether `admin` may change league settings, status and visibility, or only the owner may.
2. Whether `admin` may create invitations and which roles they may invite.
3. Whether a team manager may rename its team, and whether they may read a private league.
4. Ownership transfer (not in v0.8.0 as drafted).
5. Whether `leagues.user_id` is kept as creator forever (current recommendation: keep, never use for authorization after S56).
