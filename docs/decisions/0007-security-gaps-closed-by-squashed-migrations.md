# 0007 Q-06 / Q-07 closed by the squashed migrations

**Date:** 2026-12-06 | **Decided by:** owner | **Specs:** S31, S38, S45, S49

## Decision

The security gaps of the old SQL view and RPCs are fixed in the squashed migrations: `league_standings` is `security_invoker`; `generate_league_schedule` and `transition_league_status_safe` are SECURITY INVOKER with a pinned `search_path`; EXECUTE is revoked from PUBLIC and anon.

## Reasoning

Verified at runtime on old and new databases (see `docs/legacy/migration-squash-report.md`). pgTAP tests in `supabase/tests/` cover them.

## Consequences

No hardening migration specs remain. S31 and S49 keep only the Flutter-side parity tests. The five open questions of the squash report are tracked as S71, S72 and Backlog items.
