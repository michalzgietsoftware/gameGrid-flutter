# S122 League member management RPCs

**Status:** Done | **Release:** v0.8.0 RBAC & invitations | **ID:** S122

**Depends on:** `2026-12-06_1335-rls-policies-rewrite.md`, `2026-12-06_1345-league-members-flutter-service.md`

## TLDR

`league_members` has no write policies (S56), so no role can be granted today. This spec adds the write path as four `security definer` RPCs and a read RPC: the owner adds an existing user to the league by e-mail address with the role admin or viewer, changes a role, removes a member; a non-owner member leaves a league on their own. This is the shortened path chosen by the owner on 2026-12-14: the members UI (S123) can ship before the invitation e-mails (S59, S60, S62), which are still needed for people without an account. The S58 client calls for `changeRole`, `remove` and `leave` are switched from direct table writes (refused by RLS) to these RPCs.

## Goal

The owner can give admin or viewer access to a person who already has an account, and the database enforces who may do what.

## Non-goals

- No invitation of people without an account, no e-mail sending (S59, S60, S62, S104).
- No ownership transfer and no way to grant the `owner` role (Backlog; S61 non-goal).
- No policy that lets API roles write `league_members` directly: the table keeps no write policy and no write grant.
- No referee or team manager roles (match scoped and `team_managers`, decision 0008).

## Legacy behaviour reference

NEW. Permission rules: `docs/rbac.md` (members rows), `agent_docs/supabase-rls-rbac.md`.

## Behaviour

All functions: `security definer`, `set search_path = ''`, schema-qualified, `execute` revoked from `public` and `anon`, granted to `authenticated`; every failure raises `42501` with a stable message so the client maps it.

- `add_league_member_by_email(p_league_id uuid, p_email text, p_role league_role) returns uuid`: caller must be owner (`not_league_owner`); `p_role` must be `admin` or `viewer` (`role_not_grantable`); the e-mail is trimmed and compared case-insensitively with `auth.users.email` of confirmed users; unknown address raises `P0002 user_not_found`; the user already a member raises `P0001 already_member`; inserts the row and returns the user id. The reason an address cannot be added is visible to the owner only (account enumeration is limited to authenticated owners of a league; record the risk in the Backtrack and rate limit: at most 20 calls per owner per hour, counted in a small table or `app_config`, refused with `rate_limited`).
- `change_league_member_role(p_league_id uuid, p_user_id uuid, p_role league_role)`: owner only; target must be a member and not the owner (`owner_row_locked`); `p_role` admin or viewer.
- `remove_league_member(p_league_id uuid, p_user_id uuid)`: owner only; the owner row cannot be removed.
- `leave_league(p_league_id uuid)`: any member except the owner (`owner_cannot_leave`); removes the caller's own row.
- `list_league_members(p_league_id uuid) returns table(user_id uuid, role league_role, full_name text, email text, joined_at timestamptz)`: owner and admin only; `email` is filled for the owner and null for an admin (an admin sees names, not addresses); sorted owner first, then admin, then viewer, then by name. `full_name` comes from `profiles`.
- Concurrency: the league row is locked `for update` while a role changes, so two owner actions cannot interleave.
- Profile deletion keeps working (the S54 trigger, `app.archiving_profile` bypass).

## Files to create / change

| Path | Action | Purpose |
|---|---|---|
| `supabase/migrations/<ts>_league_member_rpcs.sql` | create | the five functions, grants, the rate limit store |
| `supabase/tests/league_member_rpcs.test.sql` | create | pgTAP: every function x anon, stranger, viewer, admin, owner; error codes; owner row locked; case-insensitive e-mail; rate limit; `email` hidden from admin; no direct table write still refused |
| `lib/services/supabase/supabase_league_member_service.dart` | change | `list`, `changeRole`, `remove`, `leave` call the RPCs; new `addByEmail` |
| `lib/services/league_member_service.dart` | change | `addByEmail(leagueId, email, role)`; `LeagueMember` gains `fullName` and `email` from `list_league_members` |
| `lib/models/league_member.dart` | change | `fullName`, `joinedAt` |
| `test/services/supabase_league_member_service_test.dart`, `test/fakes/fake_league_member_service.dart` | change | RPC calls, fake |
| `docs/rbac.md`, `agent_docs/supabase-rls-rbac.md`, `supabase/CLAUDE.md`, `supabase/tests/README.md`, `agent_docs/error-codes.md`, folder `CLAUDE.md` files | change | docs rule |

## Service API

```dart
abstract class LeagueMemberService {
  Future<Result<List<LeagueMember>>> list(String leagueId);              // list_league_members
  Future<Result<void>> addByEmail(String leagueId, String email, LeagueRole role);
  Future<Result<void>> changeRole(String leagueId, String userId, LeagueRole role);
  Future<Result<void>> remove(String leagueId, String userId);
  Future<Result<void>> leave(String leagueId);
}
```

## Controller API

None in this spec.

## l10n keys

None in this spec (messages are added with the UI in S123; the service maps the error codes to existing `AppError` kinds and new codes `userNotFound`, `alreadyMember`, `ownerRowLocked`, `rateLimited` in `lib/domain/app_error.dart` without texts).

## Acceptance criteria

- [x] Only the owner can add, change and remove; admin, viewer, stranger and anon get `42501` (pgTAP matrix).
- [x] The `owner` role can never be granted, changed or removed; the owner cannot leave.
- [x] A member can leave; a non-member leaving gets a refusal.
- [x] `list_league_members` hides `email` from an admin and from nobody else; a viewer and a stranger get a refusal.
- [x] A direct `insert`/`update`/`delete` on `league_members` by every API role is still refused.
- [x] The e-mail match is case-insensitive and ignores unconfirmed accounts; an unknown address gives `user_not_found`.
- [x] Rate limit refuses the 21st add within an hour.
- [x] Rollback SQL is in the PR description.

## Tests to write

- `supabase/tests/league_member_rpcs.test.sql`, `test/services/supabase_league_member_service_test.dart`

## Open questions

None. Decided 2026-12-14 (owner): shortened path, owner-only add of an existing user by e-mail; invitation e-mails stay in S59, S60, S62.

## Done when

The standard checklist; migration only added, never an edit of an applied one; the `Supabase deploy` approval stays with the owner and waits for the v0.7.0 sign-off.

## Backtrack

Implementation (branch `feat/s122-league-member-rpcs`): migration `20261214180000_league_member_rpcs.sql`, pgTAP `supabase/tests/league_member_rpcs.test.sql` (97 assertions: 45 matrix cells, 52 others), Dart service, model, error mapper, fake and tests.

- Error vocabulary beyond the spec: `role_not_grantable` (42501, add and change with a role other than admin or viewer, including `owner`), `not_league_admin` (42501, list by a viewer, stranger or anon), `not_league_member` (42501, leave by a non-member; the spec named only the owner refusal), `member_not_found` (P0002, change or remove of a user who is not a member; the spec named no code, the client maps it to NotFound, the same as the S58 zero-row rule).
- `rate_limited` is SQLSTATE 42501 (the spec says every refusal is 42501 and names no other code). The client maps it by message.
- Client kinds: `ConflictKind.userNotFound`, `alreadyMember`, `ownerRowLocked` and `rateLimited` in `lib/domain/app_error.dart`, with no texts. `app_error_message.dart` maps `userNotFound` to the generic not-found text and the other three to the generic conflict text, until S123. `mapLeagueMemberRpcError` (error_mapper.dart) reads the raised message first, because `already_member` shares P0001 with other triggers and 42501 covers every refusal. Owner-only refusal from `leave` (`owner_cannot_leave`) is Forbidden, not a conflict kind.
- E-mail lookup: trimmed, lower-cased, confirmed accounts only (`email_confirmed_at is not null`). Two confirmed accounts that differ only by case give `user_not_found` (ambiguous, never one of them picked).
- Owner actions (add, change, remove) lock the league row `for update` right after the owner check. Leave does not lock: no owner change exists, so nothing can interleave with it. The lock itself is checked in pgTAP by the function source only (`for update` in add, change and remove); a two-session test is not possible in pgTAP.
- Retention and bound of the rate-limit store: `add_league_member_by_email` deletes rows older than one hour on each call; the store holds at most the adds of the last hour. The owner row cascades on profile deletion. The store has RLS on, no policy and all privileges revoked from public, anon and authenticated; service_role keeps the platform default (the functions need no grant to it).
- Rate limit scope: 20 attempts per owner per hour, counted across all of the owner's leagues. The count row is written after the owner and role checks pass and before the lookup. Every attempt past those checks is counted whatever its outcome (`added`, `user_not_found`, `already_member`), so failing probes count too (superseded the earlier rule that a raise rolled back its row; see the deviation below).
- Deviation (owner decision, option (a) of the account enumeration risk below): `add_league_member_by_email` returns `table(result text, user_id uuid)` instead of `uuid`, and `user_not_found` and `already_member` are returned as results, not raised (the spec's `P0002 user_not_found` and `P0001 already_member`). `result` is `added` (user_id set), `user_not_found` (user_id null) or `already_member` (user_id null). Reason: a raised probe rolled back its own count row, so the limit never bounded probes. The 42501 refusals (`not_league_owner`, `role_not_grantable`, `rate_limited`) still raise; they come before the count row, so nothing is lost by raising them. The client keeps `addByEmail` as `Future<Result<void>>`: `added` is Ok, `user_not_found` and `already_member` are `Conflict` as before.
- Lookup hardening (owner review): a blank or whitespace-only address is `user_not_found` (counted). Accounts with `banned_until` in the future or `deleted_at` set are not matched, so they give `user_not_found`. Both have pgTAP assertions in `league_member_rpcs.test.sql`.
- Rollback SQL: the drop statements use the argument types only, so the new return type does not change them.
- Account enumeration (risk, accepted for v0.8.0 with the owner): an authenticated league owner can learn whether an e-mail address has a confirmed account, through `user_not_found` against `already_member` or a success. Mitigations in place: only owners of a league can call it (the owner row, checked by `has_league_role`); only confirmed accounts match, and nothing else about the account is returned (no e-mail, no profile name, the user id only after a success); the 20-per-hour limit on every attempt past the owner and role checks; the answer goes to the caller only. Residual gap (closed by the deviation above): a failing probe was not rate limited, because a raise cannot persist its own row. Options were (a) return a result code instead of raising for user_not_found (taken, owner decision), (b) a limit at the Auth or edge layer, (c) accept.
- `list_league_members`: `email` is filled for the owner on every row, null for an admin (admin is not refused). Sort: owner, admin, viewer, full name (nulls last), user id.
- `change_league_member_role` and `remove_league_member` return `void`; the `leave_league` result is `void`. Matrix and error assertions are in `league_member_rpcs.test.sql`.
- Model: `LeagueMember` gains `fullName` and `joinedAt`; `email` is set only from the RPC for the owner. The S58 `LeagueMemberService.list` query (table select) is replaced by the RPC; the S58 Backtrack line "writes have no client path" is superseded by this spec.
- Existing suites: `rls_matrix.test.sql` and `rpc_permissions.test.sql` counts were not changed, because no policy and no league-RPC catalogue entry changed; `league_members_schema` and `rls_league_members` still pass unchanged (profile deletion and the owner trigger keep working).
- Rollback SQL (drop the five functions and `league_member_add_attempts`): `/tmp/claude-1000/-home-zgietmt-Documents-Development-gameGrid-flutter/d5513db4-9359-4c89-a6a1-2446e2115c65/scratchpad/s122_rollback.sql`. Applied on the local stack, which was then reset with `supabase db reset`. It is also attached to the PR description.
