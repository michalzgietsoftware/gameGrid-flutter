# S40 Standings tab table UI

**Status:** Draft | **Release:** v0.5.0 Results & Standings | **ID:** S40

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

- [ ] Columns and abbreviations as old; header tooltips/semantics give full names (Matches, Wins, Losses, Points, Sets won, Sets lost).
- [ ] Narrow screens: team column sticky, other columns horizontally scrollable (no overflow errors at 320 dp).
- [ ] `Semantics(liveRegion: true)` announces 'Standings loaded successfully. N teams displayed.' / 'No standings data available'.
- [ ] Team logo is not shown (old table had none).

## Tests to write

- `test/components/standings_table_test.dart`: rendering at 320 and 1200 dp, semantics labels
- `test/pages/league/standings_tab_test.dart`: loading, empty, error, data

## Open questions

None.

## Done when

- [ ] Acceptance criteria above all checked
- [ ] `flutter analyze` clean and `flutter test` green
- [ ] New strings present in both ARB files, `flutter gen-l10n` run, no hardcoded user-facing strings
- [ ] Relevant micro maps (`lib/**/AGENTS.md`) and `CLAUDE.md` updated if files/ownership changed
- [ ] Roadmap row status updated in `specification/roadmap.md`
- [ ] One PR for this spec only
