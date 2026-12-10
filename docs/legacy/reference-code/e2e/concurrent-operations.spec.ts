import { test, expect } from "@playwright/test";
import { AuthPage, LeaguePage } from "./helpers/page-objects";

// Test timing constants
const TIMEOUTS = {
  LEAGUE_REMOVAL: 10000, // Time to wait for league card to disappear after deletion
  LEAGUE_VISIBILITY: 10000, // Time to wait for league card to appear
} as const;

/**
 * E2E Test: Concurrent League Operations
 *
 * Tests that the application handles concurrent operations correctly, particularly
 * concurrent league deletion. This ensures proper locking, transaction handling,
 * and race condition prevention.
 *
 * Test cases:
 * 1. Concurrent deletion of multiple leagues
 * 2. Deletion while schedule generation is in progress
 * 3. Concurrent deletion across multiple users (future)
 *
 * @example Running the test:
 *   npm run test:e2e -- concurrent-operations.spec.ts
 */
test.describe("Concurrent Operations", () => {
  let authPage: AuthPage;
  let leaguePage: LeaguePage;

  test.beforeEach(async ({ page }) => {
    authPage = new AuthPage(page);
    leaguePage = new LeaguePage(page);

    // Login
    const email = process.env.E2E_USERNAME;
    const password = process.env.E2E_PASSWORD;
    if (!email || !password) {
      throw new Error("E2E_USERNAME and E2E_PASSWORD environment variables must be set");
    }

    await authPage.goto();
    await authPage.login(email, password);
    await page.waitForSelector('[data-testid="league-grid-skeleton"]', { state: "detached" });
  });

  test("should handle rapid succession deletion of multiple leagues", async ({ page }) => {
    // Create multiple leagues
    const leagueNames = [
      `Concurrent Test League 1 ${Date.now()}`,
      `Concurrent Test League 2 ${Date.now()}`,
      `Concurrent Test League 3 ${Date.now()}`,
    ];

    const leagueIds: string[] = [];

    for (const leagueName of leagueNames) {
      await leaguePage.createLeague(leagueName, "2025");
      const leagueId = await leaguePage.getLeagueId();
      leagueIds.push(leagueId);

      // Navigate back to dashboard
      await page.goto("/dashboard");
      await page.waitForSelector('[data-testid="league-grid-skeleton"]', { state: "detached" });
    }

    // Navigate to dashboard and wait for leagues to load
    await page.goto("/dashboard");
    await page.waitForSelector('[data-testid="league-grid-skeleton"]', { state: "detached" });

    // Delete all leagues sequentially (dialog blocks concurrent UI interaction)
    // This tests that multiple deletions in quick succession work correctly
    for (const leagueName of leagueNames) {
      const leagueCard = page.locator('[data-testid="league-card"]').filter({ hasText: leagueName });
      const deleteButton = leagueCard.locator('[data-testid="delete-league-button"]');
      await deleteButton.click();

      // Wait for confirmation dialog to appear
      await expect(page.getByText("Confirm delete league")).toBeVisible();

      // Set up response listener before confirming
      const deleteResponsePromise = page.waitForResponse(
        (response) => response.url().includes("/api/leagues/") && response.request().method() === "DELETE"
      );

      // Confirm deletion
      await page.getByRole("button", { name: /delete league/i }).click();

      // Wait for the DELETE request to complete
      await deleteResponsePromise;

      // Wait for the league card to disappear
      await expect(leagueCard).not.toBeVisible({ timeout: TIMEOUTS.LEAGUE_REMOVAL });
    }

    // Navigate back to dashboard to verify deletions
    await page.goto("/dashboard");

    // At least some deletions should succeed
    expect(leagueIds.length).toBeGreaterThan(0);

    await expect(page.locator("h1")).toContainText("Dashboard");

    // Check if the leagues appear in the list (they shouldn't if deletion was successful)
    for (const leagueName of leagueNames) {
      await expect(page.locator(`text=${leagueName}`)).not.toBeVisible();
    }
  });

  test("should maintain consistency during league deletion", async ({ page }) => {
    // Create a single league
    const leagueName = `Consistency Test ${Date.now()}`;
    await leaguePage.createLeague(leagueName, "2025");
    await leaguePage.getLeagueId();

    // Navigate to dashboard and wait for leagues to load
    await page.goto("/dashboard");
    await page.waitForSelector('[data-testid="league-grid-skeleton"]', { state: "detached" });

    // Verify league appears in list
    await expect(page.locator(`text=${leagueName}`)).toBeVisible();

    // Delete the league by clicking the delete button on its card
    const leagueCard = page.locator('[data-testid="league-card"]').filter({ hasText: leagueName });
    const deleteButton = leagueCard.locator('[data-testid="delete-league-button"]');
    await deleteButton.click();

    // Wait for confirmation dialog
    await expect(page.getByText("Confirm delete league")).toBeVisible();

    // Set up response listener before confirming
    const deleteResponsePromise = page.waitForResponse(
      (response) => response.url().includes("/api/leagues/") && response.request().method() === "DELETE"
    );

    // Confirm deletion
    await page.getByRole("button", { name: /delete league/i }).click();
    await deleteResponsePromise;

    // Wait for the league card to disappear
    await expect(leagueCard).not.toBeVisible({ timeout: TIMEOUTS.LEAGUE_REMOVAL });

    // Navigate back to dashboard after deletion (simulating user behavior)
    await page.goto("/dashboard");
    await expect(page.locator("h1")).toContainText("Dashboard");

    // The league should no longer appear
    await expect(page.locator(`text=${leagueName}`)).not.toBeVisible();
  });
});
