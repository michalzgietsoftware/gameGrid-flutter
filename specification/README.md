# Specifications

> **Release labels:** the `v0.X.0` numbering used here and in `roadmap.md` is for the NEW project only. What is being done now is the migration series (v0.1.0 - v0.7.0); v0.8.0 and v0.9.0 are the next phase. The numbers are unrelated to the referee app's versions (`docs/decisions/0011-release-labels-migration-series.md`).

How specs are written and tracked in this repository. Modelled on the referee app (`refereeApp/specification/`), adapted for a migration project where the behaviour contract is `docs/legacy/behaviour-inventory.md`.

## Where things are

| Item | Location |
|---|---|
| Roadmap, releases, exit criteria, backlog | `specification/roadmap.md` |
| Order and parallelism of specs | `specification/dependency-graph.md` |
| One spec per file | `specification/YYYY-MM-DD_HHMM-kebab-slug.md` |
| Legacy behaviour contract and old docs | `docs/legacy/` (start at `docs/legacy/README.md`) |
| Decisions that are not specs | `docs/decisions/` (index: `docs/decisions/README.md`; one short file per owner decision) |
| Consistency check (files, roadmap, graph, links) | `scripts/check_specs.sh` (also run in CI) |

## Naming

- File: `YYYY-MM-DD_HHMM-kebab-slug.md`. The HHMM component is a sequence key: files sort in dependency-friendly order, so a spec never depends on a file that sorts after it. The initial migration set is `2026-12-06_0900` ... `1425` in 5-minute steps; a new spec squeezed between two existing ones uses a letter suffix (`2026-12-06_1125a-...`), never a renumbering.
- Title line: `# S<NN> <Title>` (the stable id `S<NN>` is what the roadmap, dependency graph and other specs cite; ids are never reused).
- Language: English. Code comments in new code: English.

## Required sections (in this order)

1. Header lines: `**Status:**`, `**Release:**`, `**Depends on:**` (file names).
2. `## TLDR` - 3-6 sentences.
3. `## Goal` and `## Non-goals` - single responsibility; say what is explicitly NOT done.
4. `## Legacy behaviour reference` - ids from `docs/legacy/behaviour-inventory.md` (`SCR-*`, `TAB-*`, `DLG-*`, `API-*`, `RULE-*`, `Q-*`) and reference-code files. New-scope specs say so ("NEW").
5. `## Files to create / change` - table of paths under `lib/`, `test/`, `supabase/` with purpose.
6. `## Service API` and `## Controller API` - Dart signatures (or "None").
7. `## l10n keys` - key, EN, PL (both ARB files updated in the same PR).
8. `## Acceptance criteria` - checkboxes verifiable with Read/Grep/Glob or a named test.
9. `## Tests to write` - exact test file paths under `test/` (mirrors `lib/`).
10. `## Open questions` - anything the old code leaves unclear or buggy goes here, not into invented behaviour. Unresolved questions block implementation of that point; the spec states the default used if the owner does not answer.
11. `## Done when` - the standard checklist (below).

Optional: `## Design notes` for options tables and diagrams.

## Statuses

`Draft` -> `Approved` -> `In progress` -> `Implemented`. (`Deferred` / `Superseded` are allowed, with a date and reason in the spec header and the roadmap row.) A decision record spec (for example S47) is `Approved` once the decision is written.

- Only the owner moves a spec from `Draft` to `Approved`. Agents never implement a `Draft`.
- When implementation starts set `In progress`; when the PR merges set `Implemented (<commit>)`.
- The status lives in two places and must match: the header of the spec file and the roadmap row.

## Registering a spec in the roadmap

1. Add a row to the table of the target release in `specification/roadmap.md` (`ID | Spec | File | Status | Notes`), or to the Backlog table.
2. Add the node and its dependency edges to `specification/dependency-graph.md` (mermaid block) and, if it changes the waves, the wave table.
3. Update the release's exit criteria if the spec adds a verifiable outcome.

## Rules

- **One spec = one PR.** A PR contains the spec's files, tests, ARB changes, micro-map updates and the status flip, and nothing else.
- **Small specs.** Single responsibility, few files, implementable in one agent session. If a spec grows past ~8 files or mixes layers (domain + service + UI + backend), split it.
- **Architecture:** MVC. `ChangeNotifier`/`ValueNotifier` controllers hold logic, views are thin. Supabase is accessed only from `lib/services/supabase/` through service interfaces returning `Result<T>`; controllers receive services by constructor, tests use fakes in `test/fakes/`. Pure-Dart rules live in `lib/domain/` (no Flutter or Supabase imports). Navigation is `go_router`. No GlobalKey injection, no service locator.
- **Parity first.** Until v0.7.0 do not "improve" legacy behaviour silently. A deviation is allowed only when the spec lists it as an owner decision (see the roadmap table) or fixes an item marked as a bug in the inventory.
- **Backend is frozen** until v0.8.0 except the small approved backend specs (S70 result audit log, S71 lifecycle edge cases, S72 system users bootstrap, S86 referee app link: additive migration approved 2026-12-08; S89 production hardening delta, Draft until the owner approves it). Q-06 and Q-07 are already closed by the squashed migrations. Migrations are timestamped files in `supabase/migrations/` with pgTAP tests in `supabase/tests/`.
- **l10n:** every user-facing string is an ARB key in `app_en.arb` and `app_pl.arb` (the `arb_sync_test` enforces key parity). Policy page body text is content, not UI strings.

## Definition of done (every spec)

- [ ] `flutter analyze` clean
- [ ] `flutter test` green, including the tests named in the spec
- [ ] New strings in BOTH ARB files, `flutter gen-l10n` run, nothing hardcoded
- [ ] Micro maps (`lib/**/AGENTS.md`, `agent_docs/*`) and `CLAUDE.md` updated when files, ownership or conventions changed
- [ ] Acceptance criteria all checked; roadmap row and spec header status updated
- [ ] Open questions either resolved in the spec or still listed with their default
- [ ] One PR

## Release branches and versions

Releases `v0.1.0` ... `v0.9.0` (new-project numbering) follow `specification/roadmap.md`. A release is cut when every spec of the release is `Implemented` and the exit criteria are checked. Pre-release builds use `X.Y.Z-devN+B` on the `dev` branch (same scheme as the referee app) if the owner wants it; otherwise plain `X.Y.Z+B`.
