# S126 League name without control characters

**Status:** Done | **Release:** v0.8.0 RBAC & invitations | **ID:** S126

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

- **Line breaks in the name field (decision changed in the build).** The spec asked the field to replace a pasted line break by a space or reject it. Flutter's single-line `TextField` applies `FilteringTextInputFormatter.singleLineFormatter` before any app formatter (`maxLines == 1`), so a pasted `\n` or `\r` is removed, not turned into a space: `Summer\nLeague` becomes `SummerLeague`. A custom formatter added after it never sees the break, so none was kept. The validator still refuses every other control character (tab, DEL, U+0001-U+001F), so no control character reaches the database. Open point for the owner: a space instead of nothing needs a multi-line field or a custom text field; not done here.
- **Edit league form.** The app has no form that edits a league name (`LeagueService` has no name update; only `archive`, `setPublic`, `transitionStatus`, `delete`). So only the create form is checked. A future edit form must call `LeagueValidators` the same way.
- **Validator input.** `LeagueValidators.createLeague` checks the raw name (before trimming) for control characters, so a pasted trailing tab is refused rather than silently trimmed. `CreateLeagueController.submit` therefore passes the untrimmed name to the validator and still sends the trimmed name. The check order is: blank (required), control character, length.
- **Season name** is not checked for control characters (spec scope: league name only).
- **Migration normalisation.** Only rows that hold a control character are changed. Each such row gets control characters replaced by a space and is trimmed; a row that would be empty becomes `League <first 8 chars of id>`. The UPDATE also bumps `version` through the usual trigger. Checked by hand in a rolled-back transaction on the local stack: `Dirty\n  Name\t` became `Dirty   Name`, a DEL plus U+0001 name became `League 31111111`.
- **Other name fields (checked, not changed):**
  - Team name (`validateTeamName`, `lib/domain/validators/team_validators.dart`, and the `teams.name` column): no control-character rule and no CHECK. Gap, same class as the league name. Team names are not copied into the invitation payload, so the e-mail path is not affected. Follow-up spec needed if the owner wants the same rule.
  - Profile full name (`profiles.full_name`): no form in the app writes it, so nothing to check.
  - Season name (`leagues.season_name`): no control-character rule, same as the team name gap. Not in scope.
- `create_league_invitation` keeps `left(l.name, 200)` (no sanitising added). The pgTAP invitation test got one case (plan 44 to 45): a league name with a newline is refused with 23514. The full rule set is in `league_name_constraint.test.sql` (newline, CR, tab, DEL, U+0001 refused; Polish letters, emoji and double spaces accepted).

## Done when

- [ ] Acceptance criteria above all checked; `flutter analyze` and `flutter test` green
- [ ] Both ARB files, `flutter gen-l10n` run
- [ ] Roadmap row Done; one PR for this spec only
