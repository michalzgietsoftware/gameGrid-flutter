# S100 Claim link UI: share from the league, accept as manager

**Status:** Draft | **Release:** v0.10.0 Teams & managers | **ID:** S100

**Depends on:** `2026-12-09_1345-team-claim-link-schema.md`, `2026-12-09_1340-league-team-search-and-link-requests-ui.md`, `2026-12-06_0950-route-guard-and-redirects.md`

## TLDR

League owner/admin: an unlinked entry on the Teams tab gets "Invite team manager", which creates a claim link `<SITE_URL>/teams/claim#t=<token>` and shows it with copy and share buttons and a QR code (`MatchQrCode` component). Manager: the route `/teams/claim` reads the token from the fragment (never sent to servers or logs, same as S86 `/referee/#t=`), previews the league and entry also for a signed-out visitor, and offers "Sign in" or "Create an account to manage this team" (owner decision D1). Sign-in returns to the page with the token in memory; registration in claim mode adds the declaration checkbox and sends the token in the signup metadata, so the team is assigned automatically when the email is confirmed, on any device (S99 trigger). A signed-in user then lets them pick one of their teams or create a new one (declaration checkbox). Success opens the team editor.

## Goal

Close the "admin defines the team and invites the manager by link" loop on web and mobile.

## Non-goals

- No email delivery of the link (manual sharing only).
- No App Link / Universal Link registration for `/teams/claim` (web route; mobile opens it in the browser or the app if already handled by go_router on web).

## Legacy behaviour reference

S11 redirect rules (`/login?redirect=<safe path>`); the fragment is kept through the redirect by storing the token in memory (`ClaimTokenHolder`), not in the redirect query.

## Files to create / change

| Path | Action | Purpose |
|---|---|---|
| `lib/services/team_link_service.dart` and its Supabase implementation and fake | change | `createClaimLink`, `revokeClaimLink`, `previewClaim`, `claim` |
| `lib/controllers/claim_link_controller.dart` | create | league side: create, revoke |
| `lib/controllers/accept_team_claim_controller.dart` | create | preview, choose team, claim, states |
| `lib/pages/league/claim_link_dialog.dart` | create | link, copy, share, QR |
| `lib/pages/teams/accept_team_claim_page.dart` | create | manager side |
| `lib/router/routes.dart`, `lib/router/app_router.dart` | change | `/teams/claim` (public preview, no guard) |
| `lib/pages/auth/register_page.dart`, `lib/controllers/register_controller.dart`, `lib/services/auth_service.dart` | change | claim mode: declaration checkbox, `signUp(data: ...)` |
| `lib/controllers/session_controller.dart` (or a small first-sign-in hook) | change | read `team_claim_signup_results` once after sign-in |
| `lib/pages/league/team_card.dart` | change | "Invite team manager" for unlinked entries |
| `lib/l10n/app_en.arb`, `lib/l10n/app_pl.arb` | change | keys below |

## Service API

```dart
Future<Result<ClaimLink>> createClaimLink(String teamId); // ClaimLink(token, expiresAt)
Future<Result<void>> revokeClaimLink(String teamId);
Future<Result<ClaimPreview>> previewClaim(String token);
Future<Result<String>> claim(String token, {String? teamProfileId, String? declarationVersion}); // team profile id
```

`{"error": code}` responses map to `Conflict` kinds (`invalidOrExpiredClaim`, `rateLimited`, `teamAlreadyLinked`, `teamLimitReached`).

## Controller API

```dart
class AcceptTeamClaimController extends BaseController {
  AcceptTeamClaimController(String token, TeamLinkService links, TeamProfileService teams);
  ClaimPreview? get preview; List<TeamProfile> get myTeams; bool get canCreateNew;
  Future<void> load();
  Future<Result<String>> claimWithExisting(String teamProfileId);
  Future<Result<String>> claimWithNew({required bool declarationAccepted});
}
```

## l10n keys

| Key | EN | PL |
|---|---|---|
| `claimLinkInvite` | Invite team manager | Zaproś menedżera drużyny |
| `claimLinkTitle` | Link for the team manager | Link dla menedżera drużyny |
| `claimLinkExplain` | Send this link to the person who manages {team}. It works once and expires on {date}. | Wyślij ten link osobie, która zarządza drużyną {team}. Działa raz i wygasa {date}. |
| `claimLinkCopy` | Copy link | Kopiuj link |
| `claimLinkRevoke` | Revoke link | Unieważnij link |
| `acceptClaimTitle` | Manage {team} in {league} | Zarządzaj drużyną {team} w lidze {league} |
| `acceptClaimUseExisting` | Use one of my teams | Użyj jednej z moich drużyn |
| `acceptClaimCreateNew` | Create a new team "{team}" | Utwórz nową drużynę „{team}” |
| `acceptClaimInvalid` | This link is invalid or has expired. Ask the league admin for a new one. | Link jest nieprawidłowy lub wygasł. Poproś administratora ligi o nowy. |
| `acceptClaimRateLimited` | Too many attempts. Try again in 15 minutes. | Zbyt wiele prób. Spróbuj ponownie za 15 minut. |
| `acceptClaimSignIn` | Sign in to continue | Zaloguj się, aby kontynuować |
| `acceptClaimRegister` | Create an account to manage this team | Załóż konto, aby zarządzać drużyną |
| `acceptClaimConfirmEmail` | Confirm your email. Your team will be ready after that. | Potwierdź adres e-mail. Drużyna będzie gotowa zaraz potem. |
| `claimSignupTeamReady` | Your team {team} is ready. | Twoja drużyna {team} jest gotowa. |
| `claimSignupExpired` | The team link had expired. Ask the league admin for a new one. | Link do drużyny wygasł. Poproś administratora ligi o nowy. |

## Acceptance criteria

- [ ] The token is read from the fragment and never appears in a query string, log line or the redirect URL.
- [ ] Signed-out visitor returns to the claim page after login with the token still in memory.
- [ ] Registration from the claim page sends `gg_team_claim` and `gg_declaration_version` in the signup metadata and shows "Confirm your email; your team will be ready after that"; after confirmation (also opened on another device) the first sign-in shows the `team_claim_signup_results` outcome and opens the team editor on success.
- [ ] The register page outside claim mode never sends these keys.
- [ ] Every error code shows its message; success navigates to `/teams/<id>/manage` and replaces the history entry.
- [ ] "Create new" is disabled at the team limit with `myTeamsLimitReached`.
- [ ] The league side shows the link only to owner/admin and only for unlinked entries.

## Tests to write

- `test/controllers/accept_team_claim_controller_test.dart`
- `test/controllers/claim_link_controller_test.dart`
- `test/pages/teams/accept_team_claim_page_test.dart`
- `test/router/app_router_test.dart` (extend: `/teams/claim` is public; sign-in redirect keeps the token)
- `test/controllers/register_controller_test.dart` (extend: claim mode metadata)

## Open questions

- Should `/teams/claim` also open VolleyRef-style App Links on mobile? Default: no (web route only in v1).

## Done when

- [ ] Acceptance criteria above all checked
- [ ] `flutter analyze` clean and `flutter test` green
- [ ] New strings present in both ARB files, `flutter gen-l10n` run, no hardcoded user-facing strings
- [ ] Relevant `CLAUDE.md` maps updated
- [ ] Roadmap row status updated in `specification/roadmap.md`
- [ ] One PR for this spec only
