# S85 Referee app QR handoff and local run task

**Status:** Draft | **Release:** v0.7.0 Parity hardening | **ID:** S85

**Depends on:** `2026-12-06_1235-match-qr-code.md`, `2026-12-08_0950-referee-app-link-contract.md`

## TLDR

> **Note (2026-12-08):** the contract (QR payload, assignment, RPCs, deep links, VolleyRef work) is now owned by S86 (`2026-12-08_0950-referee-app-link-contract.md`). This spec is narrowed to the local-run tooling and the two-app test procedure; where the text below conflicts with S86 (payload unchanged, "starting" a match, scan screen), S86 wins.

The owner-only match QR (S44) must be usable by the referee app (`/home/zgietmt/Documents/Development/refereeApp/`, Flutter, branch `master`). Today that app has no QR scanning at all (no `qr`/`mobile_scanner` code or dependency). This spec ties the two projects together: a dev task that runs the referee app against the same local Supabase stack as GameGrid, and a verified hand-off in which scanning a GameGrid match QR starts that match in the referee app. It also settles S44's open question (does the referee app accept this exact payload?).

## Goal

Prove end to end, on a device or emulator against the local backend: GameGrid web shows a match QR, the referee app scans it and opens the right match with the right teams.

## Non-goals

- No change to the QR payload (`{league_uuid, match_uuid, teams:{home_team_id, away_team_id}}`, S44) without an owner decision and a matching change on the referee side.
- No role-based access or invitations (v0.8.0), no result upload from the referee app (v0.9.0).
- No production release of the referee app from this repo.

## Files to create / change

| Path | Action | Purpose |
|---|---|---|
| `mise.toml` | change | task `run-referee`: starts the referee app from `$REFEREE_APP_DIR` (default `../refereeApp`) with the local Supabase URL and anon key read from `supabase status`, like `scripts/run_local.sh`, plus `adb reverse` for Android |
| `scripts/run_referee_local.sh` | create | what the task runs; fails with a clear message when the local stack or the referee project is missing; no keys copied to disk |
| `agent_docs/referee-app-handoff.md` | create | the payload contract, how to run both apps together, how to test a scan |
| `docs/decisions/` | create | a record if the payload or the referee app needs to change |
| referee app repo | change (separate PR there) | QR scan screen that parses the payload and opens or starts the match; tracked in that repo's own roadmap |

## Acceptance criteria

- [ ] `mise run run-referee` runs the referee app against the local Supabase stack with no manual key copying.
- [ ] A QR rendered by GameGrid (S44) is scanned by the referee app and opens the matching match (league, match, home and away team resolved from the ids).
- [ ] The payload accepted by the referee app is byte-identical to `matchQrPayload` output (test vector shared by both repos).
- [ ] The behaviour with a QR of a match the referee cannot access (other league, unknown id) is defined and tested.
- [ ] S44's open question is closed in its Backtrack.

## Tests to write

- A shared payload test vector in both repos; a script test for `run_referee_local.sh` argument and failure handling.

## Open questions

- Q-S85-1 (ANSWERED 2026-12-15, owner: both, depending on state: open the existing server-side match when it exists, otherwise create a local match from the ids): what does "starting" a match mean for the referee app (open an existing match record, create a local match from the ids, or both)? Needs the referee app owner's decision.
- Q-S85-2 (ANSWERED 2026-12-15, owner: the referee app reads from this Supabase project through the contract RPCs; the scan carries the token, data comes from the server): does the referee app read matches from this Supabase project (same schema) or keep its own storage? The answer decides whether the scan only passes ids or also fetches data.
- Q-S85-3 (ANSWERED 2026-12-15, owner: scanner in the referee app `lib/`, package `mobile_scanner`; camera permission copy and store listing changes follow in the referee repo): where does the QR scanner live (referee `lib/`), and which package (`mobile_scanner`)? Camera permission copy and store listing changes follow.

## Done when

- [ ] Acceptance criteria above all checked
- [ ] `flutter analyze` clean and `flutter test` green in both repos
- [x] Relevant `CLAUDE.md` maps updated
- [ ] Roadmap row status updated in `specification/roadmap.md`
- [ ] One PR for this spec only (plus its counterpart in the referee repo)

## Backtrack

- 2026-12-08: narrowed to the local-run tooling and test procedure; depends on S86, which owns the payload and the referee-side contract. Q-S85-1..3 are answered in S86 (section "Relation to S85"). The non-goal "no change to the QR payload" is superseded by S86 (QR v2 URL with a claim token). Header and a note added; no other text changed.
- 2026-12-09, S86 A3: the referee link the handoff scripts must test is `<SITE_URL>/referee/<match_uuid>#t=<token>&v=2`. The fallback page `web/referee/index.html` and the `.well-known` files are served by Netlify only, so the local run (`mise run run-referee`) does not serve them; the App Link path is verified on a device after deploy (S86 acceptance). The contract is `docs/referee-app-contract.md`.
- 2026-12-09, S85 implementation (local-run tooling, iteration 1). Deviations and decisions:
  - `scripts/run_referee_local.sh` starts the local stack with `supabase start` when `supabase status` fails ("starts or reuses"). `run_local.sh` only fails in that case; the referee script differs on purpose.
  - The define file is JSON (`flutter run --dart-define-from-file` requires JSON), not the KEY=VALUE file of `run_dev.sh`. It is a mktemp file, mode 600, removed on exit.
  - `adb reverse` covers the web port (`LOCAL_WEB_PORT`) as well as the API port, so an emulator browser can reach GameGrid on 127.0.0.1.
  - The "script test" is `test/scripts/run_referee_local_test.dart` (stubbed `supabase` and `flutter`; the referee app is never run). The file was not in the file table; `test/CLAUDE.md` lists it.
  - `REFEREE_APP_DIR` (default `../refereeApp`) is read from the environment (mise loads `.env`). The task description in `mise.toml` names it.
  - The referee app at its current commit has no Supabase code and does not read `SUPABASE_URL`, `SUPABASE_ANON_KEY`, `SITE_URL` or `ENV_NAME`; the script passes them anyway (the convention of S86 phase B). Until that phase, the app does not use them.
  - No `docs/decisions/` record: the payload did not change.
  - The acceptance criteria are NOT checked: the referee app was not run in this iteration (by instruction), so the QR scan and the two-device flow are unverified. Status stays Draft until the owner runs the procedure in `agent_docs/referee-app-handoff.md`.
- 2026-12-15 (owner request): added `docs/referee-integration-guide.md`, the overview and checklist for the referee app developer (flow, the answers to Q-S85-1 to Q-S85-3, test plan). Open point recorded there: a v2 QR carries no team ids, so "create a local match from the ids" needs an owner decision (default: not found, no local match).
