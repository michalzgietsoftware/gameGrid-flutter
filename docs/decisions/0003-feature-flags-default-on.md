# 0003 Lifecycle UI and match detail pages ON everywhere

**Date:** 2026-12-06 | **Decided by:** owner | **Specs:** S08, S19, S50

## Decision

The flags `league.lifecycle` and `match.detailPages` default to `true` in every environment, production included (the old production had both OFF).

## Reasoning

The database trigger and cron already drive league status; the old UI only hid it. Match pages are public by design and the QR flow needs them.

## Consequences

S08 is Approved. The parity checklist (S50) records this as an owner-approved deviation. The flags stay compile-time switches.
