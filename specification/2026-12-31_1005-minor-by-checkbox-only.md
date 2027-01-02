# S185 Minor rule by checkbox only

**Status:** Draft | **Release:** v0.11.0 Team management | **ID:** S185

**Depends on:** `2026-12-31_0900-team-management-design-record.md`, `2026-12-09_1315-team-roster-schema.md`

## TLDR

Backend and a small UI change. Today a person counts as a minor when the checkbox is set or when the birth year gives an age at or below `minor_age_threshold` (15). The age of majority and the rules for children differ by country, so the app stops deriving it (S172 T27, amends S90 D5). The checkbox set by the manager becomes the only mark. The optional birth year stays as plain data. A backfill sets the checkbox for everyone the old rule covered, so nobody becomes public by this change.

## Goal

One explicit mark for a minor, set by a person who knows the team, and no calculation by the app.

## Non-goals

- No removal of the birth year field. No new rule per country.
- No change to what a minor's public projection shows (S95).

## Legacy behaviour reference

NEW. Changes S93 (`team_person_is_minor`, `supabase/migrations/20261217100000_team_people.sql`).

## Design notes

- **Backfill first:** `update team_people set is_minor = true` for every row where the old rule is true and the checkbox is false (birth year not null and `year(now) - birth_year <= minor_age_threshold`).
- **Function:** `team_person_is_minor(p)` returns `p.is_minor`. Signature and grants stay, so S95, S103 and S173 keep calling it.
- **Config:** `minor_age_threshold` is no longer read by the database. The row is set to not client visible and its description says "retired by S185". It is not deleted, so an older client that reads it does not fail.
- **App:** the person form no longer marks or disables the checkbox from the birth year and no longer reads the threshold. The hint next to the checkbox says that the manager decides. `lib/domain/roster_rules.dart` loses the age rule.
- The decision record 0026 already notes the change of D5; S90 section 8 ("Minors") gets a pointer.

## Files to create / change

Paths use the layout of today. If the regrouping of the app code by context (S172 T30) has landed, the files go to the matching context folder.

| Path | Action | Purpose |
|---|---|---|
| `supabase/migrations/<ts>_minor_by_checkbox.sql` | create | backfill, function, config row |
| `supabase/tests/team_people.test.sql` | change | checkbox only, birth year alone is not a minor |
| `supabase/tests/minor_by_checkbox.test.sql` | create | backfill cases |
| `lib/domain/roster_rules.dart`, `lib/models/team_person.dart`, `lib/services/remote_config_service.dart`, `lib/services/supabase/supabase_team_roster_service.dart`, `lib/controllers/team_editor_controller.dart`, `lib/pages/teams/person_form_dialog.dart` | change | remove the age rule and the threshold |
| `lib/l10n/app_en.arb`, `lib/l10n/app_pl.arb` | change | hint text |
| `specification/2026-12-09_1300-teams-and-managers-design-record.md`, `supabase/CLAUDE.md`, `agent_docs/environment-setup.md` | change | D5 pointer, config key retired |

## Service API

None new. `RemoteConfigService` loses the minor threshold.

## Controller API

None new.

## l10n keys

| Key | EN | PL |
|---|---|---|
| `personMinorHint` (changed) | Tick this for a person who is a minor under the law that applies to your team. The app does not work it out from the birth year. | Zaznacz, jeśli ta osoba jest niepełnoletnia według prawa, które obowiązuje Twoją drużynę. Aplikacja nie wylicza tego z roku urodzenia. |

## Acceptance criteria

- [ ] After the migration every row the old rule treated as a minor has the checkbox set; the count of minors by the function is the same before and after (pgTAP on a prepared data set).
- [ ] A new entry with a birth year of a child and no checkbox is not a minor.
- [ ] `team_person_is_minor` reads no config value; the public projection and the link rule follow the checkbox.
- [ ] The person form does not change the checkbox when the birth year changes.
- [ ] S172 measures: none applies.
- [ ] Both languages; no overflow at 320 dp and text scale 2.

## Tests to write

- `supabase/tests/minor_by_checkbox.test.sql`
- `test/domain/roster_rules_test.dart`
- `test/pages/teams/person_form_dialog_test.dart` (extended)

## Open questions

None. Decided in S172 (T27).

## Done when

- [ ] Acceptance criteria above all checked
- [ ] `supabase db reset`, `supabase db lint`, `supabase test db` green
- [ ] `flutter analyze` clean and `flutter test` green
- [ ] New strings present in both ARB files, `flutter gen-l10n` run, no hardcoded user-facing strings
- [ ] Relevant `CLAUDE.md` maps updated
- [ ] Roadmap row status updated in `specification/roadmap.md`
- [ ] One PR for this spec only
