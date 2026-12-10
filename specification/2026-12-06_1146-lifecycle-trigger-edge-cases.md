# S71 Lifecycle trigger edge cases (squash open questions)

**Status:** Done | **Release:** v0.5.0 Results & Standings | **ID:** S71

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
| `supabase/migrations/20261208120000_lifecycle_edge_cases.sql` | create | replace the lifecycle trigger function: compute the target status in one pass; `finished_at = greatest(now(), start_date + 1 second)`; use one date comparison (`start_date <= current_date`) in both trigger and cron (cron function already had it, unchanged) |
| `supabase/tests/lifecycle.test.sql` | change | add cases for the three quirks |

## Service API

None in this spec.

## Controller API

None in this spec.

## l10n keys

None new (reuse existing keys; no hardcoded strings).

## Acceptance criteria

- [x] Writing the last result of a PLANNED league with all matches finished yields FINISHED in one statement.
- [x] Finishing a league whose `start_date` is in the future does not raise `leagues_dates_logical`.
- [x] Trigger and cron agree on the day boundary (same predicate).
- [x] All existing lifecycle pgTAP cases still pass.

## Tests to write

- `supabase/tests/lifecycle.test.sql`: extended

## Open questions

- Owner confirmation: for a future `start_date`, should the league start immediately when the first result is entered (start_date moved to today) or should entering results be rejected? Default used: keep `start_date`, set `finished_at = greatest(now(), start_date)`. Parity-safe; the flutter client (S22) already tolerates it.

## Done when

- [x] Acceptance criteria above all checked
- [ ] `flutter analyze` clean and `flutter test` green (not run: no Dart file changed)
- [x] New strings present in both ARB files, `flutter gen-l10n` run, no hardcoded user-facing strings (N/A: no new strings)
- [x] Relevant micro maps (`lib/**/AGENTS.md`) and `CLAUDE.md` updated if files/ownership changed (`supabase/CLAUDE.md` file map updated; no lib map changed)
- [x] Roadmap row status updated in `specification/roadmap.md`
- [ ] One PR for this spec only (not yet: changes are uncommitted)

## Backtrack

- Deviation: `finished_at = greatest(now(), start_date + interval '1 second')` instead of `greatest(now(), start_date::timestamptz)`. With a future `start_date`, the literal form returns `start_date` itself, which fails `leagues_dates_logical` (`finished_at > start_date`), so the spec's own acceptance criterion would not hold. The one-second offset is applied always (harmless for past starts). Open-question default (keep `start_date`) is unchanged.
- Cron function `transition_planned_leagues_to_started` was not re-created: it already used `start_date <= current_date`, so only the trigger changed to match it. The trigger's day boundary moved from `now()` to `current_date`: a league whose `start_date` is later today (not midnight) starts on the next day's cron run or on its first finished result, not on the first scheduled-match write.
- Migration timestamp `20261208120000` (the spec's `<ts>`), the trigger keeps SECURITY INVOKER and `search_path = public`, and `updated_at`/version bump on every match write is kept as before.
- Test count: `lifecycle.test.sql` plan 13 -> 22 (quirks 1-3 cases added; the account-deletion assertion uses leagues of another owner so its expected count is unchanged).
