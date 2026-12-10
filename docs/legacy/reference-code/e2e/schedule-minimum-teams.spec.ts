import { test, expect } from "@playwright/test";
import { AuthPage, LeaguePage, TeamPage, SchedulePage } from "./helpers/page-objects";

test.describe("Schedule Generation Minimum Teams", () => {
  let authPage: AuthPage;
  let leaguePage: LeaguePage;
  let teamPage: TeamPage;
  let schedulePage: SchedulePage;

  test.beforeEach(async ({ page }) => {
    authPage = new AuthPage(page);
    leaguePage = new LeaguePage(page);
    teamPage = new TeamPage(page);
    schedulePage = new SchedulePage(page);

    const email = process.env.E2E_USERNAME;
    const password = process.env.E2E_PASSWORD;
    if (!email || !password) {
      throw new Error("E2E_USERNAME and E2E_PASSWORD must be set");
    }
    await authPage.goto();
    await authPage.login(email, password);
    await page.waitForSelector('[data-testid="league-grid-skeleton"]', { state: "detached" });
  });

  test("should disable schedule button with 3 teams", async ({ page }) => {
    const leagueName = `Min Teams Test ${Date.now()}`;
    await leaguePage.createLeague(leagueName, "2025");

    // The createLeague method navigates to the new league's page.
    // We need to go back to the dashboard to find and open it again.
    await page.goto("/dashboard");
    await page.waitForSelector('[data-testid="league-grid-skeleton"]', { state: "detached" });

    await leaguePage.openLeague(leagueName);

    await teamPage.addMultipleTeams(["Team A", "Team B", "Team C"]);

    const generateButton = authPage.getPage().locator('[data-testid="generate-schedule-button"]');
    await expect(generateButton).not.toBeEnabled();
  });

  test("should generate 12 matches with 4 teams", async ({ page }) => {
    const leagueName = `Generate 12 Matches ${Date.now()}`;
    await leaguePage.createLeague(leagueName, "2025");

    // The createLeague method navigates to the new league's page.
    // We need to go back to the dashboard to find and open it again.
    await page.goto("/dashboard");
    await page.waitForSelector('[data-testid="league-grid-skeleton"]', { state: "detached" });

    await leaguePage.openLeague(leagueName);

    await teamPage.addMultipleTeams(["Team 1", "Team 2", "Team 3", "Team 4"]);

    await schedulePage.generateSchedule();
    await schedulePage.goToScheduleTab();

    const matchesLocator = authPage.getPage().locator('[data-testid="match-row"]');
    await matchesLocator.first().waitFor();

    await expect(matchesLocator).toHaveCount(12);
  });
});
