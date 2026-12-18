# 0019 Referee app identity: keep Firebase for subscriptions, link it to Supabase on the server

**Date:** 2026-12-15 | **Decided by:** owner | **Specs:** S130, S129, S66, S76 | **Amends:** [0010](0010-referee-app-identity-complete-switch.md)

> **Superseded 2026-12-17 by [0020](0020-smyle-identity-provider.md).** Kept as a historical record. The Firebase to Supabase identity link was never built: VolleyRef signs in to this project directly, and S130 was rescoped to the claim without an account.

## Decision

Decision 0010 said VolleyRef would use ONLY Supabase Auth and drop Firebase Auth. The owner changed this: VolleyRef keeps its Firebase identity, because the subscriptions are handled there, and the Firebase identity is linked to a Supabase account on the server (a mapping table filled by an Edge Function that verifies both sessions).

## Reasoning

- Moving subscriptions to a new identity is the biggest piece of work of the complete switch; the link avoids it.
- All GameGrid RPCs rely on `auth.uid()` being the uuid of an `auth.users` row (assignments, favourite referees, approvals, RLS). Accepting Firebase JWTs directly as a third-party provider would make `auth.uid()` a non-uuid and break them, so the referee still needs a real Supabase session. The link gives the referee both: a Supabase session for the RPCs and the Firebase identity for the subscription.
- An anonymous Firebase user is not a person, so only a linked, signed-in Supabase account can be assigned to a match.

## Consequences

- S130 builds the link (table, Edge Function, unlink, tests). S129 depends on it.
- The referee app signs in to Supabase once (e-mail account), then links; it keeps both sessions. Everything the RPCs need stays on the Supabase session.
- S76 (Supabase Auth configuration for the referee clients) is still needed: the referee signs in to Supabase.
- 0010's "Firebase Auth dropped for users" no longer holds. Its statement that premium is keyed by Play purchase token stays a fact to check in S130.
- S66 (Approved) keeps its contract content; its identity line is amended by this record.

## Finding of the referee repository review (2026-12-15)

The premise "subscriptions are handled in Firebase" is only partly true: premium is keyed by the Google Play purchase token and re-verified by a Cloud Function; the Firebase uid carries neither the subscription nor its expiry (it owns live shares and the free share quota only). The link therefore does not protect the subscription, and a full switch to Supabase Auth would not break it either. The owner still decided on the link (2026-12-15); revisit if the live share and quota features move to Supabase.
