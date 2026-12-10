# S57 pgTAP tests for RLS and role helpers

**Status:** Draft | **Release:** v0.8.0 RBAC & invitations | **ID:** S57

**Depends on:** `2026-12-06_1335-rls-policies-rewrite.md`

## TLDR

NEXT PHASE (after parity). Backend change: this is the first release allowed to change the schema. Supersedes the polymorphic `resource_objects`/`user_roles` design in `docs/legacy/planning/v0.4.0-rbac-monetization-plan.md`; the owner chose `league_members`. pgTAP suite pinning the whole permission matrix for roles owner/admin/viewer/stranger/anon across leagues, teams, matches, members, RPCs and the standings view.

## Goal

Regression net for every policy change.

## Non-goals

- No application code.

## Legacy behaviour reference

See [`docs/legacy/behaviour-inventory.md`](../docs/legacy/behaviour-inventory.md) (search the ids below).

- DB-RLS visibility matrix; S49 Dart-level tests stay as client integration checks.

## Files to create / change

| Path | Action | Purpose |
|---|---|---|
| `supabase/tests/rls_matrix.test.sql` | create | table-driven assertions with `set local role` and `request.jwt.claims` |
| `supabase/tests/rpc_permissions.test.sql` | create | schedule RPC |
| `.github/workflows/db-tests.yml` | create | `supabase test db` |

## Service API

None in this spec.

## Controller API

None in this spec.

## l10n keys

None new (reuse existing keys; no hardcoded strings).

## Acceptance criteria

- [ ] Every role x table x operation cell of the documented matrix has an assertion.
- [ ] CI job runs `supabase test db` on PRs touching `supabase/`.
- [ ] Tests fail if a policy is dropped (negative checks).

## Tests to write

- `supabase/tests/*.sql`: all green in CI

## Open questions

None.

## Done when

- [ ] Acceptance criteria above all checked
- [ ] `flutter analyze` clean and `flutter test` green
- [ ] New strings present in both ARB files, `flutter gen-l10n` run, no hardcoded user-facing strings
- [ ] Relevant micro maps (`lib/**/AGENTS.md`) and `CLAUDE.md` updated if files/ownership changed
- [ ] Roadmap row status updated in `specification/roadmap.md`
- [ ] One PR for this spec only
