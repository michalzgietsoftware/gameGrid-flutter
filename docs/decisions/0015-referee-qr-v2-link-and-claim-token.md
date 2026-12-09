# 0015 Referee QR v2: universal link with a claim token

**Date:** 2026-12-08 | **Decided by:** owner (S86 approval; Q-S86-3 keeps its default) | **Specs:** S86, S44, S66

## Decision

The referee QR code on the match page is a URL, not JSON. Payload version 2:

```
https://<SITE_URL>/referee/<match_uuid>#t=<token>&v=2
```

- `t` is a random 128-bit claim token (base64url, 22 characters), shown only to the league owner while the
  match is scheduled. The token is in the URL fragment, so no web server or log receives it.
- `v=2` is the payload version. Its meaning never changes; a breaking change is a new `v`.
- The path is an Android App Link and iOS Universal Link for VolleyRef. Without the app, the static page
  `web/referee/index.html` opens and offers the store links.
- The v1 JSON (`matchQrPayloadV1`, golden test kept) is no longer rendered on the match page. The follow QR
  (`<SITE_URL>/matches/<match_uuid>`) stays on the owner's match page (S88: owner only, shown for every match
  status) and contains no secret.

## Reasoning

The v1 JSON contained only public ids (league, match, teams). Anyone who could read a match URL could assign
themselves to it as referee. The token proves that the claimant saw the owner's screen. Single use, expiry
(until 6 hours after the scheduled time, at most 24 hours from issue) and revocation limit the damage of a photo.

The fragment keeps the token out of server logs and the `Referer` header. Clients call `claim_match_referee`
with the token; only its SHA-256 hash is stored in the database.

VolleyRef never shipped a v1 scanner (checked in the referee repository, 2026-12-08), so no deployed client
breaks when the screen stops showing v1.

## Consequences

- S44's rule "the payload must not change" applies to the v1 builder only, which is kept as
  `matchQrPayloadV1` with its golden test. S44 has a Backtrack note.
- The referee app's contract is in `docs/referee-app-contract.md`.
- The fallback page and the `.well-known` association files are in `web/`; their owner-only values are in
  `hitl-todo.md`.
- Adding a field inside `v=2` is allowed only when old clients ignore it. A breaking change needs `v=3`, and
  the app must keep `v=2` for at least one VolleyRef release.
