# S161 Draw reset by the platform admin and the public draw log

**Status:** Draft | **Release:** v0.10.0 Teams & managers | **ID:** S161

**Depends on:** `2026-12-29_1130-tournament-rpcs-and-advancement.md`, `2026-12-29_1150-tournament-groups-and-bracket-pages.md`. Also S143 (file 2026-12-29_1000-admin-role-panel-and-user-roles, v0.9.2 admin panel, `is_platform_admin()`, `admin_log`), which is on branch `feat/v0.9.2-admin-panel` and not on `dev` yet; this slice starts only after S143 is merged, and the file name moves into this header then.

## TLDR

Owner decision 2026-12-29 (S145 Q7): the one-time draw (S151) can be undone only by a platform admin, from the admin panel, with a reason. Every draw and every reset stays in a public, append-only draw log of the tournament: who drew, when, with which options and with what result, and who reset it, when and why. Anyone who can see the tournament can read every drawn state and check that an admin did not reset until a favourable draw came out. The log is shown in the Groups tab now and is meant for the future public league landing page (Backlog).

## Goal

1. `admin_reset_draw(p_league_id uuid, p_reason text)`: `not_admin` unless `is_platform_admin()`; reason 10 to 500 characters (`invalid_reset_reason`); only while the league is PLANNED and no match of the tournament has started or finished (`draw_in_use`); deletes the groups, group teams and SCHEDULED group matches (or the drawn seeding and the knockout nodes of a `knockout` tournament), clears `drawn_at`/`drawn_by` so the teams unfreeze, marks the current log row reset (`reset_at`, `reset_by`, `reset_reason`), writes `admin_log('reset_draw', null, {league_id, draw_number, reason})`. The owner can then fix the teams and draw again; that draw gets the next number.
2. Log reads: `league_draws` rows are readable by everyone who can see the league (S150 RLS); `draw_log(p_league_id)` returns them newest first with the drawer's and the resetter's display names (never e-mails), for `anon` too on a public league.
3. UI: the Groups tab (and the Bracket tab of a `knockout` tournament) shows "Draw #{n}, {date}, by {name}" and a "Draw history" link when there is more than one draw; the history lists every draw with its options and full result (groups or seed order) and, for reset draws, who reset it, when and why. Same on the public page.
4. Admin panel (S143): on the league search result or a league id field, "Reset draw" with the reason and a confirmation; the action shows in the S143 activity tab.

## Non-goals

- No reset by the league owner or admins (only the platform admin).
- No deletion or edit of log rows by anyone, the platform admin included (no update or delete grant; a trigger refuses updates other than setting the reset columns once).
- No league landing page in this slice (Backlog "Public league landing page").

## Legacy behaviour reference

NEW. Pattern: S143 `admin_audit_log` (append-only, written by security definer functions).

## Files to create / change

| Path | Action | Purpose |
|---|---|---|
| `supabase/migrations/<ts>_draw_reset.sql` | create | `admin_reset_draw`, `draw_log`, reset-columns trigger |
| `supabase/tests/draw_reset.test.sql` | create | roles, states, log rows, teams unfreeze, history intact |
| `lib/models/draw_log_entry.dart`, `lib/services/tournament_service.dart`, `lib/services/supabase/supabase_tournament_service.dart`, `test/fakes/fake_tournament_service.dart` | create / change | `drawLog` |
| `lib/services/admin_service.dart`, its Supabase implementation and fake | change | `resetDraw` |
| `lib/pages/league/draw_history_sheet.dart`, `lib/pages/league/groups_tab.dart` | create / change | draw line and history |
| `lib/pages/admin/` (S143 page) | change | reset action |
| `lib/l10n/app_en.arb`, `lib/l10n/app_pl.arb` | change | keys below |
| `test/pages/league/draw_history_sheet_test.dart`, `test/controllers/` admin test | create / change | tests |

## Service API

```dart
Future<Result<List<DrawLogEntry>>> drawLog(String leagueId); // TournamentService
Future<Result<void>> resetDraw(String leagueId, String reason); // AdminService
```

## Controller API

`TournamentViewController.loadDrawLog()`; the S143 admin controller gets `resetDraw`.

## l10n keys

| Key | EN | PL |
|---|---|---|
| `drawLine` | Draw #{number}, {date}, by {name} | Losowanie nr {number}, {date}, losował(a): {name} |
| `drawHistory` | Draw history | Historia losowań |
| `drawHistoryReset` | Reset on {date} by {name}: {reason} | Unieważnione {date} przez: {name}. Powód: {reason} |
| `drawHistoryOptions` | {groups} groups, seeded: {seeded} | Grup: {groups}, rozstawione: {seeded} |
| `adminResetDraw` | Reset draw | Unieważnij losowanie |
| `adminResetDrawReason` | Reason (shown publicly) | Powód (widoczny publicznie) |
| `adminResetDrawConfirm` | The draw is cancelled and stays visible in the public history. Continue? | Losowanie zostanie unieważnione i pozostanie widoczne w publicznej historii. Kontynuować? |
| `conflictDrawInUse` | The draw cannot be reset: a match has already started. | Nie można unieważnić losowania: mecz już się rozpoczął. |

## Acceptance criteria

- [ ] Owner, league admin, viewer, stranger and `anon` get `not_admin` from `admin_reset_draw`; a platform admin succeeds on a PLANNED tournament with no started match (pgTAP).
- [ ] After a reset the teams can be added and removed again, a new draw gets number 2, and both draws with their full results are returned by `draw_log`, the first one with reset time, resetter and reason.
- [ ] Nobody can update or delete a `league_draws` row through the API; a second reset of the same row is refused.
- [ ] `anon` reads the log of a public tournament with display names only, and nothing of a private one.
- [ ] The reset appears in the S143 activity tab.
- [ ] The Groups tab shows the draw line and the history with every draw (widget test, EN and PL, public and owner view).

## Tests to write

- `supabase/tests/draw_reset.test.sql`
- `test/pages/league/draw_history_sheet_test.dart`
- the S143 admin controller test (extended)

## Open questions

- A cap on resets per tournament. Default: none; the public history is the safeguard.

## Done when

- [ ] `supabase test db` and `flutter test` green
- [ ] Strings in both ARB files, `flutter gen-l10n` run
- [ ] Acceptance criteria checked; roadmap row and header status updated
- [ ] One PR
