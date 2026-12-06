# S71 Lifecycle trigger edge cases (squash open questions)

**Status:** Draft | **Release:** v0.5.0 Results & Standings | **ID:** S71

**Depends on:** -

## TLDR

Backend hardening migration for three quirks found while squashing the migrations: (1) the lifecycle advances only ONE step per match write (PLANNED -> STARTED needs one write, STARTED -> FINISHED another), (2) finishing the last match of a league whose `start_date` is in the future violates `leagues_dates_logical` (`finished_at` < `start_date`), (3) the cron function compares `start_date <= current_date` while the match trigger uses `start_date <= now()`. Fix so entering results never fails with a constraint error and the status settles in one write.

## Goal

A result save always leaves the league in its correct final status, with consistent dates.

## Non-goals

- No change to lifecycle states or their meaning.
- No UI.

## Legacy behaviour reference

See [`docs/legacy/behaviour-inventory.md`](../docs/legacy/behaviour-inventory.md) (search the ids below).

- RULE-LIFECYCLE, `docs/legacy/migration-squash-report.md` (observed quirks), `supabase/tests/lifecycle.test.sql`.

## Files to create / change

| Path | Action | Purpose |
|---|---|---|
| `supabase/migrations/<ts>_lifecycle_edge_cases.sql` | create | replace the lifecycle trigger function: compute the target status in one pass; `finished_at = greatest(now(), start_date::timestamptz)`; use one date comparison (`start_date <= current_date`) in both trigger and cron |
| `supabase/tests/lifecycle.test.sql` | change | add cases for the three quirks |

## Service API

None in this spec.

## Controller API

None in this spec.

## l10n keys

None new (reuse existing keys; no hardcoded strings).

## Acceptance criteria

- [ ] Writing the last result of a PLANNED league with all matches finished yields FINISHED in one statement.
- [ ] Finishing a league whose `start_date` is in the future does not raise `leagues_dates_logical`.
- [ ] Trigger and cron agree on the day boundary (same predicate).
- [ ] All existing lifecycle pgTAP cases still pass.

## Tests to write

- `supabase/tests/lifecycle.test.sql`: extended

## Open questions

- Owner confirmation: for a future `start_date`, should the league start immediately when the first result is entered (start_date moved to today) or should entering results be rejected? Default used: keep `start_date`, set `finished_at = greatest(now(), start_date)`. Parity-safe; the flutter client (S22) already tolerates it.

## Done when

- [ ] Acceptance criteria above all checked
- [ ] `flutter analyze` clean and `flutter test` green
- [ ] New strings present in both ARB files, `flutter gen-l10n` run, no hardcoded user-facing strings
- [ ] Relevant micro maps (`lib/**/AGENTS.md`) and `CLAUDE.md` updated if files/ownership changed
- [ ] Roadmap row status updated in `specification/roadmap.md`
- [ ] One PR for this spec only
