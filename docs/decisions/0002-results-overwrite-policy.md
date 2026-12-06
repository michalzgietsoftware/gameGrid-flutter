# 0002 Match results overwrite policy (Q-05)

**Date:** 2026-12-06 | **Decided by:** owner | **Specs:** S35, S70, S69

## Decision

Option b in two steps. Now (v0.5.0): parity, `allowOverwrite = true` behind one constant (`kAllowResultOverwrite`), and every overwrite is recorded in an audit log. In v0.8.0 (roles): one-time entry by the assigned referee or the owner, plus an owner-only "correct result" action that records who and when.

## Reasoning

Parity first for the migration, but no silent overwrites. Fact check: the existing audit trigger `handle_audit_fields` is attached only to `profiles` and `leagues`; `matches` has no audit columns. So recording overwrites needs a small new trigger/table (S70).

## Consequences

S35 depends on S70 and keeps the flag. S69 (v0.8.0) flips the constant to `false` and adds the correction action. S65 (referee submission) is write-once from the start.
