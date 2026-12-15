# S125 E-mail outbox payload retention

**Status:** Draft | **Release:** v0.8.0 RBAC & invitations | **ID:** S125

**Depends on:** `2026-12-06_1350a-email-outbox-queue.md`, `2026-12-06_1355-invite-edge-function-and-smtp.md`

## TLDR

The S104 outbox wipes `payload` only when a row reaches `sent` or `dead`. A `pending` or `failed` row keeps its payload, and for an invitation the payload holds the raw invitation token (S60 review). Owner decision 2026-12-15: clean the payload after 30 days, especially for rows that never got sent.

## Goal

No outbox row keeps a payload (and so no raw invitation token) longer than 30 days.

## Non-goals

- No change of the retry policy or of the `sent` / `dead` handling.
- No deletion of outbox rows (only the payload is wiped; the audit trail of who was mailed what and when stays). A later spec may delete old rows.
- No change of the invitation expiry (7 days): an expired invitation's token is useless after that date anyway; this spec only limits how long the plain text stays in the database.

## Behaviour

- A function `purge_email_outbox_payloads(p_older_than interval default '30 days')`, `security definer`, `set search_path = ''`, EXECUTE only for the roles that run pg_cron (no API role). It wipes `payload` (to the same empty value that `complete_email` uses) of every row older than the interval whose payload is not wiped yet, and moves rows that are still `pending` or `failed` to `dead` with a clear `last_error` (`retention_expired`), so the worker never tries to send a row with an empty payload. It returns the number of rows touched.
- A pg_cron job runs it once a day (same scheduling pattern as the S104 worker tick; local seed and hosted setup as S104 documents).
- The worker keeps rejecting an empty payload as a permanent error, so a race with the purge cannot send a broken mail.
- The 30 days are one named constant (default of the function argument), documented in `docs/smtp-setup.md`.

## Files to create / change

| Path | Action | Purpose |
|---|---|---|
| `supabase/migrations/<ts>_email_outbox_retention.sql` | create | function and cron job |
| `supabase/tests/email_outbox_retention.test.sql` | create | pgTAP: old pending/failed/sent/dead rows, young rows untouched, API roles cannot execute, idempotent second run, worker claim skips the dead row |
| `docs/smtp-setup.md`, `supabase/CLAUDE.md`, `supabase/tests/README.md` | change | docs rule |

## Service API, Controller API, l10n keys

None.

## Acceptance criteria

- [ ] A row older than 30 days has an empty payload after the purge, whatever its status; its status is never `pending` or `failed` afterwards.
- [ ] A row younger than 30 days is not touched.
- [ ] `anon` and `authenticated` cannot execute the function (asserted).
- [ ] The cron job exists (asserted through `cron.job` when the extension is available, like the S104 tests).
- [ ] pgTAP green; rollback SQL posted in the PR.

## Backtrack

(empty)

## Done when

- [ ] Acceptance criteria above all checked
- [ ] Relevant `CLAUDE.md` updated, roadmap row set to Done
- [ ] One PR for this spec only
