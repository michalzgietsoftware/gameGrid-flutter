# S161 Redraw by the league owner and the public draw log

**Status:** Approved | **Release:** v0.10.0 Teams & managers | **ID:** S161

**Depends on:** `2026-12-29_1130-tournament-rpcs-and-advancement.md`, `2026-12-29_1150-tournament-groups-and-bracket-pages.md`

## TLDR

Owner decision 2026-12-29 (S145 Q7, amended the same day): the league owner, and only the owner (not league admins, not the platform admin), can cancel a draw and draw again, while no match of the tournament has started. Every draw and every cancellation stays in a public, append-only draw log of the tournament: who drew, when, with which options and with what result, and who cancelled it, when and why. Anyone who can see the tournament can read every drawn state and check that the owner did not redraw until a favourable result came out. The log is shown in the Groups tab now and is meant for the future public league landing page (Backlog).

## Goal

1. `reset_draw(p_league_id uuid, p_reason text)`: `not_league_owner` (42501) unless `has_league_role(league, 'owner')`; reason 10 to 500 characters (`invalid_reset_reason`); only while the league is PLANNED and no match of the tournament has started or finished (`draw_in_use`). Effect: deletes the groups, group teams and SCHEDULED group matches (or the drawn seeding and the knockout nodes of a `knockout` tournament), clears `drawn_at`/`drawn_by` so the teams unfreeze, and marks the current log row cancelled (`reset_at`, `reset_by`, `reset_reason`).
2. `redraw_groups(p_league_id, p_reason, p_group_count, p_seeded)` and `redraw_seeding(p_league_id, p_reason, p_protected)`: `reset_draw` and the S151 draw in one transaction, so a redraw never leaves the tournament without groups. The new draw gets the next number in the log.
3. Log reads: `league_draws` rows are readable by everyone who can see the league (S150 RLS). `draw_log(p_league_id)` returns them newest first with the drawer's and the canceller's display names (never e-mails), for `anon` too on a public league.
4. UI (owner only, while allowed): "Draw again" (reason, options) and "Cancel draw" (reason only; for fixing the team list before drawing again). Both end in an alert dialog (owner request 2026-12-29) that says plainly that the event is recorded in the public draw log with the owner's name, the time, the reason and the cancelled result, that anyone who can see the tournament can read it, and that the entry can never be removed. The confirm button stays disabled until the owner ticks "I understand that this redraw is recorded in the public log"; Cancel closes without any change. The first draw (S154) has the same dialog. Everyone: the Groups tab (and the Bracket tab of a `knockout` tournament) shows "Draw #{n}, {date}, by {name}" and, when there was more than one draw, "Redrawn {count} times" with a "Draw history" link. The history lists every draw with its options and full result (groups or seed order) and, for cancelled draws, who cancelled it, when and why. Same on the public page.

## Non-goals

- No redraw by league admins or by the platform admin.
- No deletion or edit of log rows by anyone (no update or delete grant; a trigger refuses updates other than setting the reset columns once).
- No league landing page in this slice (Backlog "Public league landing page").

## Legacy behaviour reference

NEW.

## Files to create / change

| Path | Action | Purpose |
|---|---|---|
| `supabase/migrations/<ts>_draw_reset.sql` | create | `reset_draw`, `redraw_groups`, `redraw_seeding`, `draw_log`, reset-columns trigger |
| `supabase/tests/draw_reset.test.sql` | create | roles, states, log rows, teams unfreeze, history intact |
| `lib/models/draw_log_entry.dart`, `lib/services/tournament_service.dart`, `lib/services/supabase/supabase_tournament_service.dart`, `test/fakes/fake_tournament_service.dart` | create / change | `drawLog`, `resetDraw`, `redrawGroups`, `redrawSeeding` |
| `lib/pages/league/draw_history_sheet.dart`, `lib/pages/league/redraw_dialog.dart`, `lib/pages/league/groups_tab.dart` | create / change | draw line, history, owner actions |
| `lib/l10n/app_en.arb`, `lib/l10n/app_pl.arb` | change | keys below |
| `test/pages/league/draw_history_sheet_test.dart`, `test/pages/league/redraw_dialog_test.dart`, `test/controllers/tournament_view_controller_test.dart` | create / change | tests |

## Service API

```dart
Future<Result<List<DrawLogEntry>>> drawLog(String leagueId);
Future<Result<void>> resetDraw(String leagueId, String reason);
Future<Result<List<LeagueGroup>>> redrawGroups(String leagueId, String reason, int groupCount, Set<String> seeded);
Future<Result<List<String>>> redrawSeeding(String leagueId, String reason, Set<String> protectedTeams);
```

## Controller API

`TournamentViewController.loadDrawLog()`, `resetDraw(reason)`, `redraw(reason, ...)`; `canRedraw` true only for the league owner while the league is PLANNED and no tournament match has started.

## l10n keys

| Key | EN | PL |
|---|---|---|
| `drawLine` | Draw #{number}, {date}, by {name} | Losowanie nr {number}, {date}, losował(a): {name} |
| `drawRedrawnCount` | Redrawn {count} times | Losowano ponownie: {count} |
| `drawHistory` | Draw history | Historia losowań |
| `drawHistoryReset` | Cancelled on {date} by {name}: {reason} | Unieważnione {date} przez: {name}. Powód: {reason} |
| `drawHistoryOptions` | {groups} groups, seeded: {seeded} | Grup: {groups}, rozstawione: {seeded} |
| `redrawAction` | Draw again | Losuj ponownie |
| `cancelDrawAction` | Cancel draw | Unieważnij losowanie |
| `redrawReason` | Reason (shown publicly) | Powód (widoczny publicznie) |
| `redrawLogDialogTitle` | This is recorded in the public log | To zdarzenie trafi do publicznego logu |
| `redrawLogDialogBody` | The current draw will be cancelled. The public draw log will show your name, the time, the reason and the cancelled result. Anyone who can see this tournament can read it, and the entry cannot be removed. | Obecne losowanie zostanie unieważnione. W publicznym logu losowań pojawi się Twoje imię i nazwisko, czas, powód i unieważniony wynik. Każdy, kto widzi ten turniej, może to przeczytać, a wpisu nie da się usunąć. |
| `redrawLogAcknowledge` | I understand that this redraw is recorded in the public log | Rozumiem, że to ponowne losowanie zostanie zapisane w publicznym logu |
| `cancelDrawLogAcknowledge` | I understand that this cancellation is recorded in the public log | Rozumiem, że unieważnienie zostanie zapisane w publicznym logu |
| `redrawConfirmButton` | Draw again | Losuj ponownie |
| `cancelDrawConfirmButton` | Cancel the draw | Unieważnij losowanie |
| `conflictDrawInUse` | The draw cannot change: a match has already started. | Nie można zmienić losowania: mecz już się rozpoczął. |
| `conflictNotLeagueOwner` | Only the league owner can do this. | Tylko właściciel ligi może to zrobić. |

## Acceptance criteria

- [ ] League admin, viewer, stranger and `anon` get `not_league_owner` from `reset_draw`, `redraw_groups` and `redraw_seeding`; the owner succeeds on a PLANNED tournament with no started match; a started match gives `draw_in_use` (pgTAP).
- [ ] `redraw_groups` cancels draw 1 and creates draw 2 in one transaction; `draw_log` returns both with full results, the first with cancel time, canceller and reason.
- [ ] After `reset_draw` the teams can be added and removed again, and the next draw gets the next number.
- [ ] Nobody can update or delete a `league_draws` row through the API; a second cancellation of the same row is refused.
- [ ] `anon` reads the log of a public tournament with display names only, and nothing of a private one.
- [ ] "Draw again" and "Cancel draw" open the log alert dialog; its confirm button is disabled until the acknowledgement is ticked; Cancel calls no service (widget test with the fake, EN and PL).
- [ ] The owner sees "Draw again" and "Cancel draw"; a league admin and the public do not; everyone sees the draw line, the redraw count and the history (widget tests, EN and PL).

## Tests to write

- `supabase/tests/draw_reset.test.sql`
- `test/pages/league/draw_history_sheet_test.dart`
- `test/pages/league/redraw_dialog_test.dart`
- `test/controllers/tournament_view_controller_test.dart` (extended)

## Open questions

- A cap on redraws per tournament. Default: none; the public history and the visible redraw count are the safeguard.

## Done when

- [ ] `supabase test db` and `flutter test` green
- [ ] Strings in both ARB files, `flutter gen-l10n` run
- [ ] Acceptance criteria checked; roadmap row and header status updated
- [ ] One PR
