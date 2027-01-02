# 0025 No admin e-mail change; the audit log holds no personal values

**Date:** 2026-12-30 | **Decided by:** owner | **Specs:** S169 | **Amends:** [0024](0024-platform-admin-panel.md) (account actions of the admin)

## Context

The cold reviews of the v0.9.2 admin panel found that the Edge Function `admin-account` could set any account's e-mail address with `email_confirm: true` and mail nobody. The admin could then send the password reset link, which goes to the new address, and so take over any account, another platform admin included. Decision 0024 claimed the admin never gets such access. The audit log also stored the old and new names and e-mail addresses.

## Decision

- **Nobody can change an e-mail address through the admin panel**: the action `change_email` is removed from the Edge Function (it answers 400 like any unknown action), the app and the database. The owner: "Nie pozwalamy na zmianę adresu mailowego dla nikogo, żeby uniknąć ryzyka przejęcia konta".
- **The audit log keeps only which field changed, not the values** ("Tylko nazwa pola"): `details` hold field names and flags (`{"fields": ["full_name"]}`), never names or e-mail addresses. Existing `email_changed` and `full_name_changed` rows are scrubbed to the field name.

## Reasoning

- A reset link goes to the address on the account; whoever can set that address can take the account.
- An audit log that copies personal values becomes a second store of personal data that is hard to correct or delete.

## Consequences

- A user who needs a new address registers anew or, later, changes it themself (a self-service change is a separate spec).
- Old `email_changed` rows stay in the Activity tab as lines without values.
- The Edge Function deploy and the migration `20261230110000_admin_review_fixes.sql` reach the hosted projects through `supabase-deploy` and the owner steps in `hitl-todo.md`.
