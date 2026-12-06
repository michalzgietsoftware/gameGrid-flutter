import { test, expect } from "@playwright/test";
import { AuthPage, LeaguePage, TeamPage, SchedulePage, MatchResultPage, StandingsPage } from "./helpers/page-objects";

/**
 * E2E Test: Complete User Flow (Refactored with Page Objects)
 *
 * Tests the full workflow from login to viewing standings:
 * 1. Login
 * 2. Create a league
 * 3. Add 4 teams
 * 4. Generate schedule
 * 5. Add match results
 * 6. View updated standings
 */
test.describe("Full User Flow", () => {
  let authPage: AuthPage;
  let leaguePage: LeaguePage;
  let teamPage: TeamPage;
  let schedulePage: SchedulePage;
  let matchResultPage: MatchResultPage;
  let standingsPage: StandingsPage;

  test.beforeEach(async ({ page }) => {
    // Initialize all Page Objects
    authPage = new AuthPage(page);
    leaguePage = new LeaguePage(page);
    teamPage = new TeamPage(page);
    schedulePage = new SchedulePage(page);
    matchResultPage = new MatchResultPage(page);
    standingsPage = new StandingsPage(page);
  });

  test("complete flow: login → create league → add teams → generate schedule → add results → view standings", async () => {
    // Step 1: Login
    const email = process.env.E2E_USERNAME;
    const password = process.env.E2E_PASSWORD;

    if (!email || !password) {
      throw new Error("E2E_USERNAME and E2E_PASSWORD environment variables must be set");
    }

    await authPage.goto();
    await authPage.login(email, password);
    await authPage.getPage().waitForSelector('[data-testid="league-grid-skeleton"]', { state: "detached" });

    // Step 2: Create a league
    const leagueName = `Test League ${Date.now()}`;
    await leaguePage.createLeague(leagueName, "2025");

    await authPage.getPage().goto("/dashboard");
    await authPage.getPage().waitForSelector('[data-testid="league-grid-skeleton"]', { state: "detached" });

    await leaguePage.openLeague(leagueName);

    // Step 3: Add 4 teams
    const teamNames = ["Team Alpha", "Team Beta", "Team Gamma", "Team Delta"];
    await teamPage.addMultipleTeams(teamNames);

    // Step 4: Generate schedule
    await schedulePage.generateSchedule();
    const matchCount = await schedulePage.getMatchCount();
    expect(matchCount).toBeGreaterThanOrEqual(12);

    // Step 5: Add match results
    const results = [
      { matchIndex: 0, score: "3-0" },
      { matchIndex: 1, score: "3-1" },
      { matchIndex: 2, score: "3-2" },
    ];

    await matchResultPage.addMultipleResults(results);

    // Step 6: Verify standings
    await standingsPage.verifyStandingsVisible();
    for (const teamName of teamNames) {
      await standingsPage.verifyTeamInStandings(teamName);
    }
    await standingsPage.verifyPointsExist();
  });

  test("prevent unauthorized access to another user's league", async ({ context }) => {
    // Step 1: Login and create a league
    const email = process.env.E2E_USERNAME;
    const password = process.env.E2E_PASSWORD;

    if (!email || !password) {
      throw new Error("E2E_USERNAME and E2E_PASSWORD environment variables must be set");
    }

    await authPage.goto();
    await authPage.login(email, password);
    await authPage.getPage().waitForSelector('[data-testid="league-grid-skeleton"]', { state: "detached" });

    const leagueName = `Private League ${Date.now()}`;
    await leaguePage.createLeague(leagueName, "2025");
    const leagueId = await leaguePage.getLeagueId();

    // Step 2: Log out by clearing cookies and storage
    await context.clearCookies();
    await context.clearPermissions();

    // Step 3: Try to access the league without authentication
    const testPage = context.pages()[0];
    await testPage.goto(`/leagues/${leagueId}`);

    // Should redirect to login page
    await expect(testPage).toHaveURL("/");
  });

  test("schedule generation button only appears with 4+ teams", async () => {
    // Step 1: Login
    const email = process.env.E2E_USERNAME;
    const password = process.env.E2E_PASSWORD;

    if (!email || !password) {
      throw new Error("E2E_USERNAME and E2E_PASSWORD environment variables must be set");
    }

    await authPage.goto();
    await authPage.login(email, password);
    await authPage.getPage().waitForSelector('[data-testid="league-grid-skeleton"]', { state: "detached" });

    // Step 2: Create a league
    const leagueName = `Button Test ${Date.now()}`;
    await leaguePage.createLeague(leagueName, "2025");

    await authPage.getPage().goto("/dashboard");
    await authPage.getPage().waitForSelector('[data-testid="league-grid-skeleton"]', { state: "detached" });

    await leaguePage.openLeague(leagueName);

    // Step 3: Add teams one by one and check button visibility
    // Initially with 0 teams, button should not be visible
    const page = authPage.getPage();
    const generateButton = page.locator('button[data-testid="generate-schedule-button"]');
    await expect(generateButton).not.toBeEnabled();

    // Add 3 teams - still shouldn't be visible
    for (let i = 1; i <= 3; i++) {
      await teamPage.addTeam(`Team ${i}`);
    }
    await expect(generateButton).not.toBeEnabled();

    // Add 4th team - now button should appear
    await teamPage.addTeam("Team 4");
    await expect(generateButton).toBeEnabled({ timeout: 5000 });
  });
});
