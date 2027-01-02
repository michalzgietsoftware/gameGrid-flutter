# S145 Tournaments (groups and knockout, one day) and league playoffs: design record

**Status:** Approved | **Release:** v0.10.0 Teams & managers | **ID:** S145

**Depends on:** `2026-12-06_1125-schedule-generator-domain.md`, `2026-12-06_1205-standings-domain-calc-and-sort.md`, `2026-12-16_1000-league-start-conditions.md`

## TLDR

Owner request 2026-12-29: besides leagues, the app runs one-day tournaments that start either with groups or directly with a knockout bracket, and a league can move into a knockout playoff after its regular season. The bracket is drawn on screen from the number of teams; uneven cases (15 teams in 4 groups, a number of qualifiers that is not a power of two) have a fixed rule; groups can be drawn at random. This spec is the design record: the data model, the rules for every edge case, the bracket and timetable algorithms, and the split into the slices S146 to S161. It contains no code. The owner approved every choice below, and the slices S146 to S161, on 2026-12-29 (section 0).

## Goal

One agreed model for tournaments and playoffs before any schema is written, built on the existing league so that teams, matches, results, RLS, the referee link and the public pages keep working unchanged.

## Non-goals

- No implementation here (S146 to S161 do it).
- No other formats: double elimination, Swiss, ladder, multi-day tournaments with groups, consolation brackets and placement matches beyond third place stay in the Backlog.
- No penalties or withdrawal of a team during a tournament (walkover only, S160).
- No change to the referee contract (`docs/referee-app-contract.md`): every match row still has two known teams.
- No change to league standings order (RULE-SORT) for leagues without a playoff.

## Legacy behaviour reference

NEW scope. Backlog items "Tournament formats: knockout, single round robin, double elimination, Swiss, ladder" (old roadmap v0.5.0) and "Cup + group-stage tournaments" (old roadmap v1.0.0); `docs/legacy/prd/mvp-consolidated-PRD.md` ("Turnieje (system pucharowy)"); `docs/legacy/reference-code/services/matchScheduler.service.ts` (`SchedulingAlgorithm` stubs only). Backlog "Head-to-head and point-ratio tie-breakers" is partly delivered for tournament groups and playoffs (S147).

## Design notes

### 0. Decisions (confirmed by the owner 2026-12-29)

| # | Question | Default |
|---|---|---|
| T1 | Separate `tournaments` table or a kind of league | A kind of league: `leagues.format` plus stage tables (section 1). |
| T2 | Formats at creation | `league` (today), `groups_knockout`, `knockout`. A `league` may add a playoff later (section 8). |
| T3 | Tournament day | One date with a first match time; courts 1 to 8 (default 2); slot length 30 to 180 minutes (suggested 50 for best of 3, 90 for best of 5); break between stages 0 to 120 minutes (default 15). Match rules per league with an override per stage (S158, S159), for example groups to two won sets and the final to three. |
| T4 | Team count | Tournament: 4 to 64 teams (the 4 is the S132 start constant). Group: 3 to 8 teams. At most 16 groups, named 'A' to 'P' (owner decision 2026-12-29, Q9). |
| T5 | Group sizes | Sizes differ by at most one; the first `n mod g` groups get the extra team (section 3). |
| T6 | Qualifiers | Same number `q` from every group, plus optional `k` best teams of rank `q+1` across groups (`0 <= k < g`). |
| T7 | Bracket size | Next power of two above the qualifiers; the missing places are byes for the top seeds. |
| T8 | Group order | Points, wins, set ratio, small-point ratio, head-to-head, then the owner orders the remaining tie by hand. No name order for qualification. Owner decision 2026-12-29 (Q8): two separate hand orders, each from its own tie dialog: `manual_rank` for a tie inside a group and `cross_rank` for a tie across groups (section 4). |
| T9 | Comparing teams of different groups | Owner decision 2026-12-29 (Q2, option B, FIVB/UEFA method): in groups bigger than the smallest one, results against the teams placed below the smallest group size are dropped; then totals are compared: points, wins, set ratio, small-point ratio, then the owner decides. |
| T10 | Third place match | On by default when there are at least 4 qualifiers; owner can turn it off. With 3 qualifiers (a bracket of 4 with one bye) there is only one semifinal loser, so there is no third place match (owner decision 2026-12-30, S148). |
| T11 | Group draw | Owner decision 2026-12-29 (Q3, Q7): the draw runs in the database, no manual grouping. The owner chooses the group count and optionally the seeded teams (one per group), then starts the draw after an alert dialog that the draw is recorded in the public log, with an acknowledgement checkbox. The draw is logged (time, who) and public. After the draw the team list of the tournament is frozen. Only the league owner can cancel a draw and draw again, while no match has started (Q7, S161); every draw and every cancellation stays in a public draw log with the full drawn state. |
| T12 | Knockout seeding (no groups) | Same as T11: the seeding is drawn in the database; the owner may choose protected seeds (they get the top seed numbers in drawn order) before the draw; no manual order. |
| T13 | When later knockout matches exist | Lazily: a match row is created when both teams of a bracket node are known. |
| T14 | Result correction | Group results lock when the bracket is generated; a knockout result locks when the match it feeds has started or finished. |
| T16 | Walkover | Owner decision 2026-12-29 (Q4): a walkover flag on the match, scored as a win with all sets (3:0, or 2:0 in best of 3), every set 25:0 for the small points, marked "w.o." in tables, schedules and the bracket (S160). |
| T17 | Same group in the knockout | Owner decision 2026-12-29 (Q6): no same-group pair in round 1, and the two qualifiers of one group in opposite halves (they can meet only in the final); with more than two qualifiers per group, as far as possible. |
| T15 | Playoff from a league | Owner decision 2026-12-29: a playoff can be added at any time before the league is archived, also after it FINISHED. A league setting "Generate the playoff automatically when the regular season ends" makes the database create the bracket right after the last regular match (S157). Regular season and playoff stay on one link, as tabs Table and Playoff (section 8). |

### 1. Model: a tournament is a league with stages

| Option | Idea | Impact |
|---|---|---|
| (a) New `tournaments` table with own teams and matches | Parallel world | Duplicates RLS, pgTAP, roles (S54-S56), invitations, the referee link (S86), the result log (S70), public pages. Rejected (same reason the old polymorphic RBAC plan was dropped). |
| **(b) `leagues.format` + stage tables + nullable columns on `matches`** | A tournament is a league row; stages describe how its matches are made | Additive. Roles, invitations, team links (S94), referee assignment, QR, result proposals, start conditions and the public page work as they are. |

Recommendation (b). UI names: "Liga" / "Turniej"; the SQL table stays `leagues`.

Schema (S150, new migrations only):

- `create type competition_format as enum ('league', 'groups_knockout', 'knockout')`; `leagues.format competition_format not null default 'league'`. Existing rows become `league`; nothing else changes for them. Format can change only while PLANNED and no match exists.
- `create type stage_kind as enum ('groups', 'knockout')`; `league_stages(id, league_id → leagues on delete cascade, kind, position smallint, settings…)`, `unique (league_id, position)`, at most one stage of each kind per league. Settings are typed columns, not jsonb: `qualifiers_per_group`, `best_next_placed`, `third_place_match`, `courts`, `slot_minutes`, `stage_break_minutes`, `first_match_at`, `playoff_qualifiers`, `generated_at`.
- `league_groups(id, stage_id → league_stages on delete cascade, name text ('A'..'P'), position)`.
- `league_group_teams(team_id primary key → teams on delete cascade, group_id → league_groups on delete cascade, pot smallint null, manual_rank smallint null, cross_rank smallint null)`. One row per team: a league has at most one groups stage. `manual_rank` stores the owner's order of a tie inside a group and `cross_rank` the order of a tie across groups (T8, Q8).
- `matches.stage_id uuid null`, `matches.group_id uuid null`, `matches.court smallint null`. Null stage = the regular league season. A trigger checks that stage and group belong to the match's league and that both teams are in that group.
- `bracket_nodes` (section 5).
- RLS on every new table: select when the league is visible (the same predicate as `matches`); no client insert, update or delete; writes only through security definer RPCs that check `has_league_role(owner|admin)` (S55), the pattern of `harden_league_rpcs`.

Stage layout per format:

| Format | Stage 1 | Stage 2 |
|---|---|---|
| `league` | regular season (no stage row, `stage_id` null) | optional `knockout` (playoff, section 8) |
| `groups_knockout` | `groups` | `knockout` |
| `knockout` | `knockout` | - |

### 2. Lifecycle

- PLANNED to STARTED: unchanged (S132: date reached, at least 4 teams, at least one match). For `knockout` the first-round matches are those matches; for `groups_knockout` the group matches.
- FINISHED: today the league finishes when every match is FINISHED. With a knockout stage that would end a tournament after the group stage or a league before its playoff. New rule in `update_league_status_from_matches()` (S151): a league with a knockout stage finishes only when its final, and the third place match when enabled, are FINISHED. A league without a knockout stage keeps the S71 rule.
- Playoff added to a FINISHED league (T15): the league goes back to STARTED and `finished_at` is cleared in the same transaction; the regular season results stay locked (section 6). It finishes again after the playoff final. Effects accepted: the league is "ongoing" again for S95 team visibility and for the dashboard.
- Teams stay frozen once STARTED (existing guard). A team added in PLANNED after the draw has no group; the group schedule cannot be generated until every team has one.

### 3. Group sizes and the draw (S146)

`n` teams, `g` groups: `base = n ~/ g`, `extra = n % g`; groups `0 .. extra-1` get `base + 1`, the rest `base`. Valid when `3 <= base` and `base + 1 <= 8` (or `extra == 0` and `base <= 8`). So `g` ranges over `ceil(n / 8) .. min(n ~/ 3, 16)`: at most 16 groups, named 'A' to 'P' (owner decision 2026-12-29, Q9; for example 64 teams allow 8 to 16 groups, not 21). The form offers only valid `g`.

| Teams | Groups | Sizes | Group matches | Note |
|---|---|---|---|---|
| 15 | 4 | 4, 4, 4, 3 | 6+6+6+3 = 21 | the owner's example |
| 15 | 3 | 5, 5, 5 | 30 | |
| 15 | 5 | 3, 3, 3, 3, 3 | 15 | |
| 15 | 6 | - | - | refused: a group of 2 |
| 9 | 4 | - | - | refused; 9 allows 1 to 3 groups |
| 17 | 4 | 5, 4, 4, 4 | 10+6+6+6 = 28 | |
| 64 | 8 | 8 × 8 | 224 | maximum |

Draw (owner decision 2026-12-29, Q3 and Q7): run by the database (`draw_groups`, S151) with a cryptographic random source (`gen_random_bytes`). The owner chooses the group count and up to `g` seeded teams; seeded teams go first, one per group, in random group order; the remaining teams are shuffled and dealt into the free places, bigger groups first. There is no manual move. Only the league owner can draw again (with a public reason, while no match has started), and every draw stays in the public log (S161). The result is stored with `drawn_at` and `drawn_by` and shown publicly with the line "Drawn on … by …". After the draw the team list of the tournament is frozen (no team added or removed), because the sizes would no longer match. The size rule is the same in Dart (S146, for the form) and SQL, kept equal by shared vectors.

Groups with an odd number of teams use the S30 round robin with a bye round per team; groups of 3 and 5 are fine.

### 4. Ranking, qualification and ties (S147)

Group order (tournament groups and playoff qualification only): points (RULE-POINTS), wins, set ratio, small-point ratio, head-to-head among exactly the tied teams (a mini table on the same keys), then unresolved. Small points count only when every match between the compared teams has set scores; otherwise the key is skipped. An unresolved tie that decides qualification or seeding blocks bracket generation until the owner orders those teams in a tie dialog (`manual_rank`). A tie that decides nothing (both teams qualify with the same seed tier, or both are out) does not block, and the public table shows them in stable name order with an "equal" mark.

Owner decision 2026-12-29 (Q8): a tie inside a group blocks only when the order of those teams changes who qualifies or the seeding. For example, with `q = 1, k = 1`, three teams equal on places 2 to 4 of a group do not block when the runner-up of another group is better than each of them in the cross-group comparison (T9), and they block when their order decides who enters; a tie that does not block shows the "equal" mark. The owner's hand orders are two separate maps, each from its own tie dialog: `manual_rank` settles only ties inside a group; `cross_rank` (a new `smallint null` column of `league_group_teams`, S150, S151) settles only ties across groups (the pool of the `k` best rank-`(q+1)` teams and the seed order within one rank). A value of one never settles a tie of the other kind.

Qualifiers: `Q = g * q + k`, with `1 <= q <= min group size - 1`, `0 <= k <= g - 1`, `Q >= 2`. Seed list: all rank-1 teams, then rank-2 teams, …, then the `k` best rank-`(q+1)` teams; within a rank, teams are ordered by the cross-group rule T9: with groups of different sizes, results against the teams placed below the size of the smallest group are dropped (with groups 4, 4, 4, 3 the results against every 4th-placed team), then the totals are compared.

| Teams / groups | q | k | Q | Bracket | Byes |
|---|---|---|---|---|---|
| 15 / 4 | 2 | 0 | 8 | 8 (quarterfinals) | 0 |
| 15 / 4 | 1 | 0 | 4 | 4 (semifinals) | 0 |
| 15 / 3 | 2 | 0 | 6 | 8 | 2 (two best group winners) |
| 15 / 3 | 2 | 2 | 8 | 8 | 0 |
| 15 / 5 | 1 | 3 | 8 | 8 | 0 |
| 15 / 5 | 2 | 0 | 10 | 16 | 6 |

The form shows Q, the bracket size and the byes live, and marks the combinations with no byes as recommended.

### 5. Bracket (S148)

Bracket size `P = 2^ceil(log2 Q)` (Q = 2 gives just a final). Rounds `R = log2 P`. Positions follow the standard seeding order: `order(2) = [1, 2]`, `order(2m) = for s in order(m): [s, 2m + 1 - s]`; consecutive positions form the first-round pairs, so seed 1 and seed 2 can meet only in the final. Seeds `Q+1 .. P` are byes, which puts the byes against the top seeds.

Same-group rules (groups_knockout, T17): two teams of one group do not meet in round 1, and the two best qualifiers of one group are in opposite halves, so they can meet only in the final. After seeding, for each clash, swap the lower seed with the nearest lower seed of the same rank tier whose swap removes the clash without creating another. With more than two qualifiers per group the halves rule applies to the two best of them and the rest is best effort; a clash that no allowed swap can remove stays; byes always stay with the top seeds (T7 wins over T17). This is not only possible with one group: for example 2 groups with `q = 1, k = 1` force B1 against B2 (owner decision 2026-12-30, S148).

Nodes (`bracket_nodes`, S150): `id, stage_id, round (1 = first), position, kind ('main' | 'third_place'), home_source text, away_source text, home_team_id null, away_team_id null, match_id null unique, winner_team_id null, next_node_id null, next_slot ('home' | 'away'), loser_next_node_id null, loser_next_slot null, planned_at, court`. Sources are codes for placeholder labels: `seed:3`, `group:A:1`, `best:3:1` (best rank-3 team, first), `table:5` (playoff), `winner:<round>:<position>`, `loser:<round>:<position>`, `bye`.

- A round-1 node with a bye gets no match: its team goes straight into the next node, which is filled at generation time.
- When both teams of a node are known, the database creates the match (`stage_id`, `scheduled_at = planned_at`, `court`). Lazy creation keeps the invariant "a match has two teams", so QR, referee claim, `submit_match_result`, result proposals and the public match page need no change.
- Advancement is a database trigger on a knockout match becoming FINISHED, whatever wrote the result (owner entry, S69 correction, approved referee proposal). The winner goes to `next_node_id`; in a semifinal the loser goes to the third place node.

Round names come from the number of places left: 2 Final, 4 Semifinal, 8 Quarterfinal, 16 Round of 16, 32 Round of 32, 64 Round of 64; plus Third place match.

### 6. Result correction and undo (S151)

| Change | Allowed when | Error |
|---|---|---|
| Correct a group result | the knockout bracket is not generated | `group_stage_locked` |
| Undo the bracket (delete nodes and knockout matches) | no knockout match has started or finished | `knockout_started` |
| Correct a knockout result | the match it feeds has not started and has no result; the third place node too for a semifinal | `knockout_result_locked` |

When a correction changes the winner, the team in the next node and in its match is replaced in place; the match id stays, so a referee assignment and the QR stay valid (the referee sees the new team name in VolleyRef). These guards sit in the database, next to the S69 correction rules; hiding the button is not the guard.

### 7. One-day timetable (S149)

Inputs: the round robin rounds per group (S30), courts `c`, first match time, slot length, break between stages. Group stage: fill slots round by round across groups; a slot holds up to `c` matches; a team never plays twice in one slot, and a team does not play two slots in a row when another match can take that place (greedy, deterministic). Knockout: each round starts in the first slot after the previous round's last planned slot, after the stage break when the round is the first knockout round; the final and the third place match share a slot when `c >= 2`. `planned_at` of later rounds is an estimate; the real `scheduled_at` is the planned time of the node when its match is created. The form shows the estimated end time; there is no hard limit.

Example, 15 teams in 4 groups, q = 2, 3 courts, start 09:00, 15-minute break, then quarterfinals 2 slots, semifinals 1 slot, final and third place 1 slot (at least 7 group slots + 4 knockout slots):

| Match rules | Slot | Group stage | Estimated end |
|---|---|---|---|
| best of 5 | 90 min | 09:00 to 19:30 | about 01:45 the next day: does not fit |
| best of 3 | 50 min | 09:00 to 14:50 | about 18:25 |

This is why best of 3 is part of this release (Q1).

### 8. League playoff (S156, S157)

Owner decision 2026-12-29: the league ends with its last match, and that is exactly when a playoff should start. So the playoff can be added before or after the end, and it can start by itself.

- **Settings** (owner or admin, any time before archive while the bracket does not exist): qualifiers `N` (2 to min(16, teams)), third place match, one planned date per round (default: one week apart after the last regular match date, on the S83 window weekday), and the checkbox **"Generate the playoff automatically when the regular season ends"** (`auto_generate`, default on).
- **Before the end, with `auto_generate`:** when the last regular match becomes FINISHED, the database ranks the table (the S147 rules, implemented again in SQL and kept equal to Dart by a parity test, S157) and creates the bracket in the same transaction. The league stays STARTED; there is no moment when it shows FINISHED. If a tie blocks qualification or seeding, nothing is generated: the league shows "Regular season over: decide the order of tied teams" and the owner and admins get a dashboard notification (S141) and one e-mail (S104 outbox). After the tie dialog the bracket is generated at once.
- **Before the end, without `auto_generate`:** the league stays STARTED after the last regular match, with the notice and the "Generate playoff bracket" button (owner or admin).
- **After the end:** "Add playoff" is offered on a FINISHED, not archived league. Saving the settings moves the league back to STARTED (section 2) and generates the bracket at once (tie dialog first if needed).
- **One link, history kept:** the league URL and the public URL stay the same. With a playoff the league page and the public page have the tabs **Table** (the regular season, frozen once the playoff exists, with the playoff line) and **Playoff** (the bracket), plus Schedule, which lists both, with a "Playoff" label on the playoff matches. The Playoff tab opens by default while the playoff runs and after it ends; the Table tab stays one tap away. The dashboard card shows "Playoff" next to the status while it runs.
- Pairing: standard seeding (1 vs N, 2 vs N-1, ...), byes to the top seeds. Removing the playoff is allowed until a playoff match has started; a league that was FINISHED before goes back to FINISHED.

### 9. Visualisation (S153, S155)

- `BracketView` (component, pure presentation): input is the list of nodes with resolved team names, logos, scores and states; output is columns per round with round titles, node cards and connector lines drawn by a `CustomPainter`. Node height and gaps double per round so each node sits between its two feeders. Third place node under the final.
- Node card: two rows (logo `TeamAvatar`, name or placeholder label, sets won); winner in bold; badges for "bye", time and court, live (S86 live state) and finished. Placeholders: "Winner QF2", "1st group A", "Best 3rd place #1", "5th in table".
- Size: generated from `P` (2 to 64). Wide screens: whole bracket, horizontal scroll if needed. Phones: `InteractiveViewer` with pan and pinch zoom, opening scrolled to the first round with an unfinished match; round titles stay visible.
- Tap on a node with a match opens the match page (`/matches/:id` for owners, the public match page otherwise).
- Before the bracket exists (groups still running) the Bracket tab shows a preview built from the settings with group placeholders, so teams can see their path.
- Groups tab: one `StandingsTable` per group with the qualification line and the "equal" mark; group matches below.
- The dev gallery gets bracket samples for 2, 5, 8, 15 and 64 teams.

### 10. Slices

| ID | Slice | Layer |
|---|---|---|
| S146 | Group sizes and draw options (the draw runs in the database, S151) | domain |
| S147 | Group ranking, tie-breaks and qualification | domain |
| S148 | Knockout bracket builder | domain |
| S149 | One-day timetable | domain |
| S150 | Tournament schema and RLS | backend |
| S158 | Match rules: schema, validation and the VolleyRef contract | backend + contract |
| S151 | Tournament RPCs, advancement, lifecycle and locks | backend |
| S160 | Walkover result | backend + UI |
| S161 | Redraw by the league owner and the public draw log | backend + UI |
| S152 | Tournament service, models and fakes | services |
| S159 | Match rules in the app: model, scoring, result entry, settings form | domain + UI |
| S153 | Bracket view component | components |
| S154 | Create a tournament and draw the groups | UI |
| S155 | Tournament pages: groups, bracket, knockout generation (admin and public) | UI |
| S157 | Playoff auto-generation in the database (SQL ranking with Dart parity) | backend |
| S156 | League playoff stage | UI |

S146, S147, S148, S149 and S153 are pure Dart or presentation and can start right after this record is approved; S150 needs S56 (`has_league_role`).

## Files to create / change

| Path | Action | Purpose |
|---|---|---|
| `specification/2026-12-29_1100-tournaments-design-record.md` | create | this record |
| `specification/roadmap.md`, `specification/dependency-graph.md` | change | register S145-S161 |

## Service API

None (see S152).

## Controller API

None (see S154, S155, S156).

## l10n keys

None (each UI slice lists its keys).

## Acceptance criteria

- [x] The owner has confirmed T1-T17 (approved 2026-12-29; Q1-Q7 decided 2026-12-29), recorded in section 0.
- [x] S146-S161 exist, are registered in `specification/roadmap.md` (v0.10.0) and `specification/dependency-graph.md`, and `scripts/check_specs.sh` passes.

## Tests to write

None (design record).

## Open questions

- **Q1 Match format.** Decided by the owner 2026-12-29: matches to two won sets are supported, and VolleyRef receives the match rules (sets to win, timeout 30 or 60 s, 6 or 8 substitutions, extensible) after the claim. Contract agreed with the VolleyRef session on 2026-12-29: S158 (schema, validation, contract), S159 (app).
- **Q2 Cross-group comparison.** Decided 2026-12-29: option B (T9).
- **Q3 Draw.** Decided 2026-12-29: the draw runs in the database, no manual grouping (T11, T12); a redraw only by the league owner, see Q7.
- **Q4 Walkover.** Decided 2026-12-29: a walkover flag scored as a full win (T16, S160).
- **Q5 Playoff after FINISHED.** Decided by the owner 2026-12-29: allowed until archive, plus automatic generation at the end of the regular season (T15, section 8).
- **Q6 Halves.** Decided 2026-12-29: yes (T17).
- **Q7 Draw by mistake.** Decided 2026-12-29: the league owner (not league admins, not the platform admin) may cancel a draw and draw again with a public reason, while no match has started, after an alert dialog with an acknowledgement checkbox saying that the event goes to the public log. Every draw keeps its full result in an append-only public log (`league_draws`), and the number of redraws is shown, so anyone can check that the owner did not redraw to favour a team (S161). The log is also meant for the future public league landing page (Backlog).
- **Q8 Ties that decide nothing and the two hand orders.** Decided by the owner 2026-12-29 after the S147 review: a group tie blocks only when its order changes the qualifiers or the seeding (S147 criterion 5 stays); `manual_rank` for ties inside a group and a separate `cross_rank` for ties across groups (T8, section 4).
- **Q9 Number of groups.** Decided by the owner 2026-12-29 after the S146 review: at most 16 groups ('A' to 'P'); `validGroupCounts` never offers more and `groupSizes` refuses more (S146 fix).

## Done when

- [x] Owner decisions recorded in section 0 (status Approved)
- [x] Slices registered and `scripts/check_specs.sh` green
- [ ] One PR
