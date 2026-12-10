import { test, expect, type Page } from "@playwright/test";
import { AuthPage, TeamPage, SchedulePage } from "./helpers/page-objects";
import { DEFAULT_TIMEOUT } from "./helpers/constants";

/**
 * E2E Test: RLS Policies for Public and Private Match Visibility
 *
 * This test suite verifies the Row-Level Security (RLS) policies concerning
 * access to match detail pages (/matches/*) for anonymous users.
 *
 * Test Scenarios:
 * 1. Public Match Test:
 *    - A user creates a PUBLIC league with a schedule.
 *    - The user logs out.
 *    - An anonymous user attempts to view a match detail page from that league.
 *    - Expected Result: The anonymous user SHOULD be able to see the match details.
 *
 * 2. Private Match Test:
 *    - A user creates a PRIVATE league with a schedule.
 *    - The user logs out.
 *    - An anonymous user attempts to view a match detail page from that league.
 *    - Expected Result: The anonymous user SHOULD NOT be able to see the match details
 *      and should be redirected or shown an error.
 */
test.describe("RLS Policies for Match Visibility", () => {
  const primaryEmail = process.env.E2E_USERNAME;
  const primaryPassword = process.env.E2E_PASSWORD;

  /**
   * Helper function to create a league, add teams, generate a schedule,
   * and extract the ID of the first match.
   *
   * @param page - The Playwright Page object.
   * @param isPublic - Whether the league should be public or private.
   * @returns The UUID of the first match in the generated schedule.
   */
  async function setupLeagueAndGetMatchId(page: Page, isPublic: boolean): Promise<string> {
    const authPage = new AuthPage(page);
    const teamPage = new TeamPage(page);
    const schedulePage = new SchedulePage(page);

    // Step 1: Login and create a league
    await authPage.goto();
    // eslint-disable-next-line @typescript-eslint/no-non-null-assertion
    await authPage.login(primaryEmail!, primaryPassword!);
    await page.waitForSelector('[data-testid="league-grid-skeleton"]', { state: "detached" });

    const leagueName = `Match RLS Test League ${isPublic ? "Public" : "Private"} ${Date.now()}`;
    await page.goto("/dashboard");

    const createButton = page
      .locator("button")
      .filter({ hasText: /Create.*League/i })
      .first();
    await createButton.click();

    await expect(page.locator("[role='dialog']")).toBeVisible();
    await page.fill('input[data-testid="league-name-input"]', leagueName);
    await page.fill('input[data-testid="season-name-input"]', "2025");

    if (isPublic) {
      const publicCheckbox = page.locator('[data-testid="is-public-checkbox"]');
      await publicCheckbox.check();
      await expect(publicCheckbox).toBeChecked();
    }

    const responsePromise = page.waitForResponse(
      (res: { url: () => string; request: () => { method: () => string }; status: () => number }) =>
        res.url().endsWith("/api/leagues") && res.request().method() === "POST" && res.status() < 400
    );
    await page.locator('button[data-testid="create-league-submit"]').click();
    const response = await responsePromise;
    const responseData = await response.json();
    const leagueId = responseData.id;

    // Step 2: Add teams and generate a schedule
    await page.goto(`/leagues/${leagueId}`);
    await teamPage.addMultipleTeams(["Team RLS A", "Team RLS B", "Team RLS C", "Team RLS D"]);
    await schedulePage.generateSchedule();
    await schedulePage.goToScheduleTab();

    // Step 3: Extract the first match ID from the navigation link
    const firstMatchRow = page.locator('[data-testid="match-row"]').first();
    // Find the link by its href attribute, which is more stable
    const matchLink = firstMatchRow.locator('a[href*="/matches/"]');

    // Get the href attribute
    const href = await matchLink.getAttribute("href");
    if (!href) {
      throw new Error("Could not find href attribute on match link.");
    }

    const matchId = href.split("/matches/")[1];

    if (!matchId) {
      throw new Error("Failed to extract match ID from the href attribute.");
    }

    return matchId;
  }

  test("should allow anonymous users to view a match from a PUBLIC league", async ({ page, context }) => {
    // 1. Setup: Create a public league and get a match ID
    const matchId = await setupLeagueAndGetMatchId(page, true);

    // 2. Logout and clear session by clicking the logout button in dropdown
    // Open user dropdown menu
    await page.click('button:has-text("' + primaryEmail + '")');
    // Click logout in dropdown
    await page.click('text="Logout"');
    await page.waitForURL("/");
    await context.clearCookies();

    // 3. Action: Visit the match detail page as an anonymous user
    await page.goto(`/matches/${matchId}`);

    // 4. Assertion: Verify the user can see the match details
    await expect(page).toHaveURL(`/matches/${matchId}`, { timeout: DEFAULT_TIMEOUT });
    // For a new match, the status "SCHEDULED" should be visible.
    await expect(page.locator('text="SCHEDULED"')).toBeVisible();
  });

  test("should NOT allow anonymous users to view a match from a PRIVATE league", async ({ page, context }) => {
    // 1. Setup: Create a private league and get a match ID
    const matchId = await setupLeagueAndGetMatchId(page, false);

    // 2. Logout and clear session by clicking the logout button in dropdown
    // Open user dropdown menu
    await page.click('button:has-text("' + primaryEmail + '")');
    // Click logout in dropdown
    await page.click('text="Logout"');
    await page.waitForURL("/");
    await context.clearCookies();

    // 3. Action: Visit the match detail page as an anonymous user
    await page.goto(`/matches/${matchId}`);

    // 4. Assertion: Verify access is denied (user is redirected to 404, not login)
    // The application logic now redirects to 404 for private resources to avoid leaking information.
    await expect(page).not.toHaveURL(`/matches/${matchId}`, { timeout: DEFAULT_TIMEOUT });
    await expect(page.locator("h1")).toContainText("GameGrid");
  });
});
