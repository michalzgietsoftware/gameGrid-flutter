# S122 League member management RPCs

**Status:** Draft | **Release:** v0.8.0 RBAC & invitations | **ID:** S122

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

- [ ] Only the owner can add, change and remove; admin, viewer, stranger and anon get `42501` (pgTAP matrix).
- [ ] The `owner` role can never be granted, changed or removed; the owner cannot leave.
- [ ] A member can leave; a non-member leaving gets a refusal.
- [ ] `list_league_members` hides `email` from an admin and from nobody else; a viewer and a stranger get a refusal.
- [ ] A direct `insert`/`update`/`delete` on `league_members` by every API role is still refused.
- [ ] The e-mail match is case-insensitive and ignores unconfirmed accounts; an unknown address gives `user_not_found`.
- [ ] Rate limit refuses the 21st add within an hour.
- [ ] Rollback SQL is in the PR description.

## Tests to write

- `supabase/tests/league_member_rpcs.test.sql`, `test/services/supabase_league_member_service_test.dart`

## Open questions

None. Decided 2026-12-14 (owner): shortened path, owner-only add of an existing user by e-mail; invitation e-mails stay in S59, S60, S62.

## Done when

The standard checklist; migration only added, never an edit of an applied one; the `Supabase deploy` approval stays with the owner and waits for the v0.7.0 sign-off.
