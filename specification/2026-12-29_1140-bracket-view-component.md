# S153 Bracket view component

**Status:** Done | **Release:** v0.10.0 Teams & managers | **ID:** S153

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

- [x] For sizes 2, 4, 8, 16, 32, 64 the widget lays out `log2(size)` columns, every node centred between its feeders (golden-free geometry test on the computed rects).
- [x] 5 teams (size 8): three bye cards are shown with "Bye" and no time; the seeds facing them already appear in round 2.
- [x] Tapping a node with a match calls `onOpenMatch(matchId)`; a placeholder node is not tappable.
- [x] Phone width 360: no overflow; the view opens scrolled to the first unfinished round.
- [x] EN and PL labels for every placeholder kind (widget test with both locales).
- [x] The a11y guideline tests (tap target, labelled, contrast) pass for a bracket of 8.
- [x] The dev gallery shows the five samples.

## Tests to write

- `test/components/bracket/bracket_view_test.dart`
- `test/components/bracket/bracket_connectors_painter_test.dart`
- `test/a11y/semantics_test.dart` (extended)

## Open questions

- Phone layout alternative: one round per page with swipe. Default: pan and zoom of the whole tree (keeps the picture of the bracket).

## Done when

- [x] `flutter analyze` clean, `flutter test` green with the tests above
- [x] Strings in both ARB files, `flutter gen-l10n` run
- [x] Acceptance criteria checked; roadmap row and header status updated
- [ ] One PR

## Backtrack

- `walkoverBadge` (EN and PL `w.o.`) is also added by S160 on the backend branch. Both branches add the identical key and value; the session that merges the branches removes the duplicate (coordinator instruction 2026-12-31).
- Open question taken as the default: pan and zoom of the whole tree on phones.
- `@key` descriptions in `app_en.arb` for every new key: the 15 keys of the table and the six keys outside it (`bracketMatchName`, `bracketMatchCode`, `bracketGroupPlaceShort`, `bracketBestPlaceShort`, `bracketTablePlaceShort`, `bracketSeedShort`), listed in the bullets below. The state word of the semantics label reuses existing keys (`matchPlanned`, `matchStatusLive`, `matchFinished`, `bracketBye`, `walkoverBadge`), lower-cased; no new state keys.
- `BracketLayout` (the pure geometry: card 176 x 80, column gap 32, round 1 row gap 12) lives in `bracket_connectors_painter.dart`, not in `bracket_view.dart`, so the painter test covers the geometry without a widget tree. No extra file.
- View data classes `BracketNodeView`, `BracketSideView` and `BracketNodeState` are in `bracket_node_view.dart`, with the l10n mapping functions (`bracketRoundTitle`, `bracketMatchName`, `bracketSourceLabel`, `bracketNodeSemantics`).
- The final and the third place match have no number in a match name; the semantics label of the final uses position 1.
- The third place card gets its caption (`bracketThirdPlace`) above it; no connector lines run to it.
- The `test/a11y/semantics_test.dart` case uses a local builder of eight-team view data (no shared test helper file).
- `bracketRoundOf`: `test/l10n/arb_sync_test.dart` requires identical placeholder names in EN and PL, but the table has `{count}` in EN and `{half}` in PL. Both texts are wrapped in a one-branch ICU plural (`{half, plural, other{Round of {count}}}`, `{count, plural, other{1/{half} finału}}`) so both name `count` and `half`; the rendered texts are the table's.
- Wide layout (iteration 2): in a bounded height the tree also scrolls vertically (a vertical `SingleChildScrollView` around the horizontal one), so sizes 32 and 64 do not overflow a 1400 x 900 body; in an unbounded height it sizes to the tree.
- Extra test files, by scenario group, to stay under ~400 lines: `test/components/bracket/bracket_test_support.dart` (shared helpers), `bracket_view_phone_test.dart` and `bracket_view_labels_test.dart` next to `bracket_view_test.dart`; plus a case in `test/pages/dev_gallery_page_test.dart` for the five gallery samples (criterion 7).
- Phones (spec "`Breakpoints` compact"): the project has no `Breakpoints` class and no compact breakpoint, so "phone" means below `AppLayout.wideBreakpoint` (840 dp, `isWide`); tablets in portrait get the pan-and-zoom viewer too.
- New l10n keys outside the spec table (operator decision D8, 2026-12-31, "Short codes on cards"): `bracketMatchName` (`{round} {position}`, the full name of a numbered match, replaces string concatenation) and `bracketMatchCode` (an ICU `select` on the round key final, semifinal, quarterfinal, roundOf16, roundOf32, roundOf64: EN `F`, `SF2`, `QF2`, `R16-3`, `R32-3`, `R64-3`; PL `F`, `PF2`, `ĆF2`, `1/8-3`, `1/16-3`, `1/32-3`). On the cards the Winner/Loser placeholders use the short code ("Winner QF2", "Zwycięzca ĆF2") so the match number is never cut off (size 64 in PL needed it); the full name ("Winner Quarterfinal 2") stays in the semantics label and in a tooltip on the placeholder row. An unknown or out-of-range code (round or position outside the bracket) is shown as it is.
- The phone view opens at the first round with an unfinished match, counting the third place match (as the round of the final) and live matches.
- The third place caption has a fixed height (`BracketLayout.thirdPlaceCaptionHeight`, 28 dp, bottom-aligned above its card) and follows the text scale only up to 1.3, like the cards.
- More test files by scenario group (D7): `bracket_node_card_test.dart` and `bracket_view_overflow_test.dart` in `test/components/bracket/`.
- Short card forms for every placeholder kind (fix run after verifier iteration 3, operator "Fix run"): new keys `bracketGroupPlaceShort` (EN `A1`, PL `1. gr. A`), `bracketBestPlaceShort` (EN `Best 3rd #12`, PL `3. m. nr 12`), `bracketTablePlaceShort` (EN `5th in table`, PL `5. w tab.`), `bracketSeedShort` (EN `Seed 3`, PL `Rozst. 3`), built with ICU placeholders in both ARB files. The EN ordinal suffix is an ICU `select` on an `ord` class (`one`, `two`, `few`, `other`) that the caller computes from the place (`st` for 1, 21; `nd` for 2, 22; `rd` for 3, 23; `th` for 4 to 20 and 11 to 13), the same way `bracketMatchCode` gets its round key; PL wraps its text in a one-branch select so both files name `ord`. The long table texts stay in the semantics label and in a Tooltip on every placeholder row (a row without a team; team rows have no tooltip, pinned by a test). The card footer has a fixed height (`BracketLayout.footerHeight`, 24 dp, was a quarter of the card) that fits its text at the clamped scale 1.3, and the text scale limit is one constant (`BracketLayout.maxTextScale`) for the cards and the third place caption. `bracket_view_overflow_test.dart` now also reports a paragraph clipped vertically (a box shorter than the text needs), not only one over its max lines, and also pumps every placeholder kind (winner, loser, group P, best, table, seed, bye, unknown code) at sizes 8, 32, 64, EN and PL, text scale 1.0 and 1.3.
