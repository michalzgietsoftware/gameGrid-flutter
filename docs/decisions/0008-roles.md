# 0008 Role set

**Date:** 2026-12-06 | **Decided by:** owner | **Specs:** S54, S56, S63

## Decision

Roles are `owner`, `admin`, `viewer`, plus `referee` scoped to a single match (not a league-wide role).

## Reasoning

A referee must see and write only the matches assigned to them; a league-wide role would over-grant.

## Consequences

S54 enum has three values; S63 adds `referee` through `match_referees`, never a `league_members` row with broad rights.
