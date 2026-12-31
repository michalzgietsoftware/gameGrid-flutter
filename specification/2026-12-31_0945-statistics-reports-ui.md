# S181 Statistics reports on the team page

**Status:** Draft | **Release:** v0.11.0 Team management | **ID:** S181

**Depends on:** `2026-12-31_0900-team-management-design-record.md`, `2026-12-31_0940-statistics-reports-storage.md`, `2026-12-31_0930-player-and-staff-team-view.md`

## TLDR

UI for S180. The team editor gets a section "Statistics reports": the list of PDF reports sent from VolleyRef, each opened through a signed link, with delete for managers and the switch "Players can read reports" (S172 T17). The member page of S178 shows the same list to staff, to users on the statistics access list and, when the switch is on, to players. The web app only lists and opens the files.

## Goal

The people who may read a team's statistics find its reports on the team page.

## Non-goals

- No upload from the web app (VolleyRef sends the file). No preview rendering, no parsing.

## Legacy behaviour reference

NEW. Pattern: statistics access section (S112).

## Design notes

- Each row: title, match date, opponent, size, who sent it and when. A tap asks the service for a signed URL (1 hour) and opens it in a new tab; the URL is never stored or logged.
- A report tied to a league match links to the match page.
- Managers: delete with a confirmation, and the switch `reportsPlayersCanRead`.
- Empty state explains that reports are sent from VolleyRef by the statistician after a match.
- Plan ended: the `teamPlanEnded` banner of S176; the owner sees "Delete all reports".
- The dashboard Statistics section (S139) links to the list for users on the access list.

## Files to create / change

Paths use the layout of today. If the regrouping of the app code by context (S172 T30) has landed, the files go to the matching context folder.

| Path | Action | Purpose |
|---|---|---|
| `lib/services/team_reports_service.dart`, `lib/services/supabase/supabase_team_reports_service.dart`, `test/fakes/fake_team_reports_service.dart` | create | list, signed URL, delete, setting |
| `lib/models/team_statistics_report.dart` | create | model |
| `lib/controllers/team_reports_controller.dart` | create | section logic |
| `lib/pages/teams/team_reports_section.dart` | create | view |
| `lib/pages/teams/team_editor_page.dart`, `lib/pages/teams/member_team_page.dart`, `lib/pages/dashboard/statistics_section.dart` | change | entry points |
| `lib/services/CLAUDE.md` | change | the second service that uses Supabase Storage |
| `lib/l10n/app_en.arb`, `lib/l10n/app_pl.arb` | change | keys below |

## Service API

```dart
abstract class TeamReportsService {
  Future<Result<List<TeamStatisticsReport>>> list(String teamProfileId);
  Future<Result<Uri>> signedUrl(TeamStatisticsReport report);
  Future<Result<void>> delete(TeamStatisticsReport report);
  Future<Result<void>> deleteAll(String teamProfileId);
  Future<Result<void>> setPlayersCanRead(String teamProfileId, bool value);
}
```

## Controller API

```dart
class TeamReportsController extends ChangeNotifier {
  TeamReportsController(String teamProfileId, TeamReportsService reports, TeamPlanService plan);
  Future<void> load();
  Future<Result<Uri>> open(TeamStatisticsReport report);
  Future<Result<void>> delete(TeamStatisticsReport report);
  Future<Result<void>> setPlayersCanRead(bool value);
}
```

## l10n keys

| Key | EN | PL |
|---|---|---|
| `reportsTitle` | Statistics reports | Raporty statystyk |
| `reportsEmpty` | No reports yet. The statistician sends a report from VolleyRef after a match. | Nie ma jeszcze raportów. Statystyk wysyła raport z VolleyRef po meczu. |
| `reportsOpen` | Open the PDF | Otwórz PDF |
| `reportsSentBy` | Sent by {name} on {date} | Wysłał(a) {name}, {date} |
| `reportsDelete` | Delete the report | Usuń raport |
| `reportsDeleteConfirm` | The file will be deleted for everyone. | Plik zostanie usunięty dla wszystkich. |
| `reportsPlayersCanRead` | Players can read reports | Zawodnicy mogą czytać raporty |
| `reportsDeleteAll` | Delete all reports | Usuń wszystkie raporty |

## Acceptance criteria

- [ ] The list shows what the service returns for the caller; a player sees the section only when reports are returned.
- [ ] Opening a report uses a signed URL that is not kept in state after use and not logged.
- [ ] Delete and the switch are shown only to managers.
- [ ] With `plan_required` the banner is shown instead of the list.
- [ ] S172 measures: none applies.
- [ ] Both languages; no overflow at 320 dp and text scale 2.

## Tests to write

- `test/controllers/team_reports_controller_test.dart`
- `test/services/supabase/supabase_team_reports_service_test.dart`
- `test/pages/teams/team_reports_section_test.dart`
- `test/models/team_statistics_report_test.dart`

## Open questions

None.

## Done when

- [ ] Acceptance criteria above all checked
- [ ] `flutter analyze` clean and `flutter test` green
- [ ] New strings present in both ARB files, `flutter gen-l10n` run, no hardcoded user-facing strings
- [ ] Relevant `CLAUDE.md` maps updated
- [ ] Roadmap row status updated in `specification/roadmap.md`
- [ ] One PR for this spec only
