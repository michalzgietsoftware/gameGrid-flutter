# S40 Standings tab table UI

**Status:** Done | **Release:** v0.5.0 Results & Standings | **ID:** S40

**Depends on:** `2026-12-06_1210-standings-controller-and-data-source.md`, `2026-12-06_1040-league-detail-shell-and-tabs.md`, `2026-12-06_0930-feedback-components.md`

## TLDR

The Standings tab: responsive table with columns #, Team, M, W, L, Pts, SW, SL, screen-reader announcements and the empty/loading/error states.

## Goal

Parity with TAB-STANDINGS.

## Non-goals

- No sorting controls (order is fixed by rule).

## Legacy behaviour reference

See [`docs/legacy/behaviour-inventory.md`](../docs/legacy/behaviour-inventory.md) (search the ids below).

- TAB-STANDINGS, `StandingsTable.tsx`, `LeagueStandingsView.tsx` (aria-live messages).

## Files to create / change

| Path | Action | Purpose |
|---|---|---|
| `lib/pages/league/standings_tab.dart` | create | view |
| `lib/components/standings_table.dart` | create | reusable table (also used by S45) |

## Service API

None in this spec.

## Controller API

None in this spec.

## l10n keys

Add to BOTH `lib/l10n/app_en.arb` and `lib/l10n/app_pl.arb`, then `flutter gen-l10n`.

| Key | EN | PL |
|---|---|---|
| `standingsRank` | # | # |
| `standingsTeam` | Team | Drużyna |
| `standingsPlayed` | M | M |
| `standingsWins` | W | Z |
| `standingsLosses` | L | P |
| `standingsPoints` | Pts | Pkt |
| `standingsSetsWon` | SW | SW |
| `standingsSetsLost` | SL | SP |
| `standingsLoaded` | Standings loaded successfully. {count} teams displayed. | Tabela załadowana. Liczba drużyn: {count}. |
| `standingsEmpty` | No standings data available | Brak danych tabeli |

## Acceptance criteria

- [x] Columns and abbreviations as old; header tooltips/semantics give full names (Matches, Wins, Losses, Points, Sets won, Sets lost).
- [x] Narrow screens: team column sticky, other columns horizontally scrollable (no overflow errors at 320 dp).
- [x] `Semantics(liveRegion: true)` announces 'Standings loaded successfully. N teams displayed.' / 'No standings data available'.
- [x] Team logo is not shown (old table had none).

## Tests to write

- `test/components/standings_table_test.dart`: rendering at 320 and 1200 dp, semantics labels
- `test/pages/league/standings_tab_test.dart`: loading, empty, error, data

## Open questions

None.

## Done when

- [x] Acceptance criteria above all checked
- [x] `flutter analyze` clean and `flutter test` green
- [x] New strings present in both ARB files, `flutter gen-l10n` run, no hardcoded user-facing strings
- [x] Relevant micro maps (`lib/**/AGENTS.md`) and `CLAUDE.md` updated if files/ownership changed
- [x] Roadmap row status updated in `specification/roadmap.md`
- [ ] One PR for this spec only

## Backtrack

Recorded during implementation (S40, round 1):

- `StandingsTable` takes `List<StandingRow>` (domain), not `RankedStanding` (controllers). `lib/components/` must not import controllers. The rank is the 1-based position in the list, which equals `RankedStanding.rank` because ranks are unique.
- Layout: the spec asked for a sticky team column with horizontal scroll. The table is one vertical `SingleChildScrollView` (not a lazy `ListView`): the rank and team cells sit in a pinned column, the numeric cells in a horizontal scroll view next to it. Rows have one height that grows with the text scale, so both parts stay aligned. Flutter has no `LinkedScrollControllerGroup` in this SDK, so per-row scroll sync was not an option. A lazy list would be needed for very large leagues; 30 teams render fine.
- `StandingsTab` takes `StandingsController` (the spec only named the view). The placeholder `lib/pages/league/league_tabs.dart` is deleted; `standings_tab.dart` replaces it and the two tests that referenced the placeholder use the new class.
- Entering the Standings tab calls `refresh()` (silent, no loading flash), not `load()`. The page keeps `_refreshStandings()` as the hook S41 calls after a saved result.
- l10n: the spec table lists 10 keys. Added `standingsRankFull`, the full names `standingsPlayedFull`, `standingsWinsFull`, `standingsLossesFull`, `standingsPointsFull`, `standingsSetsWonFull`, `standingsSetsLostFull` (tooltips and semantics), and `standingsSkippedNotice` (plural, EN and PL). `standingsLoaded` (EN) is an ICU plural and drops the word "successfully" ("Standings loaded. {count} teams displayed.", one form for 1 team). Deviation from the approved text, recorded here on purpose. PL keeps the approved text. The Polish `standingsSkippedNotice` uses the plural forms of "mecz" (mecz / mecze / meczów).
- The live region for loaded data is a hidden (zero-size) node; the empty state's visible text is the live region itself. The screen reader behaviour is not verified on a device; the tests check the semantics labels only.
- Tests: `test/components/standings_table_test.dart` and `test/pages/league/standings_tab_test.dart` (16 tests). `league_detail_page_test.dart` and `app_router_test.dart` only switched to the new class name.
- Owner feedback after v0.5.0 test: Pts column moved to the end and bolded.
