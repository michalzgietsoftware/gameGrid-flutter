# S153 Bracket view component

**Status:** Approved | **Release:** v0.10.0 Teams & managers | **ID:** S153

**Depends on:** `2026-12-06_0900a-app-branding-and-default-team-logo.md`, `2026-12-07_0920-dev-gallery-and-local-run-task.md`, `2026-12-29_1115-knockout-bracket-domain.md`

## TLDR

A presentation widget that draws a knockout bracket of 2 to 64 places from a list of node view data: one column per round with its name, node cards with two team rows, connector lines from a `CustomPainter`, the third place match under the final, pan and zoom on phones. Placeholders ("Winner QF2", "1st group A", "Bye") come from the S148 labels through l10n. The dev gallery shows samples for 2, 5, 8, 15 and 64 teams.

## Goal

1. `BracketView({required List<BracketNodeView> nodes, required int size, void Function(String matchId)? onOpenMatch})`.
2. Layout from S145 section 9: column width fixed, node height `h`, the gap doubles per round so each node is centred between its two feeders.
3. Node card states: placeholder, bye, scheduled (time, court), live, finished (sets won, winner bold), walkover ("w.o." badge, S160).
4. Phones (`Breakpoints` compact): `InteractiveViewer` (pan, pinch zoom 0.5x to 1.5x), opening at the first round with an unfinished match; round titles stay readable. Wide: full width, horizontal scroll when needed.
5. Accessibility: each node is one `Semantics` node ("Quarterfinal 2: Team A 3, Team B 1, finished"); 48 dp tap target; colour is never the only sign of the winner.

## Non-goals

- No data loading (pages pass view data, S155).
- No editing of the bracket in the view.
- No print or image export (Backlog; S116 pattern could follow).

## Legacy behaviour reference

NEW.

## Files to create / change

| Path | Action | Purpose |
|---|---|---|
| `lib/components/bracket/bracket_view.dart` | create | layout, scrolling, zoom |
| `lib/components/bracket/bracket_node_card.dart` | create | node card |
| `lib/components/bracket/bracket_connectors_painter.dart` | create | lines |
| `lib/components/bracket/bracket_node_view.dart` | create | view data and label mapping to l10n |
| `lib/pages/dev_gallery/bracket_section.dart`, `lib/pages/dev_gallery_page.dart` | create / change | samples |
| `lib/l10n/app_en.arb`, `lib/l10n/app_pl.arb` | change | keys below |
| `test/components/bracket/bracket_view_test.dart`, `test/components/bracket/bracket_connectors_painter_test.dart` | create | tests |
| `test/a11y/semantics_test.dart` | change | bracket case |
| `lib/components/CLAUDE.md` | change | docs rule |

## Service API

None.

## Controller API

None.

## l10n keys

| Key | EN | PL |
|---|---|---|
| `bracketRoundFinal` | Final | Finał |
| `bracketRoundSemifinal` | Semifinal | Półfinał |
| `bracketRoundQuarterfinal` | Quarterfinal | Ćwierćfinał |
| `bracketRoundOf` | Round of {count} | 1/{half} finału |
| `bracketThirdPlace` | Third place match | Mecz o 3. miejsce |
| `bracketBye` | Bye | Wolny los |
| `bracketWinnerOf` | Winner {match} | Zwycięzca {match} |
| `bracketLoserOf` | Loser {match} | Przegrany {match} |
| `bracketGroupPlace` | {place}. group {group} | {place}. miejsce grupa {group} |
| `bracketBestPlace` | Best {place}. place #{index} | Najlepsza drużyna z {place}. miejsca nr {index} |
| `bracketTablePlace` | {place}. in table | {place}. w tabeli |
| `bracketSeed` | Seed {seed} | Rozstawienie {seed} |
| `bracketCourt` | Court {court} | Boisko {court} |
| `walkoverBadge` | w.o. | w.o. |
| `bracketNodeSemantics` | {round} {position}: {home} {homeSets}, {away} {awaySets}, {state} | {round} {position}: {home} {homeSets}, {away} {awaySets}, {state} |

## Acceptance criteria

- [ ] For sizes 2, 4, 8, 16, 32, 64 the widget lays out `log2(size)` columns, every node centred between its feeders (golden-free geometry test on the computed rects).
- [ ] 5 teams (size 8): three bye cards are shown with "Bye" and no time; the seeds facing them already appear in round 2.
- [ ] Tapping a node with a match calls `onOpenMatch(matchId)`; a placeholder node is not tappable.
- [ ] Phone width 360: no overflow; the view opens scrolled to the first unfinished round.
- [ ] EN and PL labels for every placeholder kind (widget test with both locales).
- [ ] The a11y guideline tests (tap target, labelled, contrast) pass for a bracket of 8.
- [ ] The dev gallery shows the five samples.

## Tests to write

- `test/components/bracket/bracket_view_test.dart`
- `test/components/bracket/bracket_connectors_painter_test.dart`
- `test/a11y/semantics_test.dart` (extended)

## Open questions

- Phone layout alternative: one round per page with swipe. Default: pan and zoom of the whole tree (keeps the picture of the bracket).

## Done when

- [ ] `flutter analyze` clean, `flutter test` green with the tests above
- [ ] Strings in both ARB files, `flutter gen-l10n` run
- [ ] Acceptance criteria checked; roadmap row and header status updated
- [ ] One PR
