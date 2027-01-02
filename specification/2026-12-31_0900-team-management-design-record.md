# S172 Team management (player notes, player accounts, VolleyRef sync): design record

**Status:** Draft | **Release:** v0.11.0 Team management | **ID:** S172

**Depends on:** `2026-12-09_1300-teams-and-managers-design-record.md`, `2026-12-09_1305-app-config-remote-values.md`, `2026-12-09_1315-team-roster-schema.md`, `2026-12-09_1335-my-teams-and-team-editor-ui.md`, `2026-12-09_1355-gamegrid-privacy-policy-and-consent-texts.md`, `2026-12-09_1405-player-photos-storage.md`, `2026-12-09_1410-statistician-role-schema.md`, `2026-12-09_1420-match-statistics-and-volleyref-access.md`, `2026-12-28_1030-role-based-dashboard.md`, `2026-12-29_1125-tournament-schema-and-rls.md`

## TLDR

Owner request 2026-12-31, from the feedback of a VolleyRef user: a coach wants a squad of up to 30 players with remarks, things to train, strengths and weaknesses for each player, and wants to share them with the players. v0.11.0 turns the team feature (S90) into team management: staff write dated notes about players, players get an account linked to their roster entry and see the notes the team chose to show, the team syncs to VolleyRef for its managers, staff and players, referees download the teams of their event, and the statistics report of VolleyRef is stored on the team's account as a PDF. This reverses decision D9 of S90 (no player accounts). This spec is the design record: decisions, model, access rules, privacy rules and the split into slices. It contains no code.

## Goal

One agreed model for team management before any schema is written, built on `team_profiles`, `team_managers`, `team_people` and the staff link of S108, so that the existing roster, statistician role, statistics access and public projection keep working.

## Non-goals

- No implementation here (the slices of section 11 do it).
- No in-app chat, comments or replies on notes (decision T3).
- No accounts for minors and no parent accounts (decision T2).
- No health or medical data, in any field (decision T4).
- No training planning or attendance (Backlog, decision T12).
- No subscriptions, payments or price list (decision T9 designs only the flag and the check).
- No per-player statistics numbers in the web app; the statistics content format still belongs to VolleyRef (S110). Only the PDF file is stored.
- No change to league roles, referee roles or the public team page.

## Legacy behaviour reference

NEW scope. No legacy inventory id. It changes S90 decision D9 and the Backlog row "Player profiles, player accounts, player self-consent link" (see decision [0026](../docs/decisions/0026-team-management-and-player-accounts.md)).

## Design notes

### 0. Decisions (owner, 2026-12-31)

| # | Topic | Decision |
|---|---|---|
| T1 | Direction | Team management is the next growth area after league management. It is a cheaper and simpler alternative tied to VolleyRef, not a competitor of full club systems. Volleyball first; names in the schema stay sport-neutral where that costs nothing. |
| T2 | Age | The product is described as 18+ for now. Only adults get an account. |
| T3 | Chat | No chat in the app. |
| T4 | Health data | Entering health data is forbidden. The measures M1 to M3 of section 8.2 are mandatory for every slice of this release. |
| T5 | Player accounts | A roster entry can be linked to an account. Reverses S90 D9. |
| T6 | Visibility | The team decides what players see: a team default for each note category and an override for each player. |
| T7 | Who writes notes | Managers and linked staff (assistant coach, statistician and the head coach) may write notes. |
| T8 | VolleyRef team limit | Teams that reach VolleyRef by sync do not count towards its limit of saved teams. |
| T9 | Paid | Team management is designed as a paid feature from the start. The flag is false at deploy, so everything is free until the owner turns it on. Subscriptions are considered later. |
| T10 | Statistics PDF | VolleyRef uploads the statistics PDF to the team's account only after the statistician confirms. No automatic upload. |
| T11 | Event teams for referees | A referee assigned in a league or tournament downloads its teams to VolleyRef. They do not count towards the limit and are removed from the device after the event ends. |
| T12 | Training planning | A good later feature. Not in v0.11.0. |
| T13 | Other staff roles | `physiotherapist`, `doctor`, `team_manager`, `board_member` and `president` get no access to notes. |
| T14 | Drafts | All note writers of a team see each other's drafts (shared notebook). |
| T15 | Plan | The team is entitled, not the user. Paid parts: notes, player accounts, report archive. When the plan ends, everyone in the team loses access to the paid parts and sees a message. Price by tier of bought "accesses" (seats), for example 10 for 30 PLN, 20 for 50 PLN, 40 for 70 PLN. |
| T16 | Notes in VolleyRef | Web only in v0.11.0. |
| T17 | Reports for players | Whether players read the statistics reports is a setting in the team management panel. |
| T18 | Author, notification | The player does not see who wrote a note. Notification in the app only in v0.11.0. |
| T19 | Minors in event teams | Number and position only. The minor mark is the checkbox; no birth date is collected or sent. |
| T20 | Match squad | Chosen in the web app, in two ways: the league admin on the match screen, or the owner of the linked team in the team panel. Statisticians and referees receive the ready squad in VolleyRef. Squad management stays in the web app. |
| T21 | Event teams | Teams of the referee's own matches for a league, all teams for a one-day tournament. Referees are assigned over time (for example a week before a match), so the list grows with each sync. On purge the names leave the referee's history but stay in reports already made. Event teams are used only in the league match. |
| T22 | Live sharing | Sharing with player names is blocked in VolleyRef for synced and event teams. Live data of a league match is shown by the web app. |
| T23 | Synced teams on the device | Read-only, with "copy to my teams"; deleted on sign-out. |
| T24 | Who sends the PDF | Managers and statisticians of the team. |
| T25 | Seats | One seat is one linked account of a player or a staff member. Roster entries without an account use no seat. Managers use no seat. |
| T26 | Data after the plan ends | Kept for 3 months, then the notes and reports of the team are deleted. |
| T27 | Minor rule | The optional birth year stays, but the app no longer derives "minor" from it, because the age differs by country and law. The checkbox is the only mark. Amends S90 D5. |
| T28 | Match squad size | Up to 14 players (FIVB rule), changeable until the match starts. |
| T29 | Friendly matches | The web app gets friendly matches: a team owner organises a match and can invite another team. They also give a match outside a league a squad. |
| T30 | Code structure | Before v0.11.0 the app code is regrouped by context (competitions, teams, officiating, statistics, accounts, plans) with a glossary, as a step of its own, so v0.11.0 is built on the new structure. Decision 0027, spec S188. |

### 1. What exists today (dev, v0.9.3)

- `team_profiles`, `team_managers` (roles `owner`, `manager`, limit `max_teams_per_manager` from `app_config`), `team_people` (roster and staff, cap of 40 rows per team in `team_people_enforce_cap`, so a squad of 30 fits).
- `team_people` is read and written only by the managers of the team. Nobody else reads it; the public projection is S95.
- S108 links a staff entry with the role `statistician` to an account through a single-use link (`team_staff_links`, `create_staff_link`, `claim_staff_link`, `link_staff_self`, `unlink_staff`, `my_staff_links`). No other entry can be linked.
- S110 stores match statistics as an envelope (`match_statistics`, JSON up to 256 KB) with an access list (`team_statistics_grants`, `can_view_team_statistics`). The web app does not read the content.
- S139 builds the dashboard from sections unlocked by role; S141 adds the notifications section.
- `app_config` holds operator values; `app_config_int` reads integers.
- Storage is not used yet. S103 (player photos, v0.10.0) is the first bucket.

### 2. People, accounts and access levels

The link of S108 is generalised: any entry of an adult can be linked to one account.

| Access level | Who | Source |
|---|---|---|
| manager | team owner and managers | `team_managers` (unchanged) |
| staff | a linked entry with a coaching role: `head_coach`, `assistant_coach` or `statistician` | linked `team_people` row |
| player | a linked entry with the role `player` | linked `team_people` row |

Rules:

- One account per entry, and one entry per account in a team. An entry with both a coaching role and `player` (S136) has the staff level.
- An entry marked as a minor (`team_person_is_minor`) cannot be linked (T2). The invited person confirms being an adult when accepting; the confirmation is stored with a text version, like the S109 declaration.
- The invitation is the existing single-use link (7 days, token shown once, only the hash stored). The statistician link keeps working unchanged; the new link kinds reuse its table and rate limit.
- A manager or the linked person removes the link. The entry and its notes stay, because they belong to the entry. Deleting the entry deletes its notes (cascade).
- A linked member reads a roster projection of the own team through an RPC: name, alias, jersey number, position and roles. Birth year, gender, height, the minor flag and the consent fields stay manager-only.
- The other staff roles of `team_role` (`physiotherapist`, `doctor`, `team_manager`, `board_member`, `president`) give no access in v0.11.0 (open question 1).

New helpers (names are proposals for the slice): `team_access_level(p_team_profile_id)` returning `manager`, `staff`, `player` or null, and `can_write_team_notes(p_team_profile_id)`.

### 3. Notes

A note is a dated entry about one person, not a field that is overwritten. A history of entries shows progress over a season.

Proposed table `team_person_notes`:

| Column | Meaning |
|---|---|
| `person_id`, `team_profile_id` | the roster entry and its team |
| `category` | `remark`, `to_train`, `strength`, `weakness` (sport-neutral names) |
| `body` | plain text, 1 to 2000 characters |
| `status` | `draft` or `published` |
| `author_id` | the account that wrote it; null after that account is deleted |
| `created_at`, `updated_at`, `published_at` | timestamps |

Rules:

- Managers and staff write, edit and delete notes (T7). Staff edit and delete their own notes; managers any note of the team.
- All note writers of the team see every note of the team, drafts included: it is a shared notebook (open question 2).
- A player never sees a draft, and never sees a note about another player.
- No history table. An edit overwrites; a delete is a hard delete (same reasoning as S93: a history would be one more store of personal data).
- A cap on notes per person from `app_config` (proposed `max_notes_per_person`, 300), enforced in the database.
- Free text only. No attachments in v0.11.0.

### 4. Visibility (T6)

- Team default: for each category, `staff_only` or `player`. A new team starts with every category `staff_only`, so nothing is shown before the team decides.
- Player override: for each category, an optional value that replaces the team default for that player.
- A player sees a note when it is `published` and the effective value of its category for that player is `player`.
- Changing a setting takes effect at once, in both directions.
- The rule is enforced in the database: the player reads notes only through an RPC (or a policy) that applies it. Hiding in the client is not enough (CLAUDE.md, RLS is the boundary).
- A setting hides a note in the app. It does not remove the person's right of access (section 8.3).

### 5. Player view and notifications

- A linked player gets a dashboard section for the team (S139 pattern) and a read-only page: team name and logo, the roster projection, the own card with the visible notes by category and the own availability status.
- When a note becomes visible to a player, the player gets one in-app notification for that team in the notifications section (S141). No e-mail in v0.11.0, no reply (T3).
- Staff get the same dashboard section with the notebook.

### 6. Paid feature flag (T9)

- New operator value in `app_config`: `team_management_requires_plan`, client visible, default false.
- New helper (proposal) `team_has_feature(p_team_profile_id, p_feature)`. While the flag is false it returns true for every team. When the flag is true it returns true only for a team with an entitlement. The entitlement table is designed in the flag slice but stays empty; how a team gets an entitlement (subscription, grant by the platform admin) is a later spec.
- Every write of a paid part calls the helper and raises `plan_required` when it returns false. The client reads the flag only to show the state; the database decides.
- Paid parts (T15): notes, player accounts, the statistics report archive. Free parts: roster and staff (already shipped), team sync to VolleyRef, match squads and event teams for referees, because leagues and referees need them.
- The team is entitled (T15). An entitlement has a number of seats ("accesses") and an end date. The seat tiers and prices are operator values, not code. The roster cap of 40 rows fits the largest example tier.
- A seat is used by each linked account of a player or staff member (T25). Linking one more account than the seats allow raises `seats_exhausted`. Unlinking frees the seat.
- When the flag is on and a team has no valid entitlement, managers, staff and players lose access to the paid parts, reads included, and see a message that the plan has ended (T15). Nothing is deleted at that moment.
- Because a blocked team still holds personal data, two things stay possible without a plan: the owner deletes the team's notes and reports, and an access request of a person is answered (section 8.3). The notes and reports of a team without a plan are deleted 3 months after the plan ended (T26); the managers are told the date in the "plan ended" message. A scheduled job does the deletion. Lawyer item.
- When the flag is off, nothing is blocked and no seats are counted.

### 7. VolleyRef

The contract (`docs/referee-app-contract.md`) lists "Teams and players roster" as out of scope today. v0.11.0 adds it. The VolleyRef side is analysed by the VolleyRef session on its branches `v0.7.0` and `feat/league-match-claim`; section 7.4 holds the result.

#### 7.1 Team sync

- New RPC (working name `my_synced_teams`): the teams where the caller is manager, staff or player, each with the caller's access level, name, logo, the roster projection of section 2 and a revision value so the app can skip unchanged teams.
- VolleyRef stores them for offline use. They do not count towards its limit of saved teams (T8).
- The web app is the source of truth for a synced team. VolleyRef does not edit it in v0.11.0.
- Notes are web only in v0.11.0 (open question 4).

#### 7.2 Event teams for referees (T11)

- New RPC (working name `my_event_teams`): for every league or tournament that is not FINISHED and in which the caller has a confirmed referee assignment (`match_referees`), the event id, name, end date and the teams with match-sheet fields only: jersey number, name, position, captain. No notes, photos, statistics, birth year or gender.
- An entry of a minor is returned with number and position only, as on the public team page (S95). Lawyer item.
- A league entry without a linked team profile, or with an empty roster, is returned with its name only.
- VolleyRef keeps event teams in a separate read-only list, outside the limit, and deletes them when `purge_after` has passed. `purge_after` is the event end date plus a grace period (proposed `event_teams_grace_days` in `app_config`, default 3), sent by the server and refreshed on every sync, because a league can be extended by a playoff (S156).
- The server stops returning the teams when the event is FINISHED and the grace period has passed, or when the assignment is removed. The app deletes what the server no longer returns.
- Today a referee is assigned to a match, not to a league. "Assigned in the event" means at least one confirmed assignment in it.

#### 7.3 Statistics report as a PDF (T10)

- VolleyRef already builds a statistics PDF. After the statistician confirms, the app uploads it to a private bucket (proposed `team-statistics-reports`).
- Metadata table (proposal) `team_statistics_reports`: team profile, optional match id, title, match date, size, uploader, created at. The match id is optional because VolleyRef also records statistics of matches that are not in a league.
- Upload: a statistician or manager of the team. Limits: `application/pdf`, a size limit agreed with VolleyRef (proposed 5 MB), a cap on reports per team from `app_config`.
- Read: for a league match, the readers of `can_view_team_statistics` (statisticians, managers, grantees); for a report without a match, managers and staff. Readers get signed URLs valid 1 hour, never a public URL (S103 pattern). Whether players read the reports is a setting of the team, off by default, changed in the team management panel (T17).
- A manager deletes a report; deleting the team deletes its reports and files.
- The web app does not parse the PDF. A small versioned per-player summary next to the PDF, which would put numbers beside a "to train" note, is a Backlog item.

#### 7.4 VolleyRef side (analysis of the VolleyRef session, 2026-12-31)

Read from the VolleyRef branches `v0.7.0` and `feat/league-match-claim`, not from `master`. Nothing was run, so the PDF size is an estimate.

**State today**

- All SMYLE (Supabase) code of VolleyRef (sign-in, claim, live push, result, match rules) is only on `feat/league-match-claim` (VolleyRef PR 141, not merged). Everything in this section is built after that merge.
- Saved teams (`TeamPreset`) are local only: name, two colours and players with one name string, a number and a position. No alias, no staff, no remote id. The limit of 3 for the free tier is checked on the device only.
- The app knows the user id and e-mail of the SMYLE account. It reads no roles and no teams. A referee gets a match only by the QR claim; `my_assigned_matches` (S75) is not used yet.
- The statistics PDF is built in memory and handed to the system share sheet. A statistics session is not linked to a league match or a team, and `submit_match_statistics` is not called by the app.
- The paid tiers of VolleyRef are Google Play purchases bound to an anonymous Firebase identity. There is no link to the SMYLE account.

**Consequences for the web side (binding for S179 and S180)**

- **Two kinds of team id.** `my_synced_teams` returns the team profile id. `my_event_teams` returns the league entry id, the same id as `home.id` and `away.id` of the claim header and `p_team_id` of the statistics RPCs, so VolleyRef can attach a roster to a claimed match. The contract states which is which.
- **Full snapshot, no delta.** Each call returns everything; a team or event missing from the answer is deleted on the device. Both answers carry `format_version` and `server_time`.
- **Player fields for the app:** a stable `player_id` (the roster row id, never the account id), one display `name` built by the server (alias, otherwise first and last name), `jersey_number`, `position` (`setter`, `outside_hitter`, `middle_blocker`, `opposite`, `libero` or null), `is_me`. The web also has the position `defensive_specialist`, which VolleyRef does not know; the contract says how it is sent (proposal: as null until VolleyRef adds it). The web allows the number 0; VolleyRef treats 0 as "no number", so the contract says how 0 is sent. Numbers are already unique in a team (`team_people_jersey_unique`).
- **Entitlement as data.** The server is the only authority for the paid flag. `my_synced_teams` returns `entitled` for each team and never raises for a team without a plan. VolleyRef keeps only its own kill switch and does not copy the web flag.
- **Event teams:** `purge_after` is computed by the server; the contract defines a missing end date.
- **Upload:** an RPC checks the role and returns a signed upload URL and the path `<team_profile_id>/<session_id>.pdf`; the session id comes from VolleyRef, and a second upload of the same session by the same person replaces the file. Metadata sent by the app: optional match id, opponent name, start and end time, mode, number of sets, language, app version, size, file name. Errors: `not_authenticated`, `not_team_statistician`, `plan_required`, `statistics_file_too_large`, `invalid_statistics_file`. Estimated size 50 to 300 KB; the limit of 5 MB stays.
- **Squad of 30.** VolleyRef copies the whole saved roster into a match or statistics session and its statistics screen is built for about 14 players. Decision T20: the match squad is chosen in the web app (section 7.5) and VolleyRef receives it ready, so VolleyRef needs no selection screen for league matches.

**VolleyRef work (specs in the VolleyRef repository, in order)**

0. Merge VolleyRef PR 141; coordinate with its queued spec on the saved-team limit after a lapsed plan, which edits the same list and pickers.
1. Synced teams, data: model, a store separate from the saved teams (so the limit code is untouched), sync on sign-in, start and resume, wipe on sign-out, kill switch, entitlement field, exclusion from the Android backup.
2. Synced teams, UI: list in sections, read-only detail, both team pickers, "copy to my teams", match squad selection.
3. Assigned matches without a QR (`my_assigned_matches`), needed for event teams without a claim.
4. Event teams: read-only store, download, automatic attach to the claimed match, purge.
5. Statistics session linked to a team, and the PDF upload with confirmation.
6. Later: per-player summary through the existing statistics envelope (S110).

**Privacy findings for the policies (S182)**

- Rosters, statistics sessions and match history are stored on the phone in the app's preferences, not encrypted beyond the app sandbox, and may be part of the user's Android backup (to verify; the new stores should be excluded).
- VolleyRef has no background worker: event teams are deleted at the next app start after `purge_after`, not at the date itself. The app also deletes event teams not refreshed for a number of days.
- Copies survive the purge: player names stay in finished statistics sessions, match history and PDFs already shared (open question 10).
- When a match is shared live, team names and shirt numbers go to Firestore (open question 11).
- VolleyRef has no age gate and no health data hint; both are handled at sign-up and in the web editor. The Play Console data safety form needs an update.
- While the flag is off, a free VolleyRef user can create teams on the web and sync them, which goes around the limit of 3 saved teams. This follows from T8 and is accepted.

#### 7.5 Match squad (T20)

- A match squad is the list of roster entries of one team for one league match. It is stored in the web app (proposal: `match_squads`, keyed by match and league entry, holding roster row ids).
- Two ways to set it: the league owner or admin on the match screen, and the owner of the linked team in the team panel. Both edit the same list; the last write wins.
- VolleyRef receives the squad with the event teams (referee) and with the synced team for that match (statistician). Without a squad, the whole roster is sent.
- The league admin sees the roster of a linked team only as far as needed to pick the squad: name, number, position. This is a new reader of roster data and goes into the policy (section 8.1).
- Up to 14 players (FIVB), changeable until the match starts (T28). The database enforces both.
- A match outside a league gets its squad through a friendly match (section 7.6). A statistics session in VolleyRef that belongs to no web match receives the whole roster; what VolleyRef does with more than 14 players there is decided in its own spec.

#### 7.6 Friendly matches (T29)

- A friendly is a match outside a league. An owner or manager of a team creates it with date, time, place and match rules (S158), and invites another team found by the team search (S94). The managers of the invited team accept or decline in the notifications section (S141 pattern).
- Both teams set their own squad (section 7.5; there is no league admin). Their statisticians record statistics in VolleyRef and send the report with the match id.
- The main design point of the slice: `matches`, the statistics RPCs and the referee RPCs are keyed by a league and by league entries today (`matches.league_id` is required, `match_league_immutable`). The slice decides between a separate table for friendlies and a match row without a league, and how the statistics RPCs reach it.
- Defaults for the slice, to be confirmed in its spec: the opponent can also be typed as a name when it has no team profile (then it has no roster); a friendly has no referee assignment in v0.11.0; the result is optional and entered by the organiser; a friendly is never public; organising a friendly is a paid part, being invited is free.

#### 7.7 Coordination with the VolleyRef session (blocker)

The VolleyRef-side specs are not written in this repository. They are listed in section 7.4 and belong to the VolleyRef repository. To keep both sides in step, the following is an order, not advice, for every agent that implements or orchestrates S179, S180, S183 or S186, or any later spec that changes `docs/referee-app-contract.md`:

1. **Before any code,** find the Claude session that works in the VolleyRef repository (`refereeApp`) in the list of running sessions and send it the contract part of the spec: RPC names, arguments, answer shapes, error identifiers, and what the device must store or delete.
2. **Wait for its written answer.** Do not continue on an assumption. Reading the VolleyRef repository yourself does not replace the answer.
3. **Record the answer** in the spec under `## VolleyRef coordination`: date, session, the branches it read, what it confirmed or asked to change, and the id and file of the VolleyRef-side spec for that part. A requested change that alters this spec goes into its `## Backtrack`.
4. **Ask the owner which VolleyRef branches are the source of truth** and pass that on. On 2026-12-31 they were `v0.7.0` and `feat/league-match-claim`, not `master`.
5. **Every later change** of an RPC shape, field or error identifier is sent to the VolleyRef session before the pull request is opened.

This is a blocker. If no VolleyRef session is running, if it does not answer, or if it reports that the VolleyRef-side spec does not exist, the agent stops and hands the task back to the owner. The verifier of such a spec fails it when `## VolleyRef coordination` is empty.

The release v0.11.0 is not done until the VolleyRef-side specs of section 7.4 exist in the VolleyRef repository.

### 8. Personal data and GDPR (RODO)

> **Engineering analysis, not legal advice.** The lawyer items go to `hitl-todo.md` with the policy slice. Section 8 of S90 still applies; this section adds to it.

#### 8.1 New data

| Data | Who reads | Purpose | Legal basis (proposal) |
|---|---|---|---|
| Account link of a player or staff entry | managers, the person | give the person access to the own team | contract with the account holder |
| Adult declaration of the linked person (version, time) | operator | apply T2 | legal obligation / child protection |
| Notes about a person | managers, staff; the person as far as section 4 allows | training work of the team | legitimate interest of the team; lawyer |
| Visibility settings | managers, staff | apply T6 | legitimate interest |
| Availability status (section 8.2, M3) | managers, staff, the person | plan a match or training | legitimate interest |
| Statistics report (PDF) | section 7.3 | match analysis | legitimate interest of the team |
| Event teams on a referee's device | the referee | fill the match sheet | legitimate interest of the league |
| Match squad (roster rows of a team for a match) | league owner and admins, team managers, the referee and statisticians of the match | match sheet | legitimate interest of the league and the team |
| Entitlement of a team (seats, end date) | team managers, operator | apply the plan | contract |

Notes are evaluations of a person written by someone else. They are personal data of the player and of the author.

#### 8.2 Health data (art. 9): mandatory measures (T4)

A ban in the terms shows that the service is not meant for health data and puts the duty on the person who types. It does not make art. 9 go away when someone types such data anyway, because the data is then stored. So the ban comes with measures in the product. **Each of M1 to M3 is mandatory: every slice spec of this release that touches a free-text field, the roster or the policies names the measure it implements, and the release does not ship without all three.**

| # | Measure | Where |
|---|---|---|
| M1 | A visible hint at every free-text field about a person: do not enter health or medical information. The hint is next to the field, not only in the policy. EN and PL. | notes UI, any later free-text field |
| M2 | The terms and the privacy policy forbid health data and describe how to report such an entry and how it is removed: the manager deletes it, and anyone can report it to the operator by e-mail, who deletes it. | policy slice |
| M3 | An availability status without a reason: `available`, or `unavailable` with an optional "until" date. There is no reason field, so a coach can record that a player is out without writing why. | roster schema and UI |

The staff roles `physiotherapist` and `doctor` exist in `team_role`. They give no access to notes in v0.11.0, and the ban applies to everyone.

#### 8.3 Right of access (art. 15)

A hidden note is still personal data of the player. The visibility setting does not answer an access request. The notes slice gives the manager an export of every note about one person (hidden and draft included), so the manager or the operator can answer a request; the policy describes the path. Whether hidden notes fall under an exception is a lawyer item.

#### 8.4 Other points

- **Erasure and retention.** Notes live as long as the roster entry. Deleting the entry, the team or (for a linked person) asking the manager or the operator removes them. Deleting an author's account keeps the note and clears the author.
- **Adults only.** No link for a minor entry (section 2). The roster may still hold minors under the S90 rules; they get no account and no player view.
- **Devices.** Synced teams and event teams are stored on the phone by VolleyRef. The VolleyRef policy (`web/policies/volleyref/`) names this, and the automatic deletion of event teams.
- **Processors.** Supabase Storage holds the PDF files (already a processor).
- **Declaration.** The manager declaration and the consent text versions (S101) get a new version that covers notes, the invitation of players and the health data ban.

### 9. Other sports

Category names, the access levels and the visibility model do not mention volleyball. The volleyball parts stay where they are today (`volleyball_position`, staff roles). Nothing is generalised in v0.11.0; the design only avoids new volleyball-only names.

### 10. Not in v0.11.0

Training plans and attendance (T12), player self-assessment and season goals, a per-player statistics summary, attachments on notes, notes in VolleyRef, subscriptions, parent accounts. They go to the Backlog.

### 11. Slices

Each slice has its own spec file (S173 to S187) and lists the measures of section 8.2 it implements.

| ID | Slice | Layer | Depends on |
|---|---|---|---|
| S173 | Team member links: link kinds for players and coaching staff, adult declaration, access level helpers, roster projection for members | backend | S108 |
| S174 | Paid feature flag: `team_management_requires_plan`, `team_has_feature`, entitlement table with seats and end date (empty at deploy), `plan_required`, the "plan ended" state | backend | S91 |
| S175 | Player notes: table, visibility settings, availability status (M3), RPCs, export for access requests, pgTAP | backend | S173, S174 |
| S176 | Notes in the team editor: notebook, visibility settings, hint (M1), availability | UI | S175, S97 |
| S177 | Member invitations: invite a player or staff member, accept page with the adult declaration | UI | S173, S109 |
| S178 | Player and staff view: dashboard section, own card, notification | UI | S175, S177, S139, S141 |
| S179 | VolleyRef contract: `my_synced_teams` and `my_event_teams`, contract document | backend | S173, S150 |
| S180 | Statistics reports: bucket, metadata, upload and read rules, contract document | backend | S103, S110, S174 |
| S181 | Statistics reports on the team page, with the setting "players read reports" | UI | S180 |
| S182 | Policies, terms and consent texts for v0.11.0 (M2), lawyer items in `hitl-todo.md` | content | S101 |
| S183 | Match squad: schema, RPCs for the league admin and the team owner, part of the VolleyRef answers | backend | S173, S179 |
| S184 | Match squad UI: match screen (league admin) and team panel (team owner) | UI | S183 |
| VolleyRef | Specs in the VolleyRef repository, from section 7.4. Written by the VolleyRef session; contacting it is a blocker (section 7.7) | app | S179, S180, S183, S186 |

| S185 | Minor rule by checkbox only (T27): `team_person_is_minor` without the age rule, backfill so nobody stops being a minor by the change, `minor_age_threshold` retired | backend | S93 |
| S186 | Friendly matches: schema, invitation, squad and statistics access | backend | S183, S94 |
| S187 | Friendly matches UI: create, invite, accept, squad | UI | S186, S184 |

Prerequisite (T30): the regrouping of the app code by context is done between v0.10.0 and the first slice of this release. It is decision 0027 and spec S188 (release v0.10.1) and is not part of this design.

Order: S173, S174, S175 and S176 answer the user's feedback without player accounts and can ship first. S182 is drafted early and must be merged before S177 and S178 reach production. S179 and S180 can run in parallel with the UI slices.

## Files to create / change

| Path | Purpose |
|---|---|
| `specification/2026-12-31_0900-team-management-design-record.md` | this record |
| `specification/roadmap.md`, `specification/dependency-graph.md` | release v0.11.0, row and node S172, Backlog row for player accounts |
| `docs/decisions/0026-team-management-and-player-accounts.md`, `docs/decisions/README.md` | owner decision, index |
| `specification/2026-12-09_1300-teams-and-managers-design-record.md` | D9 marked as amended by decision 0026 |

## Service API

None (design record).

## Controller API

None (design record).

## l10n keys

None here. The slices add them in both ARB files.

## Acceptance criteria

- [ ] Section 0 records every owner decision of 2026-12-31 and decision 0026 exists and is indexed.
- [x] Section 7.4 holds the VolleyRef analysis.
- [x] Every open question below is answered or has its default confirmed by the owner.
- [x] The slices of section 11 exist as spec files and are registered in the roadmap and the dependency graph.
- [ ] `scripts/check_specs.sh` passes.

## Tests to write

None (design record). The slices name their tests; every new table and RPC gets pgTAP tests for anon, a stranger, player, staff and manager.

## Open questions

Every question of the three rounds was answered by the owner on 2026-12-31 (T13 to T30 in section 0). None is open for this record. The points below are left to the slice that owns them, each with its default:

1. Friendly matches (S186): the defaults of section 7.6 (typed opponent name, no referee, optional result, never public, paid for the organiser).
2. Notification transport after v0.11.0 (e-mail, push): not decided; see decision 0026.
3. Lawyer items (S182): notes as personal data and the right of access to hidden notes, the 3-month retention, names of minors on a referee's device, the league admin as a reader of the roster for the squad.

## Done when

- [ ] The owner approves the record (status `Approved`).
- [ ] Acceptance criteria all checked; roadmap row and spec header status updated.
