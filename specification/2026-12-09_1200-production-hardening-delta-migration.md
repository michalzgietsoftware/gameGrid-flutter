# S89 Production hardening delta migration (legacy to squashed baseline)

**Status:** Approved | **Release:** v0.7.0 Parity hardening (e2e, polish, cutover) | **ID:** S89

**Depends on:** `2026-12-06_1320-cutover-deploy-and-rollback.md`, `2026-12-06_1300-rls-visibility-integration-tests.md`

## TLDR

The hosted project still runs the 13 legacy migrations. The squashed baseline (decision [0007](../docs/decisions/0007-security-gaps-closed-by-squashed-migrations.md)) carries eight intentional hardening changes that the hosted schema does not have (`docs/legacy/migration-squash-report.md`, "Behaviour changes"). Repairing the migration history does not apply them. This spec adds one new forward migration, `20260601000000_production_hardening_delta.sql`, that turns a legacy schema into the baseline's final state. The baseline files are not edited. The delta runs after the history repair and before the S86 migrations, and it is proven on a scratch copy of the production schema before anyone touches production.

## Goal

After the cutover, the production schema equals the schema that `supabase/migrations/` defines (with the decision 0007 fixes present), and the S86 migrations sit on top of the hardened objects.

## Non-goals

- No edit of `20260101000000` to `20260101000300` or of any applied migration (`supabase/CLAUDE.md`).
- No data change: the delta contains no `insert`, `update` or `delete` on user tables. Existing rows stay as they are.
- No change to `20260101000400_system_users_guard.sql` and no change to the S86 migrations.
- No Dart code, no l10n, no app behaviour change.
- Nothing runs against a hosted project from this spec. The owner runs the production steps in `docs/cutover-runbook.md` (steps 9 to 11 before 2026-12-09; since then steps 2 and 3 of the rewritten runbook, see Backtrack).
- No change to decision 0007 (an owner decision; see Open questions).

## Legacy behaviour reference

NEW (schema hardening, no legacy behaviour is ported). Sources: `docs/legacy/migration-squash-report.md`, "Behaviour changes" 1 to 8 and "Bugs / security smells" 1 to 8. Q-06 and Q-07 (behaviour inventory) are the security gaps behind items 1 to 3.

## Source of the "before" state

The 13 legacy migration files are not in this repository (they are in the legacy project, path in the squash report). The "before" state that matters is the production schema, which may differ from the files. The owner dumps it read-only (owner step, not run by an agent):

```bash
supabase db dump --remote --schema public -f <OUTSIDE_REPO>/prod_schema.sql
```

The file stays outside the repository (it is a schema dump with project details).

## Files to create / change

| Path | Action | Purpose |
|---|---|---|
| `supabase/migrations/20260601000000_production_hardening_delta.sql` | create | Forward delta from the legacy schema to the baseline's final state: view option, function security, search path and ACL, cron command text, RLS policy set, `handle_profile_deletion` and the audit function body, dropped constraint and index. Idempotent statements only. Header comment names the squash-report items it implements. |
| `supabase/tests/production_hardening_delta.test.sql` | create | pgTAP checks of the eight behaviour changes on the migrated schema (view option, `prosecdef` and `proconfig`, EXECUTE grants, cron command, policy names, matches team check, dropped objects absent). |
| `specification/roadmap.md`, `specification/dependency-graph.md`, `specification/README.md` | change | Registration (S89 row, node and edges, exception list for the backend freeze). |

How the delta is written: the SQL from `supabase db diff --from <legacy-dump-url> --to migrations` (or from a scratch database restored from the dump) is review input only. The CLI documents that explicit `--from`/`--to` output is not a portable apply script, so the migration is written by hand from that diff, with `create or replace`, `drop ... if exists`, `alter ... if exists`, and `cron.alter_job` or a guarded `cron.schedule` for the job.

## Service API

None.

## Controller API

None.

## l10n keys

None.

## Acceptance criteria

- [x] The file is `supabase/migrations/20260601000000_production_hardening_delta.sql`. Its version sorts after `20260101000400_system_users_guard.sql` and before `20261208120000_lifecycle_edge_cases.sql` (check: `ls supabase/migrations | sort`). Reason: `20261208120000` replaces `update_league_status_from_matches` (the lifecycle function), and the S86 `create or replace` statements assume the `search_path` pins and ACLs that the delta sets. An applied-later delta would overwrite that replacement with the legacy body.
- [x] No baseline file changed: `git diff <base> -- supabase/migrations/20260101000000_schema.sql supabase/migrations/20260101000100_functions_triggers_views.sql supabase/migrations/20260101000200_rls.sql supabase/migrations/20260101000300_cron.sql` is empty for the commit that adds the delta.
- [x] The delta contains no DML at all (no `insert`, `update` or `delete` statement; grep check on the file). Function and policy definitions are DDL and allowed.
- [x] Each of the eight squash-report behaviour changes is present in the file (review checklist in the PR: item 1 view option, item 2 two functions, item 3 ACL and cron command, item 4 and 5 policies, item 6 `handle_profile_deletion` and the audit body, item 7 two dropped objects, item 8 `search_path` on every function).
- [x] Scratch gate A (legacy plus delta equals baseline): a scratch database restored from `prod_schema.sql`, with the delta applied, has no schema difference from a scratch database built from the four baseline files (`supabase db diff --from <baseline-scratch-url> --to <legacy-plus-delta-scratch-url> --schema public` prints nothing). Scratch means a local throwaway Postgres (`<SCRATCH_DB_URL>`), never a hosted host.
- [x] Scratch gate B (idempotent): applying the delta a second time to scratch A and to a database where the baseline already ran (`supabase db reset` on the local stack) raises no error and changes no object (the schema diff before and after the second run is empty).
- [x] pgTAP: `supabase db reset` then `supabase test db` (CI `supabase.yml`) is green with the new test file; the same test file is green on scratch A (run with `pg_prove` against `<SCRATCH_DB_URL>`, since `supabase test db` targets only local or `--remote`).
- [x] `scripts/check_specs.sh` passes; this spec is in `roadmap.md` (v0.7.0 table) and in `dependency-graph.md` (node and edges from S53 and S49).
- [ ] Owner, after the from-zero recreate (runbook step 3, not run by an agent; changed 2026-12-09, see Backtrack): `supabase db diff --remote --schema public` prints nothing and the cron job shows `select public.transition_planned_leagues_to_started();`. On a from-zero database this checks the whole migration set, not the delta's legacy upgrade.
- [ ] ~~Owner, before the push (runbook step 9.2, read-only): the same cron query shows the legacy command `select transition_planned_leagues_to_started();`. Any other text stops the cutover.~~ Obsolete 2026-12-09: there is no legacy schema to check (Backtrack).

## Tests to write

- `supabase/tests/production_hardening_delta.test.sql`: pgTAP. Checks: `league_standings` has `security_invoker=true`; `generate_league_schedule` and `transition_league_status_safe` are `prosecdef = false` with a `search_path` setting; `transition_planned_leagues_to_started()` is not executable by `anon` or `authenticated`; the cron job command is `select public.transition_planned_leagues_to_started();`; the policy names of the merged set exist and the old duplicates do not; `handle_profile_deletion` is `prosecdef = true`; `leagues_status_transition_valid` and `idx_leagues_version` do not exist.

## Backtrack

- Scratch gate run locally, not on a production dump (none exists yet). "Before" = the 13 legacy migrations from git history (`git show b023e72^:supabase/migrations/...`) applied to a throwaway `supabase/postgres:17.12.0.000` container with seed rows (user, league, two teams, match); "after" = legacy + `20260101000400` + delta (twice) + the S86 files. Compared with `pg_dump --schema-only --schema=public` (lines `\restrict`/`\unrestrict` removed) against the local stack: no difference, second apply changes nothing, row counts unchanged, cron command equal, every `supabase/tests/*.test.sql` passes on the scratch copy (run with `psql`, `pg_prove` is not installed; the scratch `auth.users` needed a `banned_until` column and the image's old `auth.uid()` was replaced by the local stack's definition). The gate script lives outside the repository; the owner repeats gate A and B on the real dump (hitl-todo, runbook step 11.1).
- Extra statements (needed for gate A, since a dump includes comments): `comment on index/trigger ... is null` for 12 legacy-only objects. Verifier minor, not fixed: these raise an error if an object is missing in the production schema (the migration then rolls back cleanly); the owner checks this against the dump diff (runbook step 9).
- pgTAP file counts policies (16) instead of comparing a set, because later migrations add more policies.
- The owner items (diff on the real remote, cron query before and after) stay unticked.
- **Production purpose dropped (2026-12-09, docs only; no hosted or production action).** Owner decision [0016](../docs/decisions/0016-greenfield-production-deploy.md): the hosted database is unused and is recreated from zero from `supabase/migrations/`. The delta's production purpose, upgrading a legacy-shaped database to the baseline, no longer applies. The migration file stays: it is in the repository, the applied-migration rule forbids editing or removing it (`supabase/CLAUDE.md`), and on a database built from the baseline it is idempotent and changes nothing (scratch gate B and every local `supabase db reset` prove it). The `comment on ... is null` statements of the second Backtrack item target objects that the baseline also creates, so they do not fail on a from-zero database (proven by every local reset and the CI `supabase.yml` job). Closed as obsolete, with no owner action: Open question 1 (production dump), Open question 2 (apply window), Open question 4 (decision 0007 amendment: 0007 is true again, because production is rebuilt from the repo), Open question 5 (audit body checked against the dump diff), the owner scratch gate on the real dump, and the pre-push cron query (acceptance, struck through). The post-push acceptance item is reworded to the from-zero check of runbook step 3. Open question 3 (timestamp) stays answered by its default. The hitl-todo items for S89 are removed.

## Open questions

*Questions 1, 2, 4 and 5 are obsolete since 2026-12-09 (Backtrack, decision 0016); kept as history.*

1. **Dump source (owner).** Default: a production dump taken by the owner with `supabase db dump --remote --schema public`, outside the repository. The legacy files are not copied into this repository. The dump, not the legacy files, is the "before" state.
2. **Apply window (owner).** Default: apply the delta inside the freeze, in the same session as runbook steps 10 and 11, after the scratch gate passed. The history repair must not be left without the delta.
3. **Timestamp (owner).** `20260601000000` is a sequence key below `20261208120000`, not the creation date (2026-12-09 would sort after the S86 files, which is wrong). Default: keep it. Any value between the two bounds works.
4. **Decision 0007 (owner).** Decision 0007 says "No hardening migration specs remain". That holds for the repository, not for production. Default: this spec stands for production and decision 0007 is left unchanged; the owner amends or supersedes it.
5. **Audit function body (owner).** Squash item 6 changes the body of `handle_audit_fields` (it honours the transaction-local flag `app.archiving_profile`); the signature and `security definer` stay as in the baseline. Default: included in the delta and listed as E6 in the runbook; the owner confirms it against the dump diff.

## Done when

- [ ] Acceptance criteria above all checked (owner items marked as owner are checked by the owner)
- [ ] `supabase db reset` and `supabase test db` green locally
- [ ] `scripts/check_specs.sh` green; roadmap row and dependency graph updated
- [ ] `dart format .`, `flutter analyze` unaffected (no Dart change)
- [ ] One PR for this spec only
