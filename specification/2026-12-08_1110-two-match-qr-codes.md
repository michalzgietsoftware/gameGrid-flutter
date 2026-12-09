# S88 Two QR codes on the match page: spectator and referee

**Status:** Done | **Release:** v0.6.0 Public pages | **ID:** S88

**Depends on:** `2026-12-06_1235-match-qr-code.md`

## TLDR

The owner's match page gets two QR codes with different jobs: a spectator code (bottom-left) that opens the public GameGrid match page to follow the score, and the existing referee code (current position) shown only while the match has not started. Owner feedback 2026-12-08.

## Goal

Spectators can follow a match by scanning a code; the referee code is offered only when it is useful.

## Non-goals

- The referee deep link into VolleyRef, referee assignment and the status round trip: separate cross-project spec (S86). This spec keeps the current referee payload unchanged.
- No download or print of codes (Backlog).

## Behaviour

- **Spectator QR:** encodes the absolute public match URL `<SITE_URL>/matches/<match_id>` (`Routes.matchPath`). Owner only, always shown (also for started and finished matches). Placed bottom-left of the match body. When `SITE_URL` is empty the code is not built.
- **Referee QR:** unchanged payload (`matchQrPayload`). Owner only and only when the match status is SCHEDULED. Not built for FINISHED matches.
- Both codes use `MatchQrCode` (200 px, quiet zone 2, error correction M, black on white), each with its own caption and semantics label.
- Layout: two slots in a `Wrap`; on a wide viewport the spectator code is left, the referee code right; on a narrow one they stack, spectator first.

## Files to create / change

| Path | Action | Purpose |
|---|---|---|
| `lib/domain/match_public_url.dart` | create | `String matchPublicUrl(String siteUrl, String matchId)`; trims a trailing slash |
| `lib/components/match_qr_code.dart` | change | optional visible `caption` under the code |
| `lib/pages/match/match_page.dart` | change | build the two slots; referee slot only for SCHEDULED |
| `lib/l10n/app_en.arb`, `lib/l10n/app_pl.arb` | change | keys below |

## l10n keys

| Key | EN | PL |
|---|---|---|
| `matchQrSpectatorLabel` | QR code to follow the match | Kod QR do śledzenia meczu |
| `matchQrSpectatorCaption` | Follow the score | Śledź wynik |
| `matchQrRefereeCaption` | For the referee | Dla sędziego |

`matchQrLabel` (S44) stays the semantics label of the referee code.

## Acceptance criteria

- [ ] Owner sees the spectator code for SCHEDULED and FINISHED matches; others never (widget not in the tree).
- [ ] The referee code is built only for the owner and only for a SCHEDULED match.
- [ ] The spectator payload equals `<SITE_URL>/matches/<id>` exactly; tests cover trailing slash and empty `SITE_URL`.
- [ ] No overflow at 320 dp or text scale 2.
- [ ] S44 payload test still passes unchanged.

## Tests to write

- `test/domain/match_public_url_test.dart`
- `test/pages/match/match_page_qr_test.dart` (extend: both codes, FINISHED hides the referee code, non-owner sees none, empty `SITE_URL`)
- `test/components/match_qr_code_test.dart` (caption)

## Backtrack

- `AppDependencies.siteUrl` added (spec did not name it). Optional with default `''` so the existing test constructions stay unchanged; the match page reads `Dependencies.of(context).siteUrl`, passed into the body as a constructor argument. Empty means no spectator code.
- `lib/domain/match_public_url.dart` imports `lib/router/routes.dart` (for `Routes.matchPath`), a small layering exception to the domain rule (domain imports only dart and models). Routes is pure Dart constants, so no Flutter or I/O enters domain.
- Layout: the QR codes are left-aligned (`WrapAlignment.start`) inside the body, so the spectator code sits bottom-left; `_QrCodes` lives in `match_page.dart` (not a separate component).

## Open questions

- A match that is started (in progress) is not modelled yet (`MatchStatus` has SCHEDULED and FINISHED). Until the S86 contract adds a start state, "not started" means SCHEDULED.
- 2026-12-09, S86 A2: the referee code is now the v2 URL (`matchQrPayloadV2`), created on a button press and shown only while scheduled; after the start a hint replaces it. The follow code is unchanged. The "not started" rule is now `started_at` null (see S86 Backtrack A2).

