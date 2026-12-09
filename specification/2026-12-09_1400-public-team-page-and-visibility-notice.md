# S102 Public team page and the visibility notice

**Status:** Draft | **Release:** v0.10.0 Teams & managers | **ID:** S102

**Depends on:** `2026-12-09_1325-team-visibility-and-public-projection.md`, `2026-12-09_1335-my-teams-and-team-editor-ui.md`, `2026-12-06_1240-public-league-page.md`, `2026-12-09_1355-gamegrid-privacy-policy-and-consent-texts.md`

## TLDR

Anonymous route `/teams/:id` renders `get_public_team` (S95): name, city, description, logo, the public leagues the team plays in (links to the S45 league pages) and the roster (number and position; name or nickname only with consent, S90 D4) and staff (roles; name only with consent); 404 when the team is not visible. The team editor gets the owner's default public/private toggle (S90 D7: always editable; while an ongoing public league forces visibility, a line shows the reason and that the default applies when that league ends) and the one-time notice when the effective visibility differs from what this manager last acknowledged. Public league and match pages link team names to the team page when the entry is linked.

## Goal

The owner's "team page can be public or private; teams in public leagues become public; the manager is told once" behaviour, with no personal data beyond S95's projection.

## Non-goals

- No photos (S103).
- No link-preview meta for team pages in the Netlify edge function (S68 follow-up, Backlog).
- No social links or gallery (Backlog "Public team pages").

## Legacy behaviour reference

S43/S45 public pages (404 for invisible content), S87 visibility badge and toggle.

## Files to create / change

| Path | Action | Purpose |
|---|---|---|
| `lib/services/team_profile_service.dart` and implementation and fake | change | `publicTeam(id)`, `myVisibility(id)`, `acknowledgeVisibility(id)` |
| `lib/models/public_team.dart`, `lib/models/team_visibility.dart` | create | models of the S95 JSON |
| `lib/controllers/public_team_controller.dart` | create | load, not found |
| `lib/controllers/team_visibility_controller.dart` | create | state, toggle, acknowledge |
| `lib/pages/public/public_team_page.dart` | create | view |
| `lib/pages/teams/team_visibility_section.dart` | create | toggle, reason, notice banner in the editor |
| `lib/pages/public/public_league_page.dart`, `lib/pages/match/match_team_block.dart` | change | team name links when linked (`team_profile_id` in the read model) |
| `lib/router/routes.dart`, `lib/router/app_router.dart` | change | `/teams/:id` public (guard allows anon) |
| `lib/l10n/app_en.arb`, `lib/l10n/app_pl.arb` | change | keys below |

## Service API

```dart
Future<Result<PublicTeam?>> publicTeam(String teamProfileId); // null = not visible (404)
Future<Result<TeamVisibility>> myVisibility(String teamProfileId); // effective, manual, forcedBy, acknowledged
Future<Result<void>> acknowledgeVisibility(String teamProfileId);
```

## Controller API

```dart
class TeamVisibilityController extends BaseController {
  TeamVisibilityController(String teamProfileId, TeamProfileService teams);
  TeamVisibility? get state;
  bool get showNotice; // state.effective != state.acknowledged
  bool get forced; // forcedBy is not empty; the toggle stays enabled and edits the stored default
  Future<void> load();
  Future<Result<void>> setManualPublic(bool value);
  Future<void> dismissNotice(); // calls acknowledge; hides on success
}
```

## l10n keys

| Key | EN | PL |
|---|---|---|
| `teamPagePublic` | Public team page | Publiczna strona drużyny |
| `teamPageDefaultLabel` | Team page public by default | Strona drużyny domyślnie publiczna |
| `teamPageForcedPublic` | Public now because the team plays in an ongoing public league: {leagues}. Your default applies again when it ends. | Teraz publiczna, bo drużyna gra w trwającej publicznej lidze: {leagues}. Twoje ustawienie wróci, gdy liga się zakończy. |
| `teamNoticeNowPublic` | Your team page is now public because the team plays in {leagues}. Visitors see the roster as described in the privacy policy. | Strona Twojej drużyny jest teraz publiczna, bo drużyna gra w lidze {leagues}. Odwiedzający widzą skład zgodnie z polityką prywatności. |
| `teamNoticeNowPrivate` | Your team page is private again. | Strona Twojej drużyny jest znowu prywatna. |
| `teamNoticeDismiss` | Got it | Rozumiem |
| `publicTeamPlaysIn` | Plays in | Gra w |
| `publicTeamPlayers` | Players | Zawodnicy |
| `publicTeamStaff` | Staff | Sztab |
| `publicTeamNotFound` | This team page does not exist or is private. | Ta strona drużyny nie istnieje lub jest prywatna. |

## Acceptance criteria

- [ ] Anon opens a team linked to a public league and sees exactly the fields of the S95 projection; a private team returns the not-found page.
- [ ] The notice appears on the manager's first visit after a change in either direction and not again after "Got it"; a second manager still sees it once.
- [ ] While forced, the toggle stays enabled, shows the stored default and the reason line with the league names; the default applies when the last ongoing public league ends.
- [ ] A row without consent, and every minor row, shows number and position only (no alias, no name part).
- [ ] Team names on public league and match pages link only for linked entries.
- [ ] No overflow at 320 dp and text scale 2; both languages; both themes.
- [ ] Not released while S101 pages still carry the draft banner (release checklist).

## Tests to write

- `test/controllers/public_team_controller_test.dart`
- `test/controllers/team_visibility_controller_test.dart`
- `test/pages/public/public_team_page_test.dart`
- `test/pages/teams/team_visibility_section_test.dart`
- `e2e/` spec for the anonymous team page (extend S48 if the suite is active)

## Open questions

None. Decided 2026-12-09 (S90 D4, D5, D7).

## Done when

- [ ] Acceptance criteria above all checked
- [ ] `flutter analyze` clean and `flutter test` green
- [ ] New strings present in both ARB files, `flutter gen-l10n` run, no hardcoded user-facing strings
- [ ] Relevant `CLAUDE.md` maps updated
- [ ] Roadmap row status updated in `specification/roadmap.md`
- [ ] One PR for this spec only
