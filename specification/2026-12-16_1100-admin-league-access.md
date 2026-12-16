# S133 League members (admin, viewer) can open the league page

**Status:** Done | **Release:** v0.8.1 Teams core | **ID:** S133

**Depends on:** `2026-12-06_1358-members-tab-without-invitations.md`, `2026-12-06_1345-league-members-flutter-service.md`

## TLDR

Bug (owner report, 2026-12-16): a member with role admin (not owner) sees the league on the dashboard but cannot open its page ("league not found"). The Members tab for admins (S123) is therefore unreachable.

## Cause (confirmed by reading the code)

- RLS is fine. `leagues_select` (migration `20261214140000_rls_league_members`) allows `is_public or is_league_member(id) or user_id = auth.uid()`, so every member can read the league row, and `leagues_update` allows owner and admin.
- The dashboard list (`SupabaseLeagueService.listMine`) joins the caller's membership row (`league_members!inner(user_id)`, S58), so member leagues appear there.
- The league page loads the league with `LeagueService.getMine` -> `SupabaseLeagueService.getMine`, which still filters `.eq('user_id', me)` (the legacy owner column). For an admin or viewer the query returns zero rows, PGRST116 is mapped to NotFound, and the page shows the not-found view.
- Second effect: `getMine` selects no membership embed, so `League.myRole` is null and the page falls back to `LeagueRole.owner` (`league_detail_page.dart`). Even with the filter removed, an admin would be shown as owner.
- `setPublic` has the same owner filter, although `leagues_update` lets an admin change visibility. `archive`, `delete` and the status/archive state reads stay owner-only on purpose (owner-only in the permission matrix).

## Goal

1. `getMine` returns the league for any member (owner, admin, viewer), with the caller's role in `League.myRole`.
2. A non-member (including a stranger reading a public league) still gets NotFound from `getMine`.
3. `setPublic` works for an admin (RLS decides), as in `docs/rbac.md`.

## Non-goals

- No migration: RLS already allows the reads and writes.
- No change to archive and delete (owner only).
- No change to the public read path (`getPublic`).

## Behaviour

- `getMine`: `select('*,league_members!inner(user_id,role)')`, `.eq('id', leagueId)`, `.eq('league_members.user_id', me)`, `.single()`. The inner join keeps only leagues where the caller has a membership row, and the embedded row gives `myRole` (parsed by `League.fromJson`).
- `setPublic`: remove the `user_id` filter; keep `id` filter and `.select().single()` (no row -> NotFound).
- `League.fromJson` must keep ignoring the `league_members` embed when it is absent (other callers).

## Files to create / change

| Path | Action | Purpose |
|---|---|---|
| `lib/services/supabase/supabase_league_service.dart` | change | `getMine` via membership with role; `setPublic` without owner filter; doc comments |
| `lib/services/league_service.dart` | change | doc comment of `getMine` / `setPublic` (any member / owner and admin) |
| `test/services/supabase_league_service_test.dart` (and `supabase_league_set_public_test.dart`) | change | request shape, `myRole` parsing for owner/admin/viewer, NotFound for no row; `setPublic` has no `user_id` filter |
| `docs/rbac.md` | change | remove the note that no non-owner member can reach the league page |
| `specification/roadmap.md`, `specification/dependency-graph.md` | change | register S133 |

## Acceptance criteria

- [x] `getMine` sends no `user_id` filter on `leagues`; it filters the embedded membership row by the caller and returns `myRole` for owner, admin and viewer. (`supabase_league_service_test.dart`)
- [x] A league the caller is not a member of is NotFound. (`supabase_league_service_test.dart`, PGRST116 case)
- [x] An admin opening the league page sees it with the admin tab set (Members tab visible, member management controls hidden), not the owner set. (`league_detail_page_test.dart`, admin case)
- [x] `setPublic` has no `user_id` filter; no row is NotFound. (`supabase_league_set_public_test.dart`)
- [x] Existing owner flows are unchanged; tests updated; `flutter analyze`, `flutter test`, `scripts/check_specs.sh`, `scripts/audit_claude_md.sh` pass.

## Backtrack

- Test fake: `FakeLeagueService.getMine` also returns a league whose `myRole` is set (the fake had owner-only lookup, so the admin page case could not load). `_ownedById` was removed as unused. Not in the Files table.
- Page test: the admin case is one test in `league_detail_page_test.dart` (Members tab shown, no `Add member`), as the spec allows when cheap.
- `lib/pages/league/league_detail_page.dart` and `lib/services/supabase/` comments may still say "getMine filtered by user_id" (the S69 `canCorrectResults` comment). Left unchanged: not in the Files table; the behaviour is unaffected.

## Done when

- [x] Acceptance criteria above all checked; roadmap row Done
- [ ] One PR linking this spec
