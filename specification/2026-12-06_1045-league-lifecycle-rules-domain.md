# S22 League lifecycle rules (pure Dart)

**Status:** Done | **Release:** v0.3.0 Leagues | **ID:** S22

**Depends on:** `2026-12-06_1025-league-model-and-service.md`, `2026-12-06_0935-feature-flags-and-env-name.md`

## TLDR

Pure functions that answer 'what may the owner do now?' from `League.status` and the feature flags: modify teams, generate schedule, delete, archive; plus the user-facing conflict messages as `ConflictKind`s. The league status itself is driven by DB triggers and cron, never set by the client.

## Goal

One tested place for all lifecycle gating that the old code scattered over services and components.

## Non-goals

- No UI, no service calls.
- No server-side enforcement (see open question).

## Legacy behaviour reference

See [`docs/legacy/behaviour-inventory.md`](../docs/legacy/behaviour-inventory.md) (search the ids below).

- RULE-LIFECYCLE, `reference-code/services/leagues.service.ts` (`canModifyTeams`, `canDeleteLeague`, `archiveLeague`), `TeamManagementTab` (`canGenerateSchedule`), `LeagueCard` (`canDelete`, `canArchive`).

## Files to create / change

| Path | Action | Purpose |
|---|---|---|
| `lib/domain/league_rules.dart` | create | `LeagueRules` |
| `lib/domain/app_error.dart` | change | (if needed) ensure `ConflictKind` values exist |
| `lib/components/app_error_message.dart` | change | messages for the lifecycle kinds |

## Service API

None in this spec.

## Controller API

None in this spec.

## l10n keys

Add to BOTH `lib/l10n/app_en.arb` and `lib/l10n/app_pl.arb`, then `flutter gen-l10n`.

| Key | EN | PL |
|---|---|---|
| `conflictArchivePlanned` | Cannot archive a PLANNED league. Use delete instead. | Nie można zarchiwizować planowanej ligi. Użyj usuwania. |
| `conflictDeleteStarted` | Cannot delete a STARTED or FINISHED league. Use archive instead to preserve match history. | Nie można usunąć trwającej lub zakończonej ligi. Zarchiwizuj ją, aby zachować historię meczów. |
| `conflictTeamsFrozen` | Teams are frozen. League has started. | Drużyny są zablokowane. Liga już wystartowała. |

## Acceptance criteria

- [x] `canModifyTeams(l)` = `!flags.lifecycle || l.status == planned`.
- [x] `canGenerateSchedule(l, teamCount)` = `canModifyTeams && teamCount >= 4` (when lifecycle on also status planned).
- [x] `canDelete(l)` = status planned (card) AND `flags.deleteLeague`; `canArchive(l)` = status started or finished AND `flags.lifecycle`.
- [x] Error kinds map to the exact old messages: archive PLANNED -> 'Cannot archive a PLANNED league. Use delete instead.'; delete STARTED/FINISHED -> 'Cannot delete a STARTED or FINISHED league. Use archive instead to preserve match history.'; team change -> 'Cannot add/update/delete teams in a STARTED or FINISHED league.'
- [x] Rules never mutate the league.

## Tests to write

- `test/domain/league_rules_test.dart`: matrix: 3 statuses x lifecycle flag on/off x deleteLeague flag

## Open questions

- RLS knows nothing about league status, so a user with a modified client could change teams of a STARTED league. Old app had the same gap for direct DB access but the API layer blocked it. Hardening (DB trigger or RLS `with check (league.status = 'PLANNED')`) is Backlog item 'DB-side lifecycle enforcement' (recommended, belongs with S56).
- The old schedule API does not check league status (only the UI does).

## Done when

- [x] Acceptance criteria above all checked
- [x] `flutter analyze` clean and `flutter test` green
- [x] New strings present in both ARB files, `flutter gen-l10n` run, no hardcoded user-facing strings
- [x] Relevant micro maps (`lib/**/AGENTS.md`) and `CLAUDE.md` updated if files/ownership changed
- [x] Roadmap row status updated in `specification/roadmap.md`
- [x] One commit for this spec only (branch dev, no PRs)

## Backtrack

- Team-change message: the acceptance criterion text ('Cannot add/update/delete teams in a STARTED or FINISHED league.') is the legacy API text. The UI uses the `conflictTeamsFrozen` key from the l10n table ("Teams are frozen. League has started."), as the key table says. The legacy wording is not shown anywhere in the app.
- `canDelete`: implemented as the spec states (status PLANNED AND `flags.deleteLeague`), independent of `flags.lifecycle`. The legacy `canDeleteLeague` returned true when lifecycle was off. Kept as spec; revisit with S23 if delete should follow the legacy fallback.
- `canGenerateSchedule`: implemented as `canModifyTeams && teamCount >= 4` with no upper bound. The `ConflictKind.tooManyTeams` (30) check is not in this rule and is not added here; schedule generation (S31/S32) decides it.
- Extra API beyond the spec: `deleteBlocker`, `archiveBlocker` and `teamChangeBlocker` return `ConflictKind?`. A flag that switches an action off yields null (not a state conflict); only `can*` checks the flag. Covered by the matrix test.
- `lib/domain/app_error.dart` not changed: the three lifecycle `ConflictKind` values already existed.
- `appErrorMessage` maps the other `ConflictKind` values explicitly to the generic `errorConflict` (exhaustive switch, no default), instead of only the three lifecycle kinds. Not in the spec's file table; the component test file `test/components/app_error_message_test.dart` was added for it.
- Roadmap row and Status left unchanged, per the S22 task instructions.
