# 0023 Account roles granted by the platform owner

**Date:** 2026-12-28 | **Decided by:** owner | **Specs:** S137, S138, S139 | **Amends:** S63 (the referee role is self-declared), [0008](0008-roles.md) (roles are scoped to a league, a team or a match)

## Context

Every signed-in user sees the same dashboard, a list of leagues with "Create league", and anyone may create leagues and teams. A user who only manages a team and never runs a league lands on an empty league list; "My teams" and "My refereeing" hide in the user menu. The referee role exists as a system capability (`user_capabilities`, S63), but every user declares it for themself in the profile.

## Decision

- **Account roles** are system-level capabilities of an account, stored in `user_capabilities`: `organizer` (may create leagues), `team_owner` (may create teams) and `referee` (may be assigned to and claim matches). The statistician role stays derived from a linked staff entry (S108) and is not stored.
- **Only the platform owner grants or revokes an account role**, for now directly in the database (SQL editor). No user, league owner or admin can grant one; there is no admin screen yet. A user may still withdraw their own referee role (it declines their open assignments, as before).
- **A new account has no account role** (in the UI: "no roles yet"). It can still accept league invitations and statistician links, and read what it is a member of.
- **The database enforces it**: creating a league needs `organizer`, creating a team needs `team_owner`, an assignment or a referee claim needs `referee`. Hiding a button is only the mirror.
- **Scoped roles stay as they are**: league owner, admin and viewer (`league_members`), team owner and manager (`team_managers`), the referee assignment of a match, the statistician of a team.
- **The dashboard is built from sections**, each shown by an account role or by data the user already has (a league membership, a managed team, an assignment, a statistician link), so an invited league admin without `organizer` still sees the league.
- **Existing accounts are backfilled from their data**: league owners get `organizer`, team owners get `team_owner`, self-declared referees keep `referee`.

## Reasoning

- Account roles answer "what may this account start", the scoped roles answer "what may it do here"; mixing them (for example a league-wide referee row) would grant too much (decision 0008).
- Granting by the platform owner keeps the first users under control while the product is small; an admin screen can follow without a schema change.
- Reusing `user_capabilities` and `has_capability` (S63, S108) keeps one helper for every check.

## Consequences

- S63's rule "the referee role comes only from the profile" is replaced: `set_referee_capability(true)` is refused, `false` still works. VolleyRef's `referee_role_required` path changes from "declare me as a referee" to "ask the administrator"; the contract (`docs/referee-app-contract.md`) and a VolleyRef build follow (S137).
- Every test, script and demo user that creates a league or a team needs the account role first (pgTAP, integration tests, e2e helpers, demo data).
- The owner keeps a short SQL how-to for granting roles on each hosted project (`hitl-todo.md`).
