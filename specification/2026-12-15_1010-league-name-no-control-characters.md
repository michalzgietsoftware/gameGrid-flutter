# S126 League name without control characters

**Status:** Draft | **Release:** v0.8.0 RBAC & invitations | **ID:** S126

**Depends on:** `2026-12-06_1355-invite-edge-function-and-smtp.md`

## TLDR

A league name with a newline or tab commits an invitation (S60 copies the name into the outbox payload) but the worker rejects the payload, so the e-mail is never sent and the pending invitation blocks the address for 7 days. Owner decision 2026-12-15: do not allow control characters in the name at all, and block them on the input and in its validation.

## Goal

A league name never contains control characters, in the app and in the database.

## Non-goals

- No change to other name fields (team names) in this spec. Check them in the Backtrack and open a follow-up if they have the same gap.
- No automatic rewriting of existing names beyond the migration step below.

## Behaviour

- Dart: the league name validator (create and edit league) rejects any control character (`\u0000`-`\u001f`, `\u007f`) with a validation error; the text field also filters newline input (single line, no `\n` accepted from paste: replace by a space or reject, decide and record). Error text is an l10n key in both ARB files.
- Database: a CHECK constraint on `leagues.name` (no control characters). The migration first normalises existing rows (control characters to a space, trimmed) so adding the constraint cannot fail on existing data; the hosted database is recreated from zero (decision 0016), so only local data matters.
- `create_league_invitation` can then trust the name; remove any need for a sanitising workaround. The pgTAP test for it gets a case that a name with a newline cannot exist.

## Files to create / change

| Path | Action | Purpose |
|---|---|---|
| `supabase/migrations/<ts>_league_name_no_control_chars.sql` | create | normalise and CHECK |
| `supabase/tests/league_name_constraint.test.sql` | create | pgTAP: insert and update with newline, tab, DEL refused (23514); normal names with spaces, Polish letters and emoji accepted |
| `lib/controllers/`, `lib/pages/`, `lib/domain/` validators | change | find the league name validation (create league dialog, edit) and extend it |
| `lib/l10n/app_en.arb`, `app_pl.arb` | change | one error key |
| tests mirroring lib/ | change | validator and dialog tests, including paste of a multi-line text |
| CLAUDE.md files of changed folders | change | docs rule |

## Acceptance criteria

- [ ] The create and edit league forms reject a name with a control character and show a localized message (EN and PL).
- [ ] Inserting or updating `leagues.name` with a control character fails with `23514` (asserted).
- [ ] Existing local data survives the migration.
- [ ] Other name fields are checked and the result is in the Backtrack.

## Backtrack

(empty)

## Done when

- [ ] Acceptance criteria above all checked; `flutter analyze` and `flutter test` green
- [ ] Both ARB files, `flutter gen-l10n` run
- [ ] Roadmap row Done; one PR for this spec only
