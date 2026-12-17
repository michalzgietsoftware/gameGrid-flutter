# 0010 Referee app identity: complete switch to Supabase Auth

**Date:** 2026-12-06 | **Decided by:** owner | **Specs:** S66, S75, S76, Backlog thread

## Decision

The referee app will use ONLY GameGrid (Supabase Auth) for sign-in. Firebase Auth is dropped for users. This is a cross-project change; the referee-app side is a separate Backlog thread (not started, needs its own brainstorming).

## Reasoning

One identity across both apps. Inventory of what depends on Firebase identity in the referee app (read-only inspection, facts in the roadmap Backlog): anonymous-only Firebase sign-in; callables requiring `request.auth.uid`; Firestore rules comparing `request.auth.uid` to `ownerUid`; free-tier quota keyed by uid hash; premium keyed by Play purchase token, not uid.

## Consequences

S66 becomes the contract and decision record; S75 (assigned matches RPC) and S76 (auth configuration for the referee app) are new small specs in v0.9.0. Nothing changes in the referee repo from this project.

> Superseded 2026-12-17 by [0020](0020-smyle-identity-provider.md): this project is the SMYLE identity provider; VolleyRef signs in to it directly and Firebase is no identity.
