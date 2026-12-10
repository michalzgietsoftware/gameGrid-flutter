import { expect, test, type Page } from "@playwright/test";
import { createE2eUser, randomTag, type E2eUser } from "../helpers/users";
import { control, enableSemantics, tap } from "../helpers/flutter_web";
import { addTeam, createLeague, enterSets, generateSchedule, readRowTeams, signIn } from "../helpers/flows";

/**
 * Port of the legacy public-league-rls spec (S48 slice B): who may see a match page (`/matches/<id>`)
 * and a league route. The owner creates the league; the anonymous visitor (a context without a session)
 * and a second signed-in user (B) are checked against it. Public: the match and the public league page
 * open for anonymous visitors. Private: the match page shows the not-found view for anonymous and for B,
 * and B gets the league not-found view on the owner's `/leagues/<id>`.
 */

const TEAMS = ["Team Alpha", "Team Beta", "Team Gamma", "Team Delta"];

let owner: E2eUser;
let other: E2eUser;

test.beforeAll(async () => {
  owner = await createE2eUser();
  other = await createE2eUser();
});

/** The id in `/leagues/<id>` or `/matches/<id>` (the last path segment). */
function lastSegment(url: string): string {
  return new URL(url).pathname.split("/").filter(Boolean).pop() ?? "";
}

/**
 * The owner's league with 4 teams and 12 matches, all in the owner's browser. Optionally one set-by-set
 * result on row 0. Returns the league id and the match id of row 0 (read from the match page the arrow
 * opens, the app's own link).
 */
async function ownerLeague(
  page: Page,
  name: string,
  options: { isPublic: boolean; result?: [number, number][] },
): Promise<{ leagueId: string; matchId: string; home: string; away: string }> {
  await signIn(page, owner);
  await createLeague(page, name, { isPublic: options.isPublic });
  await expect(page).toHaveURL(/\/leagues\/[^/?]+/);
  const leagueId = lastSegment(page.url());
  for (const team of TEAMS) {
    await addTeam(page, team);
  }
  await generateSchedule(page, 12);
  if (options.result) {
    await page.getByRole("tab", { name: "Schedule" }).click();
    await enterSets(page, 0, options.result);
  }
  const { home, away } = await readRowTeams(page, 0, TEAMS);
  await page.getByRole("tab", { name: "Schedule" }).click();
  await control(page, "match-detail-button").first().click();
  await expect(page).toHaveURL(/\/matches\//, { timeout: 30_000 });
  return { leagueId, matchId: lastSegment(page.url()), home, away };
}

/** A new browser context with no session, same viewport and base URL as the project. */
async function anonymousPage(browser: import("@playwright/test").Browser, baseURL: string | undefined): Promise<{ page: Page; close: () => Promise<void> }> {
  const context = await browser.newContext({ baseURL, viewport: { width: 1280, height: 2600 } });
  const page = await context.newPage();
  return { page, close: () => context.close() };
}

test("public league: an anonymous visitor sees the match page and the public league page", async ({ browser, page: ownerPage }, testInfo) => {
  test.setTimeout(420_000);
  const leagueName = `e2e-${randomTag(4)} Public`;
  const { leagueId, matchId, home, away } = await ownerLeague(ownerPage, leagueName, {
    isPublic: true,
    result: [[25, 20], [25, 22], [25, 19]],
  });

  const anon = await anonymousPage(browser, testInfo.project.use.baseURL);
  try {
    await anon.page.goto(`/matches/${matchId}`);
    await enableSemantics(anon.page);
    await expect(control(anon.page, "match-home-team")).toContainText(home);
    await expect(control(anon.page, "match-away-team")).toContainText(away);
    // The finished score (3 to 0 in the label read by screen readers) and the not-found view absent.
    await expect(control(anon.page, "match-score")).toContainText("3 to 0");
    await expect(control(anon.page, "not-found")).toHaveCount(0);

    await anon.page.goto(`/public/leagues/${leagueId}`);
    await enableSemantics(anon.page);
    await expect(anon.page.getByText("Read-only view").first()).toBeVisible({ timeout: 30_000 });
    await expect(anon.page.getByText(leagueName).first()).toBeVisible();
  } finally {
    await anon.close();
  }
});

test("private league: anonymous and another user get the not-found view, and B cannot open the league", async ({ browser, page: ownerPage }, testInfo) => {
  test.setTimeout(420_000);
  const leagueName = `e2e-${randomTag(4)} Private`;
  const { leagueId, matchId } = await ownerLeague(ownerPage, leagueName, { isPublic: false });

  const anon = await anonymousPage(browser, testInfo.project.use.baseURL);
  try {
    await anon.page.goto(`/matches/${matchId}`);
    await enableSemantics(anon.page);
    await expect(control(anon.page, "not-found")).toBeVisible({ timeout: 30_000 });
    await expect(control(anon.page, "match-home-team")).toHaveCount(0);
  } finally {
    await anon.close();
  }

  // User B: a signed-in session of another account, in its own context.
  const otherContext = await browser.newContext({ baseURL: testInfo.project.use.baseURL, viewport: { width: 1280, height: 2600 } });
  const otherPage = await otherContext.newPage();
  try {
    await signIn(otherPage, other);
    await otherPage.goto(`/matches/${matchId}`);
    await enableSemantics(otherPage);
    await expect(control(otherPage, "not-found")).toBeVisible({ timeout: 30_000 });
    await expect(control(otherPage, "match-home-team")).toHaveCount(0);

    await otherPage.goto(`/leagues/${leagueId}`);
    await enableSemantics(otherPage);
    await expect(control(otherPage, "league-not-found")).toBeVisible({ timeout: 30_000 });
    await expect(control(otherPage, "add-team-button")).toHaveCount(0);
  } finally {
    await otherContext.close();
  }
});
