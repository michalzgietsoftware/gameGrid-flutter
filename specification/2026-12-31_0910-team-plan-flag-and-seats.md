# S174 Team plan: paid feature flag, entitlement and seats

**Status:** Draft | **Release:** v0.11.0 Team management | **ID:** S174

**Depends on:** `2026-12-31_0900-team-management-design-record.md`, `2026-12-09_1305-app-config-remote-values.md`, `2026-12-09_1410-statistician-role-schema.md`

## TLDR

Backend. Team management is paid by design and free at deploy (S172 T9, T15, T25). This spec adds the operator flag `team_management_requires_plan` (false), the entitlement of a team (seats and end date, no rows at deploy), the helper every paid RPC calls, the seat check on linking an account, and the plan state the app shows. While the flag is false nothing is blocked and no seat is counted. Payments, subscriptions and the price list are a later spec.

## Goal

One place in the database that decides whether a team may use a paid part, in place from the first day.

## Non-goals

- No payment, no subscription, no price list, no screen to buy a plan.
- No deletion of data (S175 and S180 own the purge of their tables).
- No UI (S176 shows the state).

## Legacy behaviour reference

NEW. Pattern: `app_config` and `app_config_int` (S91).

## Design notes

**Flag.** `app_config` row `team_management_requires_plan`, value `false`, client visible. New internal helper `app_config_bool(p_key text, p_default boolean)`, like `app_config_int` (not executable by API roles).

**Entitlement.** `team_entitlements(team_profile_id primary key references team_profiles on delete cascade, seats smallint check (seats between 1 and 40), valid_until timestamptz not null, created_at, updated_at)`. RLS on; managers of the team read their row; no client writes (the operator edits it in the dashboard until the billing spec).

**Paid features.** A fixed list: `notes`, `player_accounts`, `reports`, `friendlies`.

| Function | Meaning |
|---|---|
| `team_has_feature(p_team_profile_id uuid, p_feature text) returns boolean` | true when the flag is false, or the team has an entitlement with `valid_until > now()`. Internal (called by security definer RPCs). |
| `require_team_feature(p_team_profile_id uuid, p_feature text)` | raises `plan_required` (P0001) when `team_has_feature` is false; `invalid_argument` for an unknown feature. Internal. |
| `team_plan_ended_at(p_team_profile_id uuid) returns timestamptz` | null while the team may use the paid parts; otherwise `valid_until` of its entitlement, or, for a team without a row, the time the flag was last set to true (`app_config.updated_at`). Internal; used by the purge jobs of S175 and S180. |
| `team_plan_state(p_team_profile_id uuid) returns jsonb` | for a caller with an access level in the team (S173, or a manager): `{required, active, seats, seats_used, valid_until, delete_after}`. `delete_after` is `team_plan_ended_at` plus 3 months (S172 T26), null while active. Raises `not_team_member` (42501). |

**Seats (T25).** A seat is used by each entry of the team with an account and at least one of the roles `player`, `head_coach`, `assistant_coach`. Managers use none. Entries without an account use none.

- A `before update` trigger on `team_people` runs when `user_id` goes from null to a value and the flag is true: no valid entitlement raises `plan_required`; `seats_used >= seats` raises `seats_exhausted` (P0001). It takes the per-team advisory lock used by `team_people_enforce_cap`.
- Unlinking frees the seat at once.
- Lowering `seats` below the seats in use unlinks nobody; only new links are refused.
- An entry whose only linkable role is `statistician` uses no seat and needs no plan (open question 1).

**When the plan ends (T15).** The links stay. Every RPC of a paid part calls `require_team_feature`, reads included, so managers, staff and players get `plan_required`, and the app shows the message with `delete_after` from `team_plan_state`. The exceptions are in S175 and S180: export of a person's notes and deletion by the owner work without a plan.

## Files to create / change

Paths use the layout of today. If the regrouping of the app code by context (S172 T30) has landed, the files go to the matching context folder.

| Path | Action | Purpose |
|---|---|---|
| `supabase/migrations/<ts>_team_plan.sql` | create | flag row, `app_config_bool`, `team_entitlements`, functions, seat trigger |
| `supabase/tests/team_plan.test.sql` | create | pgTAP |
| `supabase/CLAUDE.md`, `agent_docs/supabase-rls-rbac.md`, `agent_docs/error-codes.md`, `agent_docs/environment-setup.md` | change | file map, plan rules, `plan_required`, `seats_exhausted`, the flag |
| `hitl-todo.md` | change | owner step: turning the flag on, creating an entitlement row |

## Service API

None in this spec (S176).

## Controller API

None in this spec.

## l10n keys

None (no UI).

## Acceptance criteria

- [ ] With the flag false: `team_has_feature` is true for every team, no seat is counted, `team_plan_state` returns `required: false`.
- [ ] With the flag true: a team without a row, or with `valid_until` in the past, gets `plan_required` from `require_team_feature`; a team with a valid row does not.
- [ ] Linking the account that would exceed `seats` raises `seats_exhausted`; unlinking one makes the next link succeed; two concurrent links cannot both take the last seat.
- [ ] A manager and a statistician-only entry use no seat.
- [ ] `team_plan_ended_at` and `delete_after` follow the rules above for a team with and without a row.
- [ ] `team_entitlements` cannot be written by anon or authenticated; a stranger cannot read a row.
- [ ] S172 measures: none applies.

## Tests to write

- `supabase/tests/team_plan.test.sql`

## Open questions

1. Does linking a statistician-only entry need a plan and a seat? Default: no. The statistician role shipped free in v0.9.0 and league statistics depend on it; such an account still cannot use notes without a plan.
2. Who creates entitlement rows before the billing spec? Default: the operator in the Supabase dashboard (owner step in `hitl-todo.md`).

## Done when

- [ ] Acceptance criteria above all checked
- [ ] `supabase db reset`, `supabase db lint`, `supabase test db` green
- [ ] No new user-facing strings
- [ ] `supabase/CLAUDE.md` and the agent docs updated
- [ ] Roadmap row status updated in `specification/roadmap.md`
- [ ] One PR for this spec only
