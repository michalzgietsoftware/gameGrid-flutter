# S108 Statistician role from a team staff declaration: schema and RPCs

**Status:** Draft | **Release:** v0.9.0 Referee integration | **ID:** S108

**Depends on:** `2026-12-09_1315-team-roster-schema.md`, `2026-12-09_1320-team-search-and-league-links.md`, `2026-12-06_1410-match-referee-assignment-schema.md`

## TLDR

Backend (owner requirement C, 2026-12-09). The statistician is a SYSTEM role, but it is not stored as a grant: a user has it while at least one team staff entry with role `statistician` (S93) is linked to their account and that team has a manager. The link is the declaration: either the manager marks "this is me" on their own statistician entry, or the manager creates a single-use staff link for the entry and the statistician accepts it while signed in, confirming the statement "I am the statistician of team X". Removing the role from the entry, deleting the entry, unlinking or the person leaving revokes the role at once, because it is computed on every check. Per match, the statistician of the home or away team may use VolleyRef's statistics features (S110).

## Goal

A verifiable, automatically revoked statistician role without a new user-managed permission list.

## Non-goals

- No player accounts (S90 D9): only entries with the `statistician` role can carry an account.
- No UI (S109). No statistics storage (S110).

## Legacy behaviour reference

NEW. Token pattern: S99 claim link, S86 referee claim.

## Design notes

| Option | Verdict |
|---|---|
| Stored capability row granted by a declaration | Rejected: needs revocation triggers in several places and goes stale. |
| **Derived from linked staff entries** | Recommended: one query, revocation is automatic, the declaration is the manager-approved link. |
| Self-declaration without the team | Rejected: anyone could push statistics. |

- `team_people.user_id uuid null references auth.users(id) on delete set null`; unique `(team_profile_id, user_id)`; constraint `user_id is null or 'statistician' = any(roles)`. A `before update` trigger clears `user_id` when `statistician` is removed from `roles` (instead of failing the edit).
- `team_people.user_linked_at timestamptz null`, `user_declaration_version text null` (the statement version accepted).
- `is_statistician(p_user uuid default auth.uid())`: `exists (team_people p where p.user_id = p_user and 'statistician' = any(p.roles) and exists (team_managers m where m.team_profile_id = p.team_profile_id))`. `has_capability(p_user, 'statistician')` (S63) delegates to it.
- `is_match_statistician(p_match_id uuid)`: the caller is a statistician of a team profile linked (`teams.team_profile_id`, S94) to the home or away entry of the match. It reads the S94 links (`teams.team_profile_id`), hence the dependency on S94 (v0.8.1).
- `team_staff_links(id, person_id references team_people on delete cascade, token_hash bytea unique, created_by, created_at, expires_at (7 days), claimed_at, claimed_by, revoked_at)` and `team_staff_link_attempts`: RLS on, no policy (RPC only), S86/S99 pattern.

| RPC | Caller | Effect | Errors |
|---|---|---|---|
| `link_staff_self(p_person_id uuid, p_declaration_version text)` | manager of the team | sets `user_id = auth.uid()` on a statistician entry | `not_team_manager`, `not_a_statistician_entry`, `already_linked` |
| `create_staff_link(p_person_id uuid)` returns `{token, expires_at}` | manager | revokes open links of that entry, creates one | `not_team_manager`, `not_a_statistician_entry`, `already_linked` |
| `claim_staff_link(p_token text, p_declaration_version text)` | authenticated | links the entry to the caller; returns `{team_name}` or `{"error": "invalid_or_expired_claim" or "rate_limited"}` | `already_linked` |
| `unlink_staff(p_person_id uuid)` | manager of the team, or the linked user | `user_id = null` | `not_allowed` |

- RLS: the linked user may read their own `team_people` row (to see what they are linked to) through `my_staff_links()`; no other read of the roster is opened.
- Personal data: the account link is a new field of a staff row (S90 section 8 table).

## Files to create / change

| Path | Action | Purpose |
|---|---|---|
| `supabase/migrations/<ts>_statistician_role.sql` | create | columns, constraint, trigger, functions, tables, RPCs |
| `supabase/tests/statistician_role.test.sql` | create | pgTAP |
| `supabase/CLAUDE.md`, `agent_docs/supabase-rls-rbac.md` | change | file map, role section |

## Service API

None in this spec (S109).

## Controller API

None in this spec.

## l10n keys

None (no UI).

## Acceptance criteria

- [ ] `is_statistician` is true only while a linked entry has the `statistician` role and the team has a manager.
- [ ] Removing the role clears `user_id`; deleting the entry, unlinking, or the team losing its last manager makes `is_statistician` false at once.
- [ ] A player-only or coach-only entry cannot carry `user_id`.
- [ ] Staff link: single use, 7 days, hash only, rate-limited, `{"error": ...}` for invalid tokens.
- [ ] `is_match_statistician` is true only for statisticians of the home or away team's linked profile.

## Tests to write

- `supabase/tests/statistician_role.test.sql`

## Open questions

None. Decided 2026-12-09 (owner): statistics for a match come from a statistician of the home or away team; no neutral league-assigned statistician. Who may read them is the S110 access list.

## Done when

- [ ] Acceptance criteria above all checked
- [ ] `supabase db reset`, `supabase db lint`, `supabase test db` green
- [ ] No new user-facing strings
- [ ] `supabase/CLAUDE.md` and the agent docs updated
- [ ] Roadmap row status updated in `specification/roadmap.md`
- [ ] One PR for this spec only
