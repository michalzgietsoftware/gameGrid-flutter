import type { Page } from "@playwright/test";
import { expect } from "@playwright/test";
import type { Locator } from "@playwright/test";
import { trackLeagueForCleanup } from "./database";
import { DEFAULT_TIMEOUT, DIALOG_TIMEOUT, SCHEDULE_GENERATION_TIMEOUT } from "./constants";

/**
 * Page Object Model for authentication
 */
export class AuthPage {
  constructor(private page: Page) {}

  async goto() {
    await this.page.goto("/login");
  }

  async login(email: string, password: string) {
    await this.page.fill('input[data-testid="email-input"]', email);
    await this.page.fill('input[data-testid="password-input"]', password);
    await this.page.click('button[type="submit"]');
    await this.page.waitForURL("/dashboard");
    await expect(this.page.locator("h1")).toContainText("Dashboard");
  }

  getPage(): Page {
    return this.page;
  }
}

/**
 * Page Object Model for league management
 */
export class LeaguePage {
  constructor(private page: Page) {}

  /**
   * Wait for an element with retry logic and helpful error messages
   *
   * @param locator - The element locator
   * @param options - Wait options
   * @throws Error with helpful message if element not found
   */
  private async waitForElementWithRetry(locator: Locator, options?: { timeout?: number }): Promise<void> {
    const timeout = options?.timeout || DEFAULT_TIMEOUT;
    try {
      await expect(locator).toBeVisible({ timeout });
    } catch {
      const message = `Element not found after ${timeout}ms. Locator: ${locator}`;
      // eslint-disable-next-line no-console
      console.error(`⚠️  ${message}`);
      throw new Error(message);
    }
  }

  async createLeague(name: string, season: string) {
    // Navigate to dashboard first
    await this.page.goto("/dashboard");

    // Look for "Create New League" button - could be Button or text-based
    const createButton = this.page
      .locator("button")
      .filter({ hasText: /Create.*League/i })
      .first();

    try {
      await this.waitForElementWithRetry(createButton);
    } catch (error) {
      // eslint-disable-next-line no-console
      console.error("❌ Create League button not found on dashboard");
      throw error;
    }

    await createButton.click();

    // Wait for dialog to appear
    await expect(this.page.locator("[role='dialog']")).toBeVisible({ timeout: DIALOG_TIMEOUT });

    // Fill in form using data-testid selectors (from CreateLeagueDialog component)
    await this.page.fill('input[data-testid="league-name-input"]', name);
    await this.page.fill('input[data-testid="season-name-input"]', season);

    // The start date is now pre-filled by the component, so no UI interaction is needed.
    // We can add a quick check to ensure the default date has been set.
    const startDateButton = this.page.locator('button[data-testid="start-date-button"]');
    await expect(startDateButton).not.toContainText("Pick a date", { timeout: DEFAULT_TIMEOUT });

    // Submit - use specific data-testid selector for this dialog's submit button
    const submitButton = this.page.locator('button[data-testid="create-league-submit"]');

    // ✅ Intercept the API response to get league ID
    // This avoids race conditions and timeouts since component doesn't auto-navigate
    let leagueId: string | null = null;

    // Listen for the POST /api/leagues response
    // Use more specific matching: exact endpoint match and only successful responses
    const responsePromise = this.page.waitForResponse(
      (response) =>
        response.url().endsWith("/api/leagues") && response.request().method() === "POST" && response.status() < 400
    );

    await submitButton.click();

    // Wait for the API response and extract league ID
    const response = await responsePromise;

    // Validate API response status before parsing
    if (!response.ok()) {
      // eslint-disable-next-line no-console
      console.error(`❌ API error: ${response.status()} ${response.statusText()}`);
      throw new Error(`League creation failed: HTTP ${response.status()} ${response.statusText()}`);
    }

    // Parse response and validate league ID exists
    const responseData = await response.json();
    leagueId = responseData.id;
    if (!leagueId) {
      throw new Error("API response missing league ID - creation may have failed");
    }
    // eslint-disable-next-line no-console
    console.log(`✅ League created via API, ID: ${leagueId}`);

    // Wait for dialog to close and league to appear in list
    await expect(this.page.locator("[role='dialog']")).not.toBeVisible({ timeout: DIALOG_TIMEOUT });
    await expect(this.page.locator(`text=${name}`)).toBeVisible({ timeout: DEFAULT_TIMEOUT });

    // ✅ Manually navigate to league page using API response ID
    // Component doesn't auto-navigate, so we do it ourselves
    // eslint-disable-next-line no-console
    console.log(`📍 Navigating to league: /leagues/${leagueId}`);
    await this.page.goto(`/leagues/${leagueId}`);

    // Wait for league details page to load
    await expect(this.page.locator("h1")).toContainText(name, { timeout: DEFAULT_TIMEOUT });

    // Track the league ID for cleanup
    if (leagueId) {
      await trackLeagueForCleanup(leagueId);
      // eslint-disable-next-line no-console
      console.log(`✅ Tracked league for cleanup: ${leagueId}`);
    }

    return name;
  }

  async openLeague(leagueName: string) {
    // Click on league name/link
    const leagueLink = this.page.locator(`text=${leagueName}`);

    try {
      await this.waitForElementWithRetry(leagueLink, { timeout: DEFAULT_TIMEOUT });
    } catch (error) {
      // eslint-disable-next-line no-console
      console.error(`❌ League "${leagueName}" not found in list`);
      throw error;
    }

    await leagueLink.click();

    // Wait for league details page to load
    await expect(this.page.locator("h1")).toContainText(leagueName);

    // Wait for tabs to appear (indicates page is ready)
    await expect(this.page.locator("button[id='teams-tab']")).toBeVisible({ timeout: DEFAULT_TIMEOUT });

    // Click on Teams tab to ensure we're on the right tab
    const teamsTab = this.page.locator("button[id='teams-tab']");
    await teamsTab.click();

    // Wait for Teams tab content to be visible
    await expect(this.page.locator("div[id='teams-panel']")).toBeVisible({ timeout: DEFAULT_TIMEOUT });

    // Wait for "Add Team" button to appear
    await expect(this.page.locator('button[data-testid="add-team-button"]')).toBeVisible({
      timeout: DEFAULT_TIMEOUT,
    });

    // Track the league ID for cleanup
    // eslint-disable-next-line no-console
    console.log(`📍 League opened, tracking ID for cleanup...`);
    const leagueId = await this.getLeagueId();
    await trackLeagueForCleanup(leagueId);
    // eslint-disable-next-line no-console
    console.log(`✅ Tracked league for cleanup: ${leagueId}`);
  }

  async getLeagueId(): Promise<string> {
    const url = this.page.url();
    const leagueId = url.split("/leagues/")[1];

    if (!leagueId || leagueId === "dashboard") {
      throw new Error("Could not extract league ID from URL: " + url);
    }

    return leagueId;
  }
}

/**
 * Page Object Model for team management
 */
export class TeamPage {
  constructor(private page: Page) {}

  async addTeam(name: string) {
    // Click "Dodaj drużynę" button (already waited in openLeague)
    const addTeamButton = this.page.locator('button[data-testid="add-team-button"]');
    await addTeamButton.click();

    // Wait for dialog
    await expect(this.page.locator("[role='dialog']")).toBeVisible({ timeout: DIALOG_TIMEOUT });

    // Fill team name using data-testid selector (from AddTeamDialog component)
    await this.page.fill('input[data-testid="team-name-input"]', name);

    // Submit dialog - use specific data-testid selector for this dialog's submit button
    const submitButton = this.page.locator('button[data-testid="add-team-submit"]');
    await submitButton.click();

    // Wait for dialog to close and team to appear using specific data-testid
    await expect(this.page.locator("[role='dialog']")).not.toBeVisible({ timeout: DIALOG_TIMEOUT });
    await expect(this.page.locator('[data-testid="team-name"]', { hasText: name })).toBeVisible({
      timeout: DEFAULT_TIMEOUT,
    });
  }

  async addMultipleTeams(teamNames: string[]) {
    for (const name of teamNames) {
      await this.addTeam(name);
      // Wait for the team to appear in the list before proceeding using specific data-testid
      await expect(this.page.locator('[data-testid="team-name"]', { hasText: name })).toBeVisible({
        timeout: DEFAULT_TIMEOUT,
      });
    }
  }
}

/**
 * Page Object Model for schedule management
 */
export class SchedulePage {
  constructor(private page: Page) {}

  async generateSchedule() {
    // Click "Generuj terminarz" button
    const generateButton = this.page.locator('button[data-testid="generate-schedule-button"]');
    await expect(generateButton).toBeVisible({ timeout: SCHEDULE_GENERATION_TIMEOUT });
    await generateButton.click();

    // Wait for success message or confirmation
    // The message appears when schedule is generated successfully
    await expect(
      this.page
        .locator("div")
        .filter({ hasText: /Terminarz wygenerowany|Schedule generated|meczów/ })
        .first()
    ).toBeVisible({ timeout: SCHEDULE_GENERATION_TIMEOUT });
  }

  async goToScheduleTab() {
    const scheduleTab = this.page.locator('button[id="schedule-tab"]');
    await scheduleTab.click();
    await expect(this.page.locator('div[id="schedule-panel"]')).toBeVisible();
  }

  async getMatches() {
    await this.goToScheduleTab();
    const matchRows = this.page.locator('[data-testid="match-row"]');
    // Wait for at least one match to load (means skeleton is gone and data is loaded)
    await expect(matchRows.first()).toBeVisible({ timeout: SCHEDULE_GENERATION_TIMEOUT });
    return matchRows;
  }

  async getMatchCount(): Promise<number> {
    const matches = await this.getMatches();
    return matches.count();
  }
}

/**
 * Page Object Model for match results
 */
export class MatchResultPage {
  constructor(private page: Page) {}

  /**
   * Convert simple match score format (e.g., "3-0") to set scores
   * @param score Simple score format like "3-0", "3-1", "3-2", "2-3", "1-3", "0-3"
   * @returns Array of set scores with home and away scores
   */
  private convertScoreToSetScores(score: string): { home: number; away: number }[] {
    const setScoresMap: Record<string, { home: number; away: number }[]> = {
      "3-0": [
        { home: 25, away: 23 },
        { home: 25, away: 22 },
        { home: 25, away: 20 },
      ],
      "3-1": [
        { home: 25, away: 23 },
        { home: 25, away: 20 },
        { home: 20, away: 25 }, // Away wins set 3 - prevents match lock
        { home: 25, away: 19 },
      ],
      "3-2": [
        { home: 25, away: 23 },
        { home: 20, away: 25 },
        { home: 25, away: 22 },
        { home: 24, away: 26 },
        { home: 15, away: 12 },
      ],
      "2-3": [
        { home: 25, away: 23 },
        { home: 25, away: 20 },
        { home: 20, away: 25 },
        { home: 22, away: 25 },
        { home: 10, away: 15 },
      ],
      "1-3": [
        { home: 20, away: 25 },
        { home: 22, away: 25 },
        { home: 25, away: 23 },
        { home: 20, away: 25 },
      ],
      "0-3": [
        { home: 20, away: 25 },
        { home: 22, away: 25 },
        { home: 20, away: 25 },
      ],
    };

    const setScores = setScoresMap[score];
    if (!setScores) {
      throw new Error(`Unknown score format: ${score}. Expected one of: 3-0, 3-1, 3-2, 2-3, 1-3, 0-3`);
    }

    return setScores;
  }

  async addResult(matchIndex: number, score: string) {
    // Convert simple score format to set scores and use the set-by-set method
    const setScores = this.convertScoreToSetScores(score);
    await this.addResultWithSetScores(matchIndex, setScores);
  }

  async addMultipleResults(results: { matchIndex: number; score: string }[]) {
    for (const result of results) {
      await this.addResult(result.matchIndex, result.score);
      // Wait for the result to be reflected in the UI before proceeding
      const matchRow = this.page.locator('[data-testid="match-row"]').nth(result.matchIndex);
      // Convert score from hyphen format (3-0) to colon format (3:0) as displayed in UI
      const displayScore = result.score.replace("-", ":");
      await expect(matchRow).toContainText(displayScore, { timeout: DEFAULT_TIMEOUT });
    }
  }

  /**
   * Add a match result with set-by-set scoring
   * @param matchIndex Index of the match row to click
   * @param setScores Array of set scores, e.g., [{home: 25, away: 23}, {home: 25, away: 22}, ...]
   */
  async addResultWithSetScores(matchIndex: number, setScores: { home: number; away: number }[]) {
    // Validate we have 3-5 sets
    if (setScores.length < 3 || setScores.length > 5) {
      throw new Error(`Expected 3-5 sets, got ${setScores.length}`);
    }

    // Get all match rows
    const matchRows = this.page.locator('[data-testid="match-row"]');

    // Wait for at least one match to load (means skeleton is gone and data is loaded)
    await expect(matchRows.first()).toBeVisible({ timeout: SCHEDULE_GENERATION_TIMEOUT });

    // Ensure we have enough matches
    const totalMatches = await matchRows.count();
    if (matchIndex >= totalMatches) {
      throw new Error(`Match index ${matchIndex} out of range. Total matches: ${totalMatches}`);
    }

    // Get specific match row and click it
    const matchRow = matchRows.nth(matchIndex);
    await matchRow.click();

    // Wait for dialog to appear
    await expect(this.page.locator("[role='dialog']")).toBeVisible({ timeout: DIALOG_TIMEOUT });

    // Note: Component is now fully set-by-set scoring (no dropdown or extended view toggle)
    // Fill in set scores directly
    for (let i = 0; i < setScores.length; i++) {
      const homeInput = this.page.locator(`input[aria-label*="Set ${i + 1} home"]`);
      const awayInput = this.page.locator(`input[aria-label*="Set ${i + 1} away"]`);

      // Wait for inputs to be visible
      await expect(homeInput).toBeVisible({ timeout: DIALOG_TIMEOUT });
      await expect(awayInput).toBeVisible({ timeout: DIALOG_TIMEOUT });

      // If the input is already disabled, the match is over. Stop entering scores.
      if (await homeInput.isDisabled()) {
        break;
      }

      // Fill home score
      await homeInput.clear();
      await homeInput.fill(String(setScores[i].home));

      // Blur home input to trigger auto-fill logic
      await homeInput.blur();

      // Wait for React state to update after blur (auto-fill may occur)
      await this.page.waitForTimeout(150);

      // Check if away input was auto-filled with the correct value
      const awayValue = await awayInput.inputValue();
      const expectedAwayValue = String(setScores[i].away);

      // If away input has the correct value (from auto-fill), skip filling it
      if (awayValue === expectedAwayValue) {
        // Auto-fill already set the correct value, continue to next set
        continue;
      }

      // If away input is disabled but has wrong value, the match ended unexpectedly
      if (await awayInput.isDisabled()) {
        // Match ended - stop entering scores
        break;
      }

      // Away input is enabled and needs to be filled
      await awayInput.clear();
      await awayInput.fill(expectedAwayValue);
      await awayInput.blur();

      // Wait for validation to complete
      await this.page.waitForTimeout(150);
    }

    // Submit - use specific data-testid selector for submit button
    const submitButton = this.page.locator('button[data-testid="add-result-submit"]');
    await submitButton.click();

    // Wait for dialog to close
    await expect(this.page.locator("[role='dialog']")).not.toBeVisible({ timeout: DIALOG_TIMEOUT });
  }

  /**
   * Verify that a match displays set scores
   * @param matchIndex Index of the match row
   * @param expectedSetScoreString Expected set score string, e.g., "3:1 (25:23, 25:22, 24:26, 25:20)"
   */
  async verifySetScoresDisplayed(matchIndex: number, expectedSetScoreString: string) {
    const matchRow = this.page.locator('[data-testid="match-row"]').nth(matchIndex);
    await expect(matchRow).toContainText(expectedSetScoreString, { timeout: DEFAULT_TIMEOUT });
  }

  /**
   * Add multiple results with set-by-set scoring
   * @param results Array of results with match index and set scores
   */
  async addMultipleResultsWithSetScores(
    results: { matchIndex: number; setScores: { home: number; away: number }[] }[]
  ) {
    for (const result of results) {
      await this.addResultWithSetScores(result.matchIndex, result.setScores);

      // Calculate expected display score (count wins)
      let homeWins = 0;
      let awayWins = 0;
      for (const set of result.setScores) {
        if (set.home > set.away) {
          homeWins++;
        } else {
          awayWins++;
        }
      }

      // Verify the match shows the result
      const matchRow = this.page.locator('[data-testid="match-row"]').nth(result.matchIndex);
      await expect(matchRow).toContainText(`${homeWins}:${awayWins}`, { timeout: DEFAULT_TIMEOUT });
    }
  }
}

/**
 * Page Object Model for standings
 */
export class StandingsPage {
  constructor(private page: Page) {}

  async goToStandingsTab() {
    const standingsTab = this.page.locator('button[id="standings-tab"]');
    await standingsTab.click();
    await expect(this.page.locator('div[id="standings-panel"]')).toBeVisible();
  }

  async getStandingsTable() {
    await this.goToStandingsTab();
    return this.page.locator("table").first();
  }

  async getTeamStandings(teamName: string) {
    const table = await this.getStandingsTable();
    const row = table.locator(`tr:has-text("${teamName}")`);

    // Table column indices (0-based):
    // 0: Rank, 1: Team Name, 2: Matches Played, 3: W-L Record, 4: Set Ratio, 5: Points
    return {
      teamName: await row.locator("td").nth(1).textContent(), // Column 1: Team Name
      points: await row.locator("td").nth(5).textContent(), // Column 5: Points
      matchesPlayed: await row.locator("td").nth(2).textContent(), // Column 2: Matches Played
    };
  }

  async verifyStandingsVisible() {
    const table = await this.getStandingsTable();
    await expect(table).toBeVisible();
  }

  async verifyTeamInStandings(teamName: string) {
    const table = await this.getStandingsTable();
    await expect(table.locator(`text=${teamName}`)).toBeVisible();
  }

  async verifyPointsExist() {
    const table = await this.getStandingsTable();
    const rows = table.locator("tbody tr");
    await expect(rows).not.toHaveCount(0);
  }
}
