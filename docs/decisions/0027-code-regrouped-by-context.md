# 0027 App code regrouped by context

**Date:** 2027-01-02 | **Decided by:** owner | **Specs:** S188 | **Amends:** the project structure taken from the referee app (root `CLAUDE.md`, `agent_docs/architecture.md`)

## Context

The app is grouped by type (`controllers/`, `services/`, `models/`, `pages/`, `domain/`). It has about 43,000 lines, and v0.11.0 (decision [0026](0026-team-management-and-player-accounts.md)) adds team management with about fifteen specs. The owner asked whether the project should move to domain-driven design.

## Decision

- **Contexts and a glossary, not full domain-driven design.** The app code is grouped by context: competitions, teams, officiating, statistics, accounts, later plans, with a shared part and an app shell. A glossary fixes the words (for example league entry and team profile).
- **No tactical patterns in the client:** no aggregates, repositories or domain events in Dart.
- **Inside a context nothing changes:** MVC, constructor injection, services behind interfaces, pure rules in `domain/`.
- **Contexts use each other only through service interfaces and models.** A script checks the imports in CI.
- **The database is not moved.** Tables, RLS and RPC names stay; a map assigns them to contexts.
- **It is a step of its own before v0.11.0** (release v0.10.1), done one context per pull request with moves only, in a quiet window after v0.10.0 is merged.

## Reasoning

- The business rules are enforced in Postgres (RLS, RPCs, triggers). Aggregates in the client would repeat what the database decides.
- The real cost today is that one feature is spread over five folders and nothing limits what uses what.
- Doing it before v0.11.0 means the new code is written once, in the right place.
- Moves without edits keep the risk low and the history readable.

## Consequences

- The root `CLAUDE.md`, the folder micro maps, `agent_docs/architecture.md`, the spec template and the implement skill are rewritten in the last slice.
- Open feature branches conflict with the moves, so the owner opens a quiet window for them.
- The v0.11.0 specs name today's paths with a note and need no respec.
- Renaming classes to the glossary words (for example `Team` to `LeagueEntry`) is not part of this decision; it goes to the Backlog.
