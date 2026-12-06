# S41 Standings refresh after results (revision-based)

**Status:** Draft | **Release:** v0.5.0 Results & Standings | **ID:** S41

**Depends on:** `2026-12-06_1215-standings-table-ui.md`, `2026-12-06_1155-set-by-set-result-dialog.md`

## TLDR

Make standings and the schedule update right after a result is saved (shared `LeagueRevision` notifier) and add pull-to-refresh. Realtime subscription is NOT part of this spec (decided 2026-12-06: Backlog item "Realtime standings").

## Goal

Match the old invalidate-on-save behaviour.

## Non-goals

- No push notifications.
- No Supabase Realtime and no `supabase_realtime` publication change (Backlog).

## Legacy behaviour reference

See [`docs/legacy/behaviour-inventory.md`](../docs/legacy/behaviour-inventory.md) (search the ids below).

- TAB-STANDINGS ('no live updates; invalidation after save'), README 'Supabase Realtime post-MVP', `useScheduleTab` (invalidates standings and league detail on save).

## Files to create / change

| Path | Action | Purpose |
|---|---|---|
| `lib/controllers/league_revision.dart` | create | `ValueNotifier<int>` bumped by result submission, schedule generation, team changes; tabs listen |
| `lib/pages/league/league_detail_page.dart` | change | provide revision; reload league header on bump (status may flip PLANNED -> STARTED) |

## Service API

None in this spec.

## Controller API

None in this spec.

## l10n keys

None new (reuse existing keys; no hardcoded strings).

## Design notes

**Decision (2026-12-06, owner):** only the revision-based refresh ships (parity with the old invalidate-on-save). Realtime needs the `matches` table in the `supabase_realtime` publication and RLS-aware filters: Backlog. Record: `docs/decisions/0006-optional-extras-scope.md`.

## Acceptance criteria

- [ ] Saving a result refreshes standings, schedule and league header without manual action.
- [ ] Pull-to-refresh on schedule and standings.

## Tests to write

- `test/controllers/league_revision_test.dart`: bump notifies listeners

## Open questions

None. Resolved 2026-12-06: realtime is out of this spec and listed in the roadmap Backlog ("Realtime standings").

## Done when

- [ ] Acceptance criteria above all checked
- [ ] `flutter analyze` clean and `flutter test` green
- [ ] New strings present in both ARB files, `flutter gen-l10n` run, no hardcoded user-facing strings
- [ ] Relevant micro maps (`lib/**/AGENTS.md`) and `CLAUDE.md` updated if files/ownership changed
- [ ] Roadmap row status updated in `specification/roadmap.md`
- [ ] One PR for this spec only
