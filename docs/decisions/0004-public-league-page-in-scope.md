# 0004 Public league page is in scope

**Date:** 2026-12-06 | **Decided by:** owner | **Specs:** S45

## Decision

The public league page (standings and match list, read-only, public leagues only) ships in v0.6.0.

## Reasoning

It is small, reuses `StandingsTable` and the schedule row, and the hosting question (0001) is decided, so it no longer waits.

## Consequences

S45 is Approved. Private or unknown leagues return 404. Previews for this URL come from S68.
