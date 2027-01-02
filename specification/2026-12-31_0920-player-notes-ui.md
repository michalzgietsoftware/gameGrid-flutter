# S176 Player notes in the team panel: notebook, visibility and availability

**Status:** Draft | **Release:** v0.11.0 Team management | **ID:** S176

**Depends on:** `2026-12-31_0900-team-management-design-record.md`, `2026-12-31_0915-player-notes-schema.md`, `2026-12-09_1335-my-teams-and-team-editor-ui.md`

## TLDR

UI for S175. A manager opens a person of the roster and gets a notebook: notes by category, add and edit with draft or published, the visibility override for that player and the availability status. The team editor gets the team defaults for visibility. Every free-text field carries the hint against health data (measure M1). When the plan has ended, the notebook shows a message with the deletion date instead of the notes. The same notebook page is reused for staff by S178.

## Goal

A coach can keep and share notes about players without leaving the team panel.

## Non-goals

- No player view and no dashboard section (S178). No invitations (S177).
- No rich text, no attachments, no search across teams.

## Legacy behaviour reference

NEW. UI pattern: the team editor and person form of S97, the statistics access page of S112.

## Design notes

- Entry point: a "Notes" action on `RosterPersonTile` and in the person form, for an entry with the role `player`. Route `/teams/:teamId/people/:personId/notes`.
- The notebook lists the four categories as sections, newest first. A draft has a badge. A note shows its date and, for writers, the author.
- The add and edit dialog has: category, text (2000 characters, counter), a switch "visible to the player when published" explained by the current effective setting, and Save as draft or Publish. Below the text field the hint `notesHealthHint` is always visible (M1).
- "What this player sees": four switches for the override, each with a third state "team default".
- Availability: available, or unavailable with an optional date. No reason field (M3); the label says so.
- Team editor: a section "Notes for players" with the four team defaults, visible to managers.
- Export: a manager action "All notes about this person" shows the JSON of `export_person_notes` as text with a copy button (answer to an access request).
- Plan: the page loads `team_plan_state`. With `plan_required` it shows `teamPlanEnded` with the date and, for the owner, "Delete all notes".
- The controller decides what is editable from the access level; the database decides in the end.

## Files to create / change

Paths use the layout of today. If the regrouping of the app code by context (S172 T30) has landed, the files go to the matching context folder.

| Path | Action | Purpose |
|---|---|---|
| `lib/services/team_notes_service.dart`, `lib/services/supabase/supabase_team_notes_service.dart`, `test/fakes/fake_team_notes_service.dart` | create | RPC wrappers of S175 |
| `lib/services/team_plan_service.dart`, `lib/services/supabase/supabase_team_plan_service.dart`, `test/fakes/fake_team_plan_service.dart` | create | `team_plan_state` |
| `lib/models/team_note.dart`, `lib/models/team_note_settings.dart`, `lib/models/team_plan_state.dart` | create | models |
| `lib/models/team_person.dart` | change | availability |
| `lib/controllers/person_notes_controller.dart`, `lib/controllers/team_note_settings_controller.dart` | create | notebook, team defaults |
| `lib/pages/teams/person_notes_page.dart`, `lib/pages/teams/note_form_dialog.dart`, `lib/pages/teams/note_visibility_section.dart`, `lib/pages/teams/team_plan_banner.dart` | create | views |
| `lib/pages/teams/team_editor_page.dart`, `lib/pages/teams/roster_person_tile.dart`, `lib/pages/teams/person_form_dialog.dart` | change | entry points, defaults section, availability |
| `lib/router/routes.dart`, `lib/router/app_router.dart` | change | notebook route |
| `lib/domain/app_error.dart`, `agent_docs/error-codes.md` | change | `planRequired`, `notesLimitReached`, `noteNotFound` |
| `lib/l10n/app_en.arb`, `lib/l10n/app_pl.arb` | change | keys below |

## Service API

```dart
abstract class TeamNotesService {
  Future<Result<List<TeamNote>>> listPersonNotes(String personId);
  Future<Result<TeamNote>> createNote(String personId, NoteCategory category, String body, NoteStatus status);
  Future<Result<TeamNote>> updateNote(String noteId, NoteCategory category, String body, NoteStatus status);
  Future<Result<void>> deleteNote(String noteId);
  Future<Result<TeamNoteSettings>> getSettings(String teamProfileId);
  Future<Result<void>> setTeamDefaults(String teamProfileId, Map<NoteCategory, NoteVisibility> defaults);
  Future<Result<void>> setPersonOverrides(String personId, Map<NoteCategory, NoteVisibility?> overrides);
  Future<Result<void>> setAvailability(String personId, Availability availability, DateTime? until);
  Future<Result<String>> exportPersonNotes(String personId);
  Future<Result<void>> deleteTeamNotes(String teamProfileId);
}

abstract class TeamPlanService {
  Future<Result<TeamPlanState>> planState(String teamProfileId);
}
```

## Controller API

```dart
class PersonNotesController extends ChangeNotifier {
  PersonNotesController(String teamProfileId, String personId, TeamNotesService notes, TeamPlanService plan);
  Future<void> load();
  Future<Result<void>> save(NoteDraft draft);
  Future<Result<void>> delete(String noteId);
  Future<Result<void>> setOverride(NoteCategory category, NoteVisibility? value);
  Future<Result<void>> setAvailability(Availability availability, DateTime? until);
}
```

## l10n keys

| Key | EN | PL |
|---|---|---|
| `notesTitle` | Notes | Notatki |
| `noteCategoryRemark` | Remarks | Uwagi |
| `noteCategoryToTrain` | To train | Do przetrenowania |
| `noteCategoryStrength` | Strengths | Mocne strony |
| `noteCategoryWeakness` | Weaknesses | Słabe strony |
| `noteAdd` | Add a note | Dodaj notatkę |
| `noteSaveDraft` | Save as draft | Zapisz szkic |
| `notePublish` | Publish | Opublikuj |
| `noteDraftBadge` | Draft | Szkic |
| `notesHealthHint` | Do not enter health or medical information, for example injuries, illnesses or treatment. | Nie wpisuj informacji o zdrowiu, na przykład o kontuzjach, chorobach czy leczeniu. |
| `notesVisibilityTeamTitle` | Notes for players | Notatki dla zawodników |
| `notesVisibilityPlayerTitle` | What this player sees | Co widzi ten zawodnik |
| `noteVisibilityStaffOnly` | Staff only | Tylko sztab |
| `noteVisibilityPlayer` | Visible to the player | Widoczne dla zawodnika |
| `noteVisibilityTeamDefault` | Team default | Jak w ustawieniach drużyny |
| `availabilityTitle` | Availability | Dostępność |
| `availabilityAvailable` | Available | Dostępny |
| `availabilityUnavailable` | Unavailable | Niedostępny |
| `availabilityUntil` | Until (optional) | Do kiedy (opcjonalnie) |
| `availabilityNoReasonHint` | The reason is not recorded. | Powodu nie zapisujemy. |
| `notesExport` | All notes about this person | Wszystkie notatki o tej osobie |
| `teamPlanEnded` | The plan of this team has ended. Notes and reports will be deleted on {date}. | Plan tej drużyny wygasł. Notatki i raporty zostaną usunięte {date}. |
| `notesDeleteAll` | Delete all notes | Usuń wszystkie notatki |
| `appErrorNotesLimit` | This person has the maximum number of notes. | Ta osoba ma już maksymalną liczbę notatek. |

## Acceptance criteria

- [ ] A manager adds, edits, publishes and deletes a note; the list reloads from the service.
- [ ] `notesHealthHint` is visible in the note dialog in both languages without scrolling at 320 dp (S172 measure M1).
- [ ] The override shows three states and the team defaults section shows two; both call the service.
- [ ] Availability has no reason field (S172 measure M3).
- [ ] With `plan_required` the notebook shows `teamPlanEnded` with the date and no notes; the owner sees "Delete all notes".
- [ ] The export action is shown only to managers.
- [ ] Both languages; no overflow at 320 dp and text scale 2.

## Tests to write

- `test/controllers/person_notes_controller_test.dart`
- `test/controllers/team_note_settings_controller_test.dart`
- `test/services/supabase/supabase_team_notes_service_test.dart`
- `test/pages/teams/person_notes_page_test.dart`
- `test/pages/teams/note_form_dialog_test.dart`
- `test/models/team_note_test.dart`

## Open questions

None.

## Done when

- [ ] Acceptance criteria above all checked
- [ ] `flutter analyze` clean and `flutter test` green
- [ ] New strings present in both ARB files, `flutter gen-l10n` run, no hardcoded user-facing strings
- [ ] Relevant `CLAUDE.md` maps updated
- [ ] Roadmap row status updated in `specification/roadmap.md`
- [ ] One PR for this spec only
