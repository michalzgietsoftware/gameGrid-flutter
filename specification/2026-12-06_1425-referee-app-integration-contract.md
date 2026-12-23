# S66 Referee app integration contract and identity decision

**Status:** Done | **Release:** v0.9.0 Referee integration | **ID:** S66

**Depends on:** `2026-12-06_1420-referee-result-submission.md`, `2026-12-06_1235-match-qr-code.md`, `2026-12-06_1422-my-assigned-matches-rpc.md`, `2026-12-06_1423-auth-config-for-referee-app.md`


> Identity superseded 2026-12-17 by decision 0020 (`docs/decisions/0020-smyle-identity-provider.md`): the referee app signs in to the SMYLE account of this project directly; Firebase is no identity. The contract content below is unchanged; the account flows are contract v1 in `docs/referee-integration-guide.md` section 1a.
## TLDR

NEXT PHASE (after parity). DECIDED 2026-12-06 (owner): a COMPLETE SWITCH of identity. The referee app (VolleyRef) will use ONLY GameGrid (Supabase Auth) for sign-in; Firebase Auth is dropped for users. This spec records that decision and documents the contract between the two apps: same Supabase project and users, QR payload (S44), the RPCs the referee app may call (`my_assigned_matches` from S75, `submit_match_result` from S65), versioning rules. The referee-app side of the switch is a separate cross-project thread in the Backlog (not started, needs its own brainstorming) and nothing is changed in the referee repo from here. The legacy mobile API-key endpoint is not revived.

## Goal

Prevent breaking the referee app when backend or QR changes, and fix the identity direction so the backend work (S75, S76) is built for it.

## Non-goals

- No code in the referee app repository (the migration thread there is a Backlog item).
- No Firebase-to-Supabase token bridge: the owner chose a full switch, not a bridge.
- No RPC or auth configuration here (S75, S76).

## Legacy behaviour reference

See [`docs/legacy/behaviour-inventory.md`](../docs/legacy/behaviour-inventory.md) (search the ids below).

- SCR-MATCH QR, API-AUTH-EXTERNAL (not ported), `docs/legacy/api/flutter-integration-guide.md` (obsolete reference), `docs/legacy/api/mobile-auth.md`.

## Files to create / change

| Path | Action | Purpose |
|---|---|---|
| `docs/referee-app-contract.md` | create | payload schema, RPC signatures, auth, error codes, changelog |
| `test/contract/qr_payload_contract_test.dart` | create | golden payload test shared with the referee app |
| `docs/decisions/0010-referee-app-identity-complete-switch.md` | create | decision record (done with this change) |

## Service API

None in this spec.

## Controller API

None in this spec.

## l10n keys

None new (reuse existing keys; no hardcoded strings).

## Design notes

**Decision (2026-12-06, owner):** complete switch. The referee app signs in through Supabase Auth (GameGrid accounts); Firebase Auth is no longer used for users. Consequences for this repo: JWTs issued by Supabase are the only credential the referee app presents to this backend; S75 returns the caller's assignments by `auth.uid()`; S76 configures redirect schemes and token lifetimes for the mobile client.

Facts about the referee app that make the switch non-trivial (read-only inspection of the referee repo, 2026-12-06) are listed in the roadmap Backlog thread "Referee app moves identity to Supabase Auth (GameGrid)": Firebase Auth is used anonymously only (no accounts today), callables and Firestore rules key on `request.auth.uid`, free-tier quota counters are keyed by uid hash, premium is keyed by Play purchase token, and Firestore rules cannot validate Supabase JWTs. None of that blocks this project; it blocks the referee-app release that consumes the contract.

Record: `docs/decisions/0010-referee-app-identity-complete-switch.md`.

## Acceptance criteria

- [x] Contract document lists every field and its type and is the single source for both apps.
- [x] Contract document states the identity decision (Supabase Auth only) and links the Backlog thread for the referee-app side.
- [x] Golden QR payload test fails if the payload format changes.

## Tests to write

- `test/contract/qr_payload_contract_test.dart`: golden

## Open questions

None for this repo. Open on the referee side (Backlog thread): how the referee app's backends (verifyPurchase, share functions, Firestore rules) accept or replace identity; needs its own brainstorming.
- 2026-12-09 (owner requirements C, D, E): the contract changes (confirmed referees only, result approval in GameGrid, statistics from statisticians, `my_match_access`, `respond_match_referee`) are listed in S111, which is the only spec that edits `docs/referee-app-contract.md`. The identity decision of this spec is unchanged.

## Done when

- [x] Acceptance criteria above all checked
- [x] `flutter analyze` clean and `flutter test` green
- [x] New strings present in both ARB files, `flutter gen-l10n` run, no hardcoded user-facing strings
- [x] Relevant micro maps (`lib/**/AGENTS.md`) and `CLAUDE.md` updated if files/ownership changed
- [x] Roadmap row status updated in `specification/roadmap.md`
- [ ] One PR for this spec only

## Backtrack

Recorded during implementation (S86, slice A3, 2026-12-09): the contract document this spec describes is `docs/referee-app-contract.md`, written from the S86 migrations (the SQL wins over the document). Decision `docs/decisions/0015-referee-qr-v2-link-and-claim-token.md` changes what the match page shows (the referee code is the v2 URL with a claim token, not the v1 JSON). Identity is unchanged: the referee app signs in with Supabase Auth only (decision 0010).

Recorded at close (2026-12-23): the planned `test/contract/qr_payload_contract_test.dart` was not created. The golden QR tests are `test/domain/match_qr_payload_test.dart` (V1 byte-exact, V2) and `test/contract/referee_link_contract_test.dart` with `test/contract/referee_link_v2_vectors.json` (S86); both fail on a format change. The identity paragraph in `docs/referee-app-contract.md` states Supabase Auth only and links decisions 0010 and 0020 (0020 supersedes the identity part) and the roadmap cross-project thread. Minor gaps accepted: the claim header keys and the assignment row in the contract are listed without types; GameGrid-only RPCs (`list_league_match_referees`, `search_referees`, `peek_staff_link`, `claim_staff_link`) are not in the contract.
