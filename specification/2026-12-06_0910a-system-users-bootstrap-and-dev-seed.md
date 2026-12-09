# S72 System users bootstrap and dev-only seed

**Status:** Done | **Release:** v0.1.0 Foundation | **ID:** S72

**Depends on:** -

## TLDR

Squash open question: the baseline migration inserts rows into `auth.users` (system user `...0001`, archive user `...0002`). On hosted Supabase that works for the `postgres` role but it is brittle. Decision: the two rows are STRUCTURAL (the archive user receives data of deleted accounts via `handle_profile_deletion`, the system user owns audit columns of seeded rows), so they must exist in every environment and stay in a migration, but as an idempotent, guarded block that cannot be used to log in. All demo/test data (test users, sample leagues) lives ONLY in `supabase/seed.sql`, which runs on `supabase db reset` locally and never on hosted projects.

## Goal

Make auth.users seeding safe on hosted Supabase and keep dev-only data out of migrations.

## Non-goals

- No change to the schema or RLS.
- No test data in migrations.
- No change to how users sign up.

## Legacy behaviour reference

See [`docs/legacy/behaviour-inventory.md`](../docs/legacy/behaviour-inventory.md) (search the ids below).

- Squash report open question "seeding auth.users in a migration on hosted Supabase"; `supabase/migrations/20260101000000_schema.sql` (system and archive user rows), `handle_profile_deletion`.

## Files to create / change

| Path | Action | Purpose |
|---|---|---|
| `supabase/migrations/<ts>_system_users_guard.sql` | create | a NEW timestamped migration (applied baseline is never edited): guarded `do $$` block `insert ... on conflict do nothing`, sets `banned_until = 'infinity'` and no password so neither user can sign in |
| `supabase/seed.sql` | create | DEV ONLY: two test users with known passwords, one league per status, teams, matches; header comment states it never runs on hosted projects |
| `supabase/tests/system_users.test.sql` | create | pgTAP: both rows exist, are banned, cannot be used as `created_by` by clients, deletion of a normal user reassigns data to the archive user |
| `supabase/CLAUDE.md` | change | document seed.sql and the guard |

## Service API

None in this spec.

## Controller API

None in this spec.

## l10n keys

None new (reuse existing keys; no hardcoded strings).

## Design notes

Decision (2026-12-06): system/archive users stay in migrations (required in production), guarded and idempotent; everything else is dev-only seed. If the owner prefers creating the two users through the Supabase Admin API at cutover, this spec is replaced by a runbook step in S53.

## Acceptance criteria

- [x] `supabase db reset` from zero creates the system and archive users exactly once (re-running the guarded block changes nothing).
- [x] The block runs on a project where `auth.users` has extra Supabase columns without error (inserts only `id`, `email`, `banned_until`).
- [x] `supabase/seed.sql` contains the only test credentials in the repo; CI `db reset` loads it; no seed file is referenced by deploy workflows.
- [x] Account deletion still works (pgTAP in `supabase/tests/system_users.test.sql`).

## Tests to write

- `supabase/tests/system_users.test.sql`

## Open questions

- The production project recorded the 13 legacy migrations; reconciling history with the squashed baseline (`supabase migration repair`) is a cutover step in S53, not here. *2026-12-09:* obsolete; the hosted database is recreated from zero from `supabase/migrations/`, so no legacy history is reconciled (decision `docs/decisions/0016-greenfield-production-deploy.md`, S53 Backtrack 9). The guard migration `20260101000400` creates the system users on the recreated database.

## Done when

- [x] Acceptance criteria above all checked
- [x] `flutter analyze` clean and `flutter test` green
- [x] New strings present in both ARB files, `flutter gen-l10n` run, no hardcoded user-facing strings
- [x] Relevant micro maps (`lib/**/AGENTS.md`) and `CLAUDE.md` updated if files/ownership changed
- [x] Roadmap row status updated in `specification/roadmap.md`
- [ ] One PR for this spec only

## Backtrack

Deviations from this spec made during implementation (date 2026-12-07):

- The guard also re-bans the baseline rows (`banned_until` distinct from `infinity`) and upserts the two profiles (`full_name`), because the signup trigger would otherwise name the system user 'user'.
- The system user gets the email `system@example.com` (the baseline gave it none); the archive row keeps `archive@example.com`.
- `seed.sql` sets the six GoTrue token columns to empty strings (otherwise password login returns a 500) and creates all seed leagues as private, because existing pgTAP tests count public rows globally.
- Guard not tested on a real hosted project, only locally via `supabase db reset`.
