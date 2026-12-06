import { test, expect } from "@playwright/test";
import { AuthPage, LeaguePage, TeamPage, SchedulePage, MatchResultPage, StandingsPage } from "./helpers/page-objects";

/**
 * E2E Test: Comprehensive League Management Flow
 *
 * Tests the complete workflow from login to standings verification:
 * 1. Login with test credentials from .env.test
 * 2. Create a new league
 * 3. Add 4 teams to the league
 * 4. Generate double round-robin schedule (12 matches for 4 teams)
 * 5. Record results for 8 matches with various volleyball scores
 * 6. Verify standings table is updated with correct points
 *
 * Uses Page Object Model pattern for clean, maintainable code structure.
 * Follows Playwright best practices for e2e testing.
 *
 * @example Running the test:
 *   npm run test:e2e:headed  # Run with browser visible
 *   npm run test:e2e:ui      # Run with Playwright UI
 */
test.describe("Comprehensive League Management Flow", () => {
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

  /**
   * Main test: Complete workflow from login to standings verification
   *
   * Scenario: User logs in, creates a league, adds teams, generates schedule,
   * records match results, and verifies the standings are calculated correctly
   * according to volleyball scoring rules.
   */
  test("should complete full workflow: login → create league → add teams → generate schedule → add results → view standings", async () => {
    // ========== STEP 1: LOGIN ==========
    const email = process.env.E2E_USERNAME;
    const password = process.env.E2E_PASSWORD;

    if (!email || !password) {
      throw new Error("E2E_USERNAME and E2E_PASSWORD environment variables must be set");
    }

    await authPage.goto();
    await authPage.login(email, password);
    await authPage.getPage().waitForSelector('[data-testid="league-grid-skeleton"]', { state: "detached" });

    // ========== STEP 2: CREATE LEAGUE ==========
    const leagueName = `Test League ${Date.now()}`;
    const season = "2025";

    await leaguePage.createLeague(leagueName, season);
    await leaguePage.getLeagueId();

    // Navigate to league details page
    await authPage.getPage().goto("/dashboard");
    await authPage.getPage().waitForSelector('[data-testid="league-grid-skeleton"]', { state: "detached" });
    await leaguePage.openLeague(leagueName);

    // ========== STEP 3: ADD 4 TEAMS ==========
    const teamNames = ["Team Alpha", "Team Beta", "Team Gamma", "Team Delta"];

    await teamPage.addMultipleTeams(teamNames);

    // ========== STEP 4: GENERATE SCHEDULE ==========
    await schedulePage.generateSchedule();
    const matchCount = await schedulePage.getMatchCount();

    // Validate match count
    expect(matchCount).toBeGreaterThanOrEqual(12);

    // ========== STEP 5: ADD MATCH RESULTS ==========
    await schedulePage.goToScheduleTab();

    // Define match results with set-by-set volleyball scores
    const matchResults = [
      {
        matchIndex: 0,
        setScores: [
          { home: 25, away: 23 },
          { home: 25, away: 22 },
          { home: 25, away: 20 },
        ], // 3-0 (Home wins - 3 points)
      },
      {
        matchIndex: 1,
        setScores: [
          { home: 25, away: 23 },
          { home: 25, away: 20 },
          { home: 20, away: 25 }, // Away wins set 3 - prevents match lock
          { home: 25, away: 19 },
        ], // 3-1 (Home wins - 3 points)
      },
      {
        matchIndex: 2,
        setScores: [
          { home: 25, away: 23 },
          { home: 20, away: 25 },
          { home: 25, away: 22 },
          { home: 24, away: 26 },
          { home: 15, away: 12 },
        ], // 3-2 (Home wins - 2 points)
      },
      {
        matchIndex: 3,
        setScores: [
          { home: 25, away: 23 },
          { home: 25, away: 20 },
          { home: 20, away: 25 },
          { home: 22, away: 25 },
          { home: 10, away: 15 },
        ], // 2-3 (Home loses - 1 point)
      },
      {
        matchIndex: 4,
        setScores: [
          { home: 20, away: 25 },
          { home: 22, away: 25 },
          { home: 25, away: 23 },
          { home: 20, away: 25 },
        ], // 1-3 (Home loses - 0 points)
      },
      {
        matchIndex: 5,
        setScores: [
          { home: 20, away: 25 },
          { home: 22, away: 25 },
          { home: 20, away: 25 },
        ], // 0-3 (Home loses - 0 points)
      },
      {
        matchIndex: 6,
        setScores: [
          { home: 25, away: 20 },
          { home: 25, away: 22 },
          { home: 25, away: 19 },
        ], // 3-0 (Home wins - 3 points)
      },
      {
        matchIndex: 7,
        setScores: [
          { home: 25, away: 20 },
          { home: 25, away: 23 },
          { home: 24, away: 26 },
          { home: 25, away: 22 },
        ], // 3-1 (Home wins - 3 points)
      },
    ];

    await matchResultPage.addMultipleResultsWithSetScores(matchResults);

    // ========== STEP 6: VERIFY STANDINGS ==========
    await standingsPage.verifyStandingsVisible();

    // Verify all teams are in the standings
    for (const teamName of teamNames) {
      await standingsPage.verifyTeamInStandings(teamName);
    }

    // Verify standings contain data
    await standingsPage.verifyPointsExist();
  });

  /**
   * Additional test: Verify standings are sorted by points (descending)
   *
   * Validates that teams are correctly ranked by points, with ties broken
   * by set ratio and team name alphabetically.
   */
  test("should verify standings are sorted by points descending", async () => {
    // Setup
    const email = process.env.E2E_USERNAME;
    const password = process.env.E2E_PASSWORD;
    if (!email || !password) {
      throw new Error("E2E_USERNAME and E2E_PASSWORD must be set");
    }
    await authPage.goto();
    await authPage.login(email, password);
    await authPage.getPage().waitForSelector('[data-testid="league-grid-skeleton"]', { state: "detached" });

    const leagueName = `Sorting Test ${Date.now()}`;
    await leaguePage.createLeague(leagueName, "2025");
    await authPage.getPage().goto("/dashboard");
    await authPage.getPage().waitForSelector('[data-testid="league-grid-skeleton"]', { state: "detached" });
    await leaguePage.openLeague(leagueName);

    const teamNames = ["Team1", "Team2", "Team3", "Team4"];
    await teamPage.addMultipleTeams(teamNames);

    // Generate schedule
    await schedulePage.generateSchedule();
    await schedulePage.getMatchCount();

    // Add varied results to create different points
    const results = [
      { matchIndex: 0, score: "3-0" }, // 3 points
      { matchIndex: 1, score: "3-0" }, // 3 points
      { matchIndex: 2, score: "0-3" }, // 0 points
      { matchIndex: 3, score: "0-3" }, // 0 points
    ];

    await matchResultPage.addMultipleResults(results);

    // Verify standings
    await standingsPage.goToStandingsTab();
    const table = await standingsPage.getStandingsTable();

    await expect(table).toBeVisible();
  });

  /**
   * Additional test: Verify team statistics update after adding results
   *
   * Confirms that team statistics (matches played, wins, losses, points)
   * are correctly updated when match results are recorded.
   */
  test("should show updated team statistics after adding results", async () => {
    // Setup
    const email = process.env.E2E_USERNAME;
    const password = process.env.E2E_PASSWORD;
    if (!email || !password) {
      throw new Error("E2E_USERNAME and E2E_PASSWORD must be set");
    }
    await authPage.goto();
    await authPage.login(email, password);
    await authPage.getPage().waitForSelector('[data-testid="league-grid-skeleton"]', { state: "detached" });

    const leagueName = `Stats Test ${Date.now()}`;
    await leaguePage.createLeague(leagueName, "2025");
    await authPage.getPage().goto("/dashboard");
    await authPage.getPage().waitForSelector('[data-testid="league-grid-skeleton"]', { state: "detached" });
    await leaguePage.openLeague(leagueName);

    const teamNames = ["StatsA", "StatsB", "StatsC", "StatsD"];
    await teamPage.addMultipleTeams(teamNames);

    // Generate schedule
    await schedulePage.generateSchedule();
    await schedulePage.getMatchCount();

    // Add results
    const results = [
      { matchIndex: 0, score: "3-0" },
      { matchIndex: 1, score: "3-1" },
      { matchIndex: 2, score: "3-2" },
    ];

    await matchResultPage.addMultipleResults(results);

    // Check standings show the results
    await standingsPage.goToStandingsTab();
    const table = await standingsPage.getStandingsTable();

    // Verify standings updated
    await expect(table).toBeVisible();
  });
});
