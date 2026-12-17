# S129 Referee app integration (VolleyRef with the web app)

**Status:** Draft | **Release:** v0.10.0 Teams & managers | **ID:** S129

**Depends on:** `2026-12-08_0950-referee-app-link-contract.md`, `2026-12-08_1000-referee-app-qr-handoff.md`, `2026-12-15_1035-claim-without-account-anonymous-referee.md`

## TLDR

NEXT PHASE (owner request 2026-12-15). The backend contract (S86: referee QR v2, claim, start, live push, submit) and the local run tooling (S85) are done on the GameGrid side. The referee app side is not: it has no scanner and does not call the RPCs yet. This spec schedules the integration as a release item of v0.10.0 and defines the end-to-end acceptance on both sides. The overview document is `docs/referee-integration-guide.md` (copied into the referee repository on its `master`).

## Goal

A referee scans the match QR of the SMYLE-volley web app in VolleyRef, scores the match live and submits the result; the web app shows the live state and the final result, with the guide and the contract in sync.

## Non-goals

- No change of the contract or the QR payload without a new spec (the SQL wins).
- No realtime channel (polling stays), no statistics content in GameGrid.
- No referee role inside leagues, assignments by league admins or approval of results: those are v0.9.0 and are not part of this spec.

## Behaviour and scope

Referee app repository (its own PR and roadmap; tracked here):

- QR scan screen with `mobile_scanner` (Q-S85-3), camera permission copy EN and PL, store listing change.
- Link parser for the QR URL, App Link / Universal Link and `volleyref://`; the shared test vectors pass.
- Sign-in to the SMYLE account of this project (contract v1, guide section 1a; decision 0020) or the claim without an account (anonymous referee, S130), claim, start, push with `rev`, offline queue, submit, stats flag (guide section 3); all error texts of contract section 7 handled.
- "Starting" a match (Q-S85-1): open the server match when the claim succeeds; the local-match case needs the owner decision recorded in the guide (section 7): default is "match not found, no local match".
- Dart defines `SUPABASE_URL`, `SUPABASE_ANON_KEY`, `SITE_URL`, `ENV_NAME` read (S86 phase B).

GameGrid repository:

- App Link and Universal Link association files with real values (`web/.well-known/`, owner step in `hitl-todo.md`) and the final site domain (Q-S86-12) before the real-device check.
- The guide `docs/referee-integration-guide.md` and `docs/referee-app-contract.md` kept in sync with any change found while integrating; the copy in the referee repository is refreshed in the same step.
- An end-to-end check script or documented manual run on the local stack for both apps (`mise run run-referee`, guide section 6), recorded in the Backtrack with the date and the app versions.

## Files to create / change

| Path | Action | Purpose |
|---|---|---|
| referee repo `lib/`, `android/`, `ios/`, tests | change | the scanner and the RPC client (own PR there) |
| `web/.well-known/assetlinks.json`, `apple-app-site-association` | change | real values (owner) |
| `docs/referee-integration-guide.md`, `docs/referee-app-contract.md` | change | sync with findings |
| `hitl-todo.md`, `docs/cutover-runbook.md` | change | owner steps for the real-device check |

## Acceptance criteria

- [ ] On a real Android device and an iOS device (or the documented subset): scan, sign in, claim, start, push several rallies, submit; the web match page shows live then FINISHED within 10 seconds of each push; standings update.
- [ ] The App Link opens the app, and the fallback page opens without the app.
- [ ] Negative cases of guide section 6 behave as the contract says (wrong token, second referee, rate limit, stale `rev`, double submit, abort).
- [ ] No token or key is logged or stored on disk by the referee app.
- [ ] The decision on the local match without a server match is recorded.

## Backtrack

(empty)

## Done when

- [ ] Acceptance criteria above all checked; both repositories' tests green
- [ ] Roadmap row Done; one PR for this spec in each repository
