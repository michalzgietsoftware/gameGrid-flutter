# S55 Role helper SQL functions

**Status:** Done | **Release:** v0.8.0 RBAC & invitations | **ID:** S55

**Depends on:** `2026-12-06_1325-league-members-schema.md`

## TLDR

NEXT PHASE (after parity). Backend change: this is the first release allowed to change the schema. Supersedes the polymorphic `resource_objects`/`user_roles` design in `docs/legacy/planning/v0.4.0-rbac-monetization-plan.md`; the owner chose `league_members`. `security definer`, `stable`, `set search_path = ''` functions `is_league_member(league_id)`, `league_role(league_id)`, `has_league_role(league_id, roles league_role[])` used by policies (avoids recursive RLS on `league_members`).

## Goal

Reusable authorization predicates.

## Non-goals

- No policy changes.

## Legacy behaviour reference

See [`docs/legacy/behaviour-inventory.md`](../docs/legacy/behaviour-inventory.md) (search the ids below).

- DB-RLS visibility matrix.

## Files to create / change

| Path | Action | Purpose |
|---|---|---|
| `supabase/migrations/<ts>_role_helpers.sql` | create | functions + grants to `authenticated`, `anon` (anon returns false) |

## Service API

None in this spec.

## Controller API

None in this spec.

## l10n keys

None new (reuse existing keys; no hardcoded strings).

## Acceptance criteria

- [x] Functions return null/false for unauthenticated callers and never raise.
- [x] Called inside policies they do not recurse into `league_members` RLS.
- [x] Execute granted only to `authenticated` and `anon` as needed; `public` revoked.

## Tests to write

- `supabase/tests/role_helpers.test.sql`: pgTAP for owner, admin, viewer, stranger, anon

## Open questions

None.

## Done when

- [x] Acceptance criteria above all checked
- [x] `flutter analyze` clean and `flutter test` green
- [x] New strings present in both ARB files, `flutter gen-l10n` run, no hardcoded user-facing strings
- [x] Relevant micro maps (`lib/**/AGENTS.md`) and `CLAUDE.md` updated if files/ownership changed
- [x] Roadmap row status updated in `specification/roadmap.md`
- [x] One PR for this spec only

## Backtrack

- Migration `20261214130000_role_helpers.sql`; test `supabase/tests/role_helpers.test.sql` (29 assertions). The functions are `language sql`, `stable`, `security definer`, `set search_path = ''`.
- `has_league_role` returns false (never null) for a null league id, a null or empty role array and unauthenticated callers; `league_role` returns null in those cases.
- Gotcha for S56: the function `league_role(uuid)` shares its name with the enum type, so `league_role('<literal>')` is parsed as a cast and fails. Pass a uuid column or `'<id>'::uuid`.
- Open from S54 for S57: pgTAP gaps (archive user missing in profile deletion; replacement of the archive user's stale non-owner row).
