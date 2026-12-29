# e2e - browser tests (S48)

Playwright tests against the Flutter web build, run against the **local** Supabase stack. Ported from the
legacy Playwright suite (`docs/legacy/reference-code/e2e/`).

## Run

```bash
mise run db-start        # the local stack must be up (never started or reset by these tests)
mise run e2e             # scripts/run_e2e.sh: builds the web app, runs Playwright, purges the test data
```

`scripts/run_e2e.sh` builds `build/web` with `--dart-define=E2E=true` and the local defines, starts
`e2e/serve-web.mjs` (Playwright `webServer`, SPA fallback), runs `npx playwright test`, and on every exit
path purges the `e2e-*@example.test` users and the leagues they own. Options: `E2E_SKIP_BUILD=1` reuses
`build/web`; `E2E_WEB_PORT` (default 3100); `E2E_BROWSER_PATH` (a Chromium-based executable). Without
`E2E_BROWSER_PATH`, a local run uses `/usr/sbin/brave-browser` when that file exists; otherwise the Playwright
`chromium` channel (CI, after `npx playwright install chromium`). Extra arguments go to `playwright test`
(for example `mise run e2e -- -g "schedule"`).

Install once: `cd e2e && PLAYWRIGHT_SKIP_BROWSER_DOWNLOAD=1 npm install` (Playwright is pinned exactly in
`package.json`; no browser is downloaded by this repo).

## Safety

- Only the local stack (`127.0.0.1` or `localhost`) is accepted, by `run_e2e.sh` and by `helpers/supabase_env.ts`.
- Keys are read at runtime from `supabase status -o env` (or the environment) and never printed. The
  service-role key is never used: users are created through the public sign-up endpoint with the anon key.
- Test users are `e2e-<hex>@example.test`, confirmed and purged only through `scripts/e2e_test_users.sh`
  (pattern `^e2e-[a-z0-9]{8,40}@example\.test$`, checked in the script, in the SQL and in `helpers/users.ts`).
  The purge deletes only leagues owned by those users, then their profiles and auth rows. Other rows are
  never read or written.
- Cleanup runs twice: Playwright `globalTeardown` (`helpers/teardown.ts`) and the `run_e2e.sh` exit trap.

## Layout

```
playwright.config.ts        projects, webServer (serve-web.mjs), globalTeardown, browser selection
serve-web.mjs               static server for build/web with SPA fallback (no dependency)
helpers/supabase_env.ts     local stack URL and anon key, host check
helpers/paths.ts            repo root and the users script path
helpers/users.ts            createE2eUser(): sign-up with the anon key, confirmation via the restricted script
helpers/teardown.ts         purgeE2eData() and the globalTeardown
helpers/flutter_web.ts      semantics locators (control, textField, fillField, tap, disabledIn, enableSemantics)
helpers/flows.ts            shared UI steps: signIn, createLeague, addTeam, generateSchedule, enterSets, enterFinal, readRowTeams
helpers/standings.ts        expected standings for the entered results (copy of the lib/domain points and sort rules)
specs/full_flow.spec.ts     login, league, 4 teams, 12 matches, 8 results, exact standings; 3 teams keep schedule disabled
specs/public_visibility.spec.ts  public match and league for anonymous; private match not-found for anonymous and another user; the other user cannot open the league
specs/change_password.spec.ts    change password in the UI, app signs out, old password fails, new password works
specs/delete_league.spec.ts      delete a PLANNED league from its card (confirm dialog); the dashboard no longer lists it
```

Scenario coverage (S48): full flow (12 matches, 8 results, exact standings), 3 teams (generate disabled),
delete a PLANNED league, change password then re-login, anonymous public and private match, other user's
league. Each spec creates its own `e2e-*` users; leagues are named `e2e-<tag> ...`.

## CI

`.github/workflows/e2e.yml` runs the same `scripts/run_e2e.sh` on `workflow_dispatch` and on pull requests to
`dev` (path filter: `lib/**`, `e2e/**`, `supabase/**`, `pubspec*`, `web/**`, the two e2e scripts and the workflow).
It starts `supabase start` in the job, installs Chromium with `npx playwright install --with-deps chromium`
(`PLAYWRIGHT_SKIP_BROWSER_DOWNLOAD` is not set in CI), uploads `e2e/test-results` and `e2e/playwright-report` on
failure, and always runs `supabase stop --no-backup`. The job is not in `ci.yml`, so it is not a branch-protection
check yet (owner decision, see the S48 spec).

## Flutter web notes

- Flutter draws to a canvas. The tests use the semantics tree: each widget with an identifier (table below)
  is a `flt-semantics[flt-semantics-identifier="<id>"]` node. A text field is an `<input>` inside its node,
  and when it has focus that input is the editing element Flutter takes key events from.
- Input recipe (`fillField` in `helpers/flutter_web.ts`), used for every text field:
  1. click the field, then wait until `document.activeElement` is that `<input>` (a focus wait, not a sleep);
  2. press End and 60 Backspace (clears the field; Control+A and Delete do not reach a Flutter field in a dialog);
  3. type with real key events (`keyboard.type`, 30 ms delay), not `locator.fill` (which sets the DOM value only);
  4. press Tab and wait two animation frames (`settleFrames`), then check the value survived the blur. Flutter
     re-renders the editing element from its own state on blur, so a value that is still there is in Flutter's
     state. If not, the whole cycle is retried (three attempts), and the test fails with a message if all three fail.
- Opening a dialog: `settleFrames` (two animation frames) after the first field is visible. No fixed sleep.
- Why not check the DOM value alone: a retry that only compared the DOM value passed while Flutter's own text
  was empty or had leftover characters (S48 iteration 1 and 2 screenshots: "eam AlphaTeam Alpha", "eTeam Delta").
- Flutter builds only the rows on screen into the semantics tree, so the viewport is 1280x2600 (a 12-match
  schedule fits in one screen). This changes the test viewport only, not the app layout.
- Tabs are found by role (`getByRole("tab", { name })`). Disabled state is read from `aria-disabled` on the
  identified node or a node inside it.
- Results: set-by-set entry (`set-N-home`, `set-N-away`) for seven of the eight results; one result in
  "Final score only" mode (`final-H-A`), so both S37 modes run.

## Identifiers

Reuse the legacy `data-testid` names where they existed. Set in `lib/**` with `TestId` (`lib/components/test_id.dart`):

| Identifier | Widget (file under lib/pages) | Legacy name |
|---|---|---|
| `login-email` | email field (auth/login_page.dart) | `email-input` |
| `login-password` | password field (auth/login_page.dart) | `password-input` |
| `login-submit` | sign-in button (auth/login_page.dart) | submit button |
| `create-league-button` | header "Create New League" (dashboard/leagues_section.dart) | button by text |
| `create-league-name` | league name field (dashboard/create_league_dialog.dart) | `league-name-input` |
| `create-league-season` | season field (dashboard/create_league_dialog.dart) | `season-name-input` |
| `create-league-submit` | create button (dashboard/create_league_dialog.dart) | `create-league-submit` |
| `add-team-button` | "Add team" (league/teams_tab.dart) | `add-team-button` |
| `team-name-input` | team name field (league/team_dialog.dart) | `team-name-input` |
| `add-team-submit` | Save in the team dialog, add and edit (league/team_dialog.dart) | `add-team-submit` |
| `team-name` | team name on a card (league/team_card.dart) | `team-name` |
| `generate-schedule-button` | "Generate schedule" (league/schedule_generate_section.dart) | `generate-schedule-button` |
| `schedule-options-submit` | Generate in the options dialog (league/schedule_options_dialog.dart) | (new) |
| `match-row` | one match in the schedule list (league/match_row.dart) | `match-row` |
| `set-N-home`, `set-N-away` | set score fields, N = 1 to 5 (league/add_result_sets.dart) | (set fields by aria-label) |
| `final-H-A` | final score chips, for example `final-3-0` (league/add_result_simple.dart) | (new) |
| `add-result-submit` | Save in the result dialog (league/add_result_dialog.dart) | `add-result-submit` |
| `standings-table` | standings table (league/standings_tab.dart) | `standings-table` (new) |
| `match-detail-button` | arrow to the match page in a schedule row (league/match_row.dart) | (new) |
| `match-home-team`, `match-away-team` | team blocks of the match page (match/match_page.dart) | (new) |
| `match-score` | finished score of the match page, label "H to A" (match/match_centre.dart) | (new) |
| `not-found` | the 404 view of an unknown or hidden match (not_found_page.dart) | (new) |
| `league-not-found` | the league page for an unknown or other user's league (league/league_detail_page.dart) | (new) |
| `change-password-current`, `change-password-new`, `change-password-confirm`, `change-password-submit` | change password form (profile/change_password_form.dart) | (new) |

Tabs (Teams, Schedule, Standings) are not identified: the tests use `getByRole("tab")`. The profile side
navigation (wide screens) is a button named "Change password Tab 2 of 3". The card's delete button is found by its role and name "Delete league" (no identifier: the cards repeat it),
the confirm dialog is an `alertdialog`, and the public-league checkbox is found by its name "Public League".
