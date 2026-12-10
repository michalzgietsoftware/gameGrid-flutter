# S63 Referee role, assignment confirmation states and RLS

**Status:** Draft | **Release:** v0.9.0 Referee integration | **ID:** S63

**Depends on:** `2026-12-06_1335-rls-policies-rewrite.md`

## TLDR

Backend. Rescoped 2026-12-09 (owner requirements A and E, see Backtrack). `match_referees` already exists (S86 phase A, `20261208140000_referee_link_schema.sql`). This spec adds (1) the system-level referee role a user receives (`user_capabilities`, capability `referee`), (2) confirmation states on assignments: `pending` (owner/admin assigned, waiting for the referee), `confirmed`, `declined`, `expired`, `revoked`, and (3) the RPCs to assign, respond and unassign. Only a CONFIRMED referee may start, push or submit (the S86 helper `is_match_referee` is narrowed to confirmed rows). A QR claim (S86) by a user who already has the referee role is the referee's own action and creates a confirmed assignment directly; without the role the claim is refused with `referee_role_required` (the role comes only from the profile, owner decision 2026-12-09). Owner predicates move to `has_league_role(..., '{owner,admin}')` as S86 planned.

## Goal

Data model and rules for "who referees which match, and has the referee agreed".

## Non-goals

- No UI (S64), no favourites (S105), no emails (S106 enqueues them through S104).
- Referee availability schedules: Backlog (owner requirement B).
- No `league_members` row for referees (decision 0008).

## Legacy behaviour reference

NEW scope on top of S86. Decision 0008 (referee scoped to a match), decision 0015 (QR v2 claim).

## Design notes

**Referee role (A, decided 2026-12-09: self-declaration in the profile only).** `user_capabilities(user_id uuid references auth.users on delete cascade, capability user_capability, source text not null default 'self_declared' check (source = 'self_declared'), granted_at timestamptz, primary key (user_id, capability))`, enum `user_capability ('referee')`. A user gets it ONLY by declaring "I am a referee" in their GameGrid profile (S64 adds the switch; RPC `set_referee_capability(p_on boolean)`). Nothing else grants it: not a QR claim, not an assignment, not an admin. Only users with the capability can be picked by an owner (S105 search) or claim a referee QR. Switching it off declines every `pending` assignment and every `confirmed` assignment of a not-started match of that user (and S106 tells the owners). The statistician role is derived, not stored (S108); `has_capability(p_user uuid, p_cap text)` answers both.

**QR claim by a user without the role (decided here, least surprising):** `claim_match_referee` checks the role after `auth.uid()` and BEFORE the token: without it, the call returns `{"error":"referee_role_required"}`, records no failed attempt and leaves the token unused, so the same QR works a minute later. VolleyRef shows "Turn on the referee role in your profile" with a button that calls `set_referee_capability(true)` only after the user confirms (this is the user's own declaration, the same RPC as the GameGrid profile switch), then retries the claim. Rejected alternatives: granting the role silently (the owner forbids it) and letting a non-referee claim (contradicts the role rule and breaks the S105 picker logic).

**States (E).**

| State | Set by | Meaning | Avatar in GameGrid |
|---|---|---|---|
| `pending` | `assign_match_referee` (owner/admin) | waiting for the referee | greyed out |
| `confirmed` | `respond_match_referee(true)`, or `claim_match_referee` (QR) | referee agreed; may start, push, submit | normal |
| `declined` | `respond_match_referee(false)`, or the referee withdraws before the start, or the referee drops the role | slot free | none, "declined" chip for the owner |
| `expired` | cron every 15 minutes: `pending` rows whose match `scheduled_at` has passed (decided 2026-12-09: expiry at the scheduled start, no reminders in v0.9.0) | slot free | none, "no answer" chip |
| `revoked` | `unassign_match_referee` (owner/admin) | slot free | none |

Columns added to `match_referees`: `status match_referee_status not null default 'confirmed'` (existing rows are QR claims, so `confirmed` is correct for the backfill; no role is granted to those users by the migration: they keep their existing assignments, and need the profile switch for new ones), `responded_at timestamptz null`, `status_changed_at timestamptz not null default now()`. The default is changed to `pending` after the backfill. One active referee per match: partial unique index on `(match_id) where status in ('pending','confirmed')` (replaces the RPC-only rule of Q-S86-6). The primary key `(match_id, referee_user_id)` stays; re-assigning the same person updates the row back to `pending`.

**RPCs** (S86 conventions: `security definer`, `set search_path = public`, execute for `authenticated` only, `auth.uid()` first, row lock on the match):

| RPC | Caller | Effect | Errors |
|---|---|---|---|
| `assign_match_referee(p_match_id uuid, p_referee_user_id uuid)` | `has_league_role(league, '{owner,admin}')` | `pending` row (or update of a declined/expired/revoked row) | `not_league_admin`, `not_a_referee` (no capability), `match_finished`, `match_already_started`, `match_already_has_referee` |
| `respond_match_referee(p_match_id uuid, p_accept boolean)` | the referee of a `pending` row; `false` also on a `confirmed` row before the start (withdraw) | `confirmed` / `declined` | `not_match_referee`, `assignment_not_pending`, `match_already_started` |
| `unassign_match_referee(p_match_id uuid)` | owner/admin | active row to `revoked`; refused while live (use `abort_live_match`) | `not_league_admin`, `no_active_referee`, `match_is_live` |
| `set_referee_capability(p_on boolean)` | any authenticated | insert or delete the capability; off declines as above | none |

**Changes to S86 objects** (new migration, applied files untouched):
- `is_match_referee(match_id)`: true only for `status = 'confirmed'`. New `is_match_referee_any(match_id)` (pending or confirmed) for read policies, so a pending referee can see the match to decide.
- `matches_select_assigned` and `match_live_select_assigned` use `is_match_referee_any`; the referee's own `match_referees` rows stay readable in every state.
- `claim_match_referee`: requires the referee role (`referee_role_required`, see above); inserts `confirmed` and turns the caller's own `pending` row into `confirmed`; never grants the role; another user's active row still raises `match_already_has_referee`.
- `match_referees_delete_owner` is dropped (history is kept; unassign is `revoked`). Owner policies switch from `leagues.user_id` to `has_league_role(..., '{owner,admin}')`.

## Files to create / change

| Path | Action | Purpose |
|---|---|---|
| `supabase/migrations/<ts>_referee_role_and_assignment_states.sql` | create | enum, `user_capabilities`, columns, backfill, partial unique index, RPCs, helper changes, policies, cron for `expired` |
| `supabase/tests/referee_assignment_states.test.sql` | create | pgTAP |
| `supabase/tests/referee_link_rpcs.test.sql` | change | pending referee cannot start/push/submit; claim confirms |
| `supabase/CLAUDE.md`, `agent_docs/supabase-rls-rbac.md` | change | file map, referee role |

## Service API

None in this spec (S64).

## Controller API

None in this spec.

## l10n keys

None (no UI).

## Acceptance criteria

- [ ] Existing S86 rows become `confirmed`; every existing pgTAP file still passes except the intentional changes listed above.
- [ ] Assigning a user without the `referee` capability fails `not_a_referee`; a second active assignment fails `match_already_has_referee` (index and RPC).
- [ ] A `pending` referee can read the match but `start_match`, `push_match_live`, `submit_match_result` and `set_match_stats_status` raise `not_match_referee`.
- [ ] Confirm, decline, withdraw before the start, revoke and expiry follow the state table; a declined, expired or revoked slot can be assigned again.
- [ ] A QR claim by a user with the role creates `confirmed`; without the role it returns `{"error":"referee_role_required"}`, records no attempt, leaves the token claimable, and does not create the role.
- [ ] Switching the capability off declines pending and future confirmed assignments of that user.
- [ ] Admins (S56) can assign; viewers and strangers cannot.

## Tests to write

- `supabase/tests/referee_assignment_states.test.sql`: state machine, RLS matrix (owner, admin, viewer, stranger, pending referee, confirmed referee, anon), cron expiry function called directly

## Open questions

None. Decided 2026-12-09 (owner): the referee role comes only from self-declaration in the profile; a QR claim requires it and never creates it.

## Backtrack

- 2026-12-09 (owner requirements A, E): the original scope ("create `match_referees` with owner RLS") was delivered early by S86 phase A. This spec now adds the referee role, the confirmation states and the assignment RPCs on top of the S86 table. The S86 claim path keeps working and produces confirmed assignments.

## Done when

- [ ] Acceptance criteria above all checked
- [ ] `supabase db reset`, `supabase db lint`, `supabase test db` green
- [ ] No new user-facing strings
- [ ] `supabase/CLAUDE.md` and the agent docs updated
- [ ] Roadmap row status updated in `specification/roadmap.md`
- [ ] One PR for this spec only
