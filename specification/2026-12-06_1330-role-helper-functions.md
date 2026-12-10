# S55 Role helper SQL functions

**Status:** Draft | **Release:** v0.8.0 RBAC & invitations | **ID:** S55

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

- [ ] Functions return null/false for unauthenticated callers and never raise.
- [ ] Called inside policies they do not recurse into `league_members` RLS.
- [ ] Execute granted only to `authenticated` and `anon` as needed; `public` revoked.

## Tests to write

- `supabase/tests/role_helpers.test.sql`: pgTAP for owner, admin, viewer, stranger, anon

## Open questions

None.

## Done when

- [ ] Acceptance criteria above all checked
- [ ] `flutter analyze` clean and `flutter test` green
- [ ] New strings present in both ARB files, `flutter gen-l10n` run, no hardcoded user-facing strings
- [ ] Relevant micro maps (`lib/**/AGENTS.md`) and `CLAUDE.md` updated if files/ownership changed
- [ ] Roadmap row status updated in `specification/roadmap.md`
- [ ] One PR for this spec only
