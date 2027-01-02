# 0026 Team management and player accounts

**Date:** 2026-12-31 | **Decided by:** owner | **Specs:** S172 | **Amends:** S90 decisions D9 (no player profiles, no player accounts, not planned) and D5 (minor by age threshold)

## Context

A VolleyRef user asked for squads of up to 30 players with remarks, things to train, strengths and weaknesses for each player, shared with the players. S90 (2026-12-09) decided that players get no profile and no account. The team feature since then (roster and staff, statistician link, statistics access list, role-based dashboard) holds most of what such a feature needs.

## Decision

- **Team management is the release v0.11.0.** It is a cheaper and simpler alternative tied to VolleyRef, not a competitor of full club systems. Volleyball first, open to other sports later.
- **Players get accounts.** A roster entry of an adult can be linked to an account. D9 of S90 no longer holds for adults.
- **18+ for now.** No accounts for minors, no parent accounts.
- **No chat in the app.**
- **Health data is forbidden.** The three measures of S172 section 8.2 (hint at the field, terms and removal procedure, availability status without a reason) are mandatory for every spec of the release.
- **The team decides what players see:** a default for each note category and an override for each player.
- **Managers and linked staff write notes** (head coach, assistant coach, statistician).
- **Paid by design, free at deploy.** The database checks a feature flag that is false at deploy. The team is entitled, not the user. When a plan ends, everyone in the team loses access to the paid parts and sees a message. Price by tier of bought seats ("accesses"), for example 10 for 30 PLN, 20 for 50 PLN, 40 for 70 PLN. Payments and subscriptions are a later spec.
- **Match squads are managed in the web app:** by the league admin on the match screen or by the owner of the linked team. VolleyRef receives the ready squad.
- **Notifications** are in the app only in v0.11.0. E-mail or push comes later. The transport is not decided: the owner asked about Kafka; the engineering recommendation is to extend the existing outbox (S104), which already gives retries and no duplicates at this volume.
- **VolleyRef:** synced teams do not count towards its limit of saved teams; a referee assigned in an event downloads its teams, which are removed from the device after the event; the statistician confirms the upload of the statistics PDF to the team's account.
- **Seats and retention.** One seat is one linked account of a player or staff member; managers and entries without an account use none. The notes and reports of a team are deleted 3 months after its plan ended.
- **Minor rule.** The checkbox is the only mark of a minor; the app no longer derives it from the birth year, because the age differs by country and law. Amends S90 D5.
- **Match squad** of up to 14 players (FIVB), until the match starts.
- **Friendly matches** are added: a team owner organises a match and can invite another team.
- **Code structure.** Before v0.11.0 the app code is regrouped by context, with its own decision record and spec.
- **Training planning** is a later idea, not in v0.11.0.

## Reasoning

- League management is used by a few organisers a few times a season. A team and its coach use the app every week and bring more accounts.
- The pieces exist on the market one by one. The link of league, referee app, statistics and team in one product is the difference.
- Adults only keeps parent accounts and consent of minors out of the first version.
- A flag checked in the database from the first day avoids rebuilding access rules when the feature becomes paid.

## Consequences

- The privacy policies of GameGrid and VolleyRef, the terms and the manager declaration need new text before player accounts ship. Lawyer items go to `hitl-todo.md`.
- A hidden note is still personal data of the player; the right of access is answered through the manager or the operator.
- The VolleyRef contract gains the team roster, which it lists as out of scope today.
- The Backlog row "Player profiles, player accounts, player self-consent link" changes from "Not planned" to planned in v0.11.0. The player self-consent link for public display stays not planned.
