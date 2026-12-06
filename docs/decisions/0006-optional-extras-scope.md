# 0006 Optional extras: what is in, deferred or backlog

**Date:** 2026-12-06 | **Decided by:** owner | **Specs:** S24, S29, S37, S41, S73

## Decision

S24 (league version handling) moves to v0.8.0 (needed for co-editors). S29 (team logo upload to Storage) goes to the Backlog; meanwhile team logos and app branding reuse the existing VolleyRef logo asset (new spec S73). S37 (simple result entry) stays in scope. S41 keeps only the revision-based refresh; realtime goes to the Backlog.

## Reasoning

Keep the migration at parity plus the few cheap wins. Anything needing storage, realtime publication or concurrent editors waits for the phase that needs it.

## Consequences

Roadmap rows moved; dependency graph updated. S29 and S41 (realtime part) are Deferred.
