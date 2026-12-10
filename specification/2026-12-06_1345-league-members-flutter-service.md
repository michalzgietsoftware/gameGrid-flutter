# S58 Flutter model and service for league members

**Status:** Draft | **Release:** v0.8.0 RBAC & invitations | **ID:** S58

**Depends on:** `2026-12-06_1335-rls-policies-rewrite.md`, `2026-12-06_1025-league-model-and-service.md`

## TLDR

NEXT PHASE (after parity). Backend change: this is the first release allowed to change the schema. Supersedes the polymorphic `resource_objects`/`user_roles` design in `docs/legacy/planning/v0.4.0-rbac-monetization-plan.md`; the owner chose `league_members`. `LeagueMember` model, `LeagueMemberService` (list, change role, remove, leave), `League.myRole`, dashboard listing leagues where the user is a member (not only owner), and `LeagueRules` extended with roles.

## Goal

Client data layer for roles; existing owner screens keep working.

## Non-goals

- No role-management UI (S61), no invitations (S59-S62).

## Legacy behaviour reference

See [`docs/legacy/behaviour-inventory.md`](../docs/legacy/behaviour-inventory.md) (search the ids below).

- SCR-DASHBOARD (list = own leagues in old app), S18, S22.

## Files to create / change

| Path | Action | Purpose |
|---|---|---|
| `lib/models/league_member.dart` | create | `LeagueMember {userId, email?, role}` |
| `lib/models/league.dart` | change | `myRole` |
| `lib/services/league_member_service.dart` | create | interface |
| `lib/services/supabase/supabase_league_member_service.dart` | create | impl |
| `lib/services/supabase/supabase_league_service.dart` | change | `listMine` joins `league_members` instead of `eq('user_id')` |
| `lib/domain/league_rules.dart` | change | role-aware rules |

## Service API

```dart
abstract class LeagueMemberService {
  Future<Result<List<LeagueMember>>> list(String leagueId);
  Future<Result<void>> changeRole(String leagueId, String userId, LeagueRole role);
  Future<Result<void>> remove(String leagueId, String userId);
  Future<Result<void>> leave(String leagueId);
}
```

## Controller API

None in this spec.

## l10n keys

None new (reuse existing keys; no hardcoded strings).

## Acceptance criteria

- [ ] `listMine` returns leagues where the user is a member and not archived.
- [ ] Rules: only owner can delete/archive/manage owners; admin can change teams/schedule/results; viewer sees no mutation controls.
- [ ] Fake service updated; all prior controller tests still pass.

## Tests to write

- `test/services/supabase_league_member_service_test.dart`: queries
- `test/domain/league_rules_roles_test.dart`: role x action matrix

## Open questions

None.

## Done when

- [ ] Acceptance criteria above all checked
- [ ] `flutter analyze` clean and `flutter test` green
- [ ] New strings present in both ARB files, `flutter gen-l10n` run, no hardcoded user-facing strings
- [ ] Relevant micro maps (`lib/**/AGENTS.md`) and `CLAUDE.md` updated if files/ownership changed
- [ ] Roadmap row status updated in `specification/roadmap.md`
- [ ] One PR for this spec only
