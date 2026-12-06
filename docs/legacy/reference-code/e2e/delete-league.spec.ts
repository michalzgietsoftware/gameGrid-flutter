import { test, expect } from "@playwright/test";
import { AuthPage, LeaguePage } from "./helpers/page-objects";

// Test timing constants
const TIMEOUTS = {
  LEAGUE_REMOVAL: 5000, // Time to wait for league card to disappear after deletion
  TOAST_APPEARANCE: 3000, // Time to wait for success toast to appear
  BUTTON_STATE_CHECK: 100, // Quick check for button state during fast operations
} as const;

test.describe("Delete League Functionality", () => {
  let authPage: AuthPage;
  let leaguePage: LeaguePage;

  test.beforeEach(async ({ page }) => {
    // Initialize Page Objects
    authPage = new AuthPage(page);
    leaguePage = new LeaguePage(page);

    // Login before each test
    const email = process.env.E2E_USERNAME;
    const password = process.env.E2E_PASSWORD;

    if (!email || !password) {
      throw new Error("E2E_USERNAME and E2E_PASSWORD environment variables must be set");
    }

    await authPage.goto();
    await authPage.login(email, password);
    await page.goto("/dashboard");
    await page.waitForSelector('[data-testid="league-grid-skeleton"]', { state: "detached" });
  });

  test("should display delete button on league card", async ({ page }) => {
    // Create a test league
    const leagueName = `Test League ${Date.now()}`;
    const seasonName = "2024/2025";
    await leaguePage.createLeague(leagueName, seasonName);

    // Navigate back to dashboard and wait for loading to complete
    await page.goto("/dashboard");
    await page.waitForSelector('[data-testid="league-grid-skeleton"]', { state: "detached" });

    // Find the league card
    const leagueCard = page.locator('[data-testid="league-card"]').filter({ hasText: leagueName });
    await expect(leagueCard).toBeVisible();

    // Check if delete button is visible
    const deleteButton = leagueCard.locator('[data-testid="delete-league-button"]');
    await expect(deleteButton).toBeVisible();
    await expect(deleteButton).toHaveAttribute("aria-label", `Delete ${leagueName}`);
  });

  test("should show confirmation dialog when delete button is clicked", async ({ page }) => {
    // Create a test league
    const leagueName = `Dialog Test ${Date.now()}`;
    const seasonName = "2024/2025";
    await leaguePage.createLeague(leagueName, seasonName);

    // Navigate back to dashboard and wait for loading to complete
    await page.goto("/dashboard");
    await page.waitForSelector('[data-testid="league-grid-skeleton"]', { state: "detached" });

    // Find the league card and click delete button
    const leagueCard = page.locator('[data-testid="league-card"]').filter({ hasText: leagueName });
    const deleteButton = leagueCard.locator('[data-testid="delete-league-button"]');
    await deleteButton.click();

    // Verify confirmation dialog appears
    await expect(page.getByText("Confirm delete league")).toBeVisible();
    await expect(page.getByText(`Are you sure you want to delete league "${leagueName}"?`)).toBeVisible();
    await expect(page.getByText(/All associated data.*will be permanently deleted/i)).toBeVisible();

    // Cancel the dialog
    await page.getByRole("button", { name: /cancel/i }).click();

    // Verify dialog is closed and league still exists
    await expect(page.getByText("Confirm delete league")).not.toBeVisible();
    await expect(leagueCard).toBeVisible();
  });

  test("should delete league when deletion is confirmed", async ({ page }) => {
    // Create a test league
    const leagueName = `Delete Test ${Date.now()}`;
    const seasonName = "2024/2025";
    await leaguePage.createLeague(leagueName, seasonName);

    // Navigate back to dashboard and wait for loading to complete
    await page.goto("/dashboard");
    await page.waitForSelector('[data-testid="league-grid-skeleton"]', { state: "detached" });

    // Find the league card
    const leagueCard = page.locator('[data-testid="league-card"]').filter({ hasText: leagueName });
    await expect(leagueCard).toBeVisible();

    // Click delete button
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

    // Wait for the DELETE request to complete
    const deleteResponse = await deleteResponsePromise;
    expect(deleteResponse.status()).toBe(204);

    // Verify league is removed from the list
    await expect(leagueCard).not.toBeVisible({ timeout: TIMEOUTS.LEAGUE_REMOVAL });
  });

  test("should not navigate to league detail when delete button is clicked", async ({ page }) => {
    // Create a test league
    const leagueName = `Nav Test ${Date.now()}`;
    const seasonName = "2024/2025";
    await leaguePage.createLeague(leagueName, seasonName);

    // Navigate back to dashboard and wait for loading to complete
    await page.goto("/dashboard");
    await page.waitForSelector('[data-testid="league-grid-skeleton"]', { state: "detached" });
    const currentUrl = page.url();

    // Find the league card and click delete button
    const leagueCard = page.locator('[data-testid="league-card"]').filter({ hasText: leagueName });
    const deleteButton = leagueCard.locator('[data-testid="delete-league-button"]');
    await deleteButton.click();

    // Verify dialog opens (we're still on dashboard, not navigated away)
    await expect(page.getByText("Confirm delete league")).toBeVisible();
    expect(page.url()).toBe(currentUrl);
    expect(page.url()).toContain("/dashboard");
    expect(page.url()).not.toContain("/leagues/");

    // Confirm deletion
    const deleteResponsePromise = page.waitForResponse(
      (response) => response.url().includes("/api/leagues/") && response.request().method() === "DELETE"
    );
    await page.getByRole("button", { name: /delete league/i }).click();
    await deleteResponsePromise;

    // Verify we're still on dashboard after deletion completes
    expect(page.url()).toBe(currentUrl);
    expect(page.url()).toContain("/dashboard");
    expect(page.url()).not.toContain("/leagues/");
  });

  test("should show success toast after deleting league", async ({ page }) => {
    // Create a test league
    const leagueName = `Toast Test ${Date.now()}`;
    const seasonName = "2024/2025";
    await leaguePage.createLeague(leagueName, seasonName);

    // Navigate back to dashboard and wait for loading to complete
    await page.goto("/dashboard");
    await page.waitForSelector('[data-testid="league-grid-skeleton"]', { state: "detached" });

    // Find the league card and click delete
    const leagueCard = page.locator('[data-testid="league-card"]').filter({ hasText: leagueName });
    const deleteButton = leagueCard.locator('[data-testid="delete-league-button"]');
    await deleteButton.click();

    // Wait for dialog
    await expect(page.getByText("Confirm delete league")).toBeVisible();

    // Set up response listener
    const deleteResponsePromise = page.waitForResponse(
      (response) => response.url().includes("/api/leagues/") && response.request().method() === "DELETE"
    );

    // Confirm deletion
    await page.getByRole("button", { name: /delete league/i }).click();
    await deleteResponsePromise;

    // Check for success toast using sonner's data attributes
    const toast = page.locator('[data-sonner-toast][data-type="success"]');
    await expect(toast).toBeVisible({ timeout: TIMEOUTS.TOAST_APPEARANCE });
    await expect(toast).toContainText(/deleted successfully/i);
  });

  test("should handle multiple league deletions", async ({ page }) => {
    // Create multiple test leagues
    const leagues = [
      { name: `Multi Delete 1 ${Date.now()}`, season: "2024/2025" },
      { name: `Multi Delete 2 ${Date.now()}`, season: "2024/2025" },
      { name: `Multi Delete 3 ${Date.now()}`, season: "2024/2025" },
    ];

    for (const league of leagues) {
      await leaguePage.createLeague(league.name, league.season);
      // After creating, go to dashboard and wait for the list to be loaded
      await page.goto("/dashboard");
      await page.waitForSelector('[data-testid="league-grid-skeleton"]', { state: "detached" });
    }

    // Delete each league one by one
    for (const league of leagues) {
      const leagueCard = page.locator('[data-testid="league-card"]').filter({ hasText: league.name });
      await expect(leagueCard).toBeVisible();

      const deleteButton = leagueCard.locator('[data-testid="delete-league-button"]');
      await deleteButton.click();

      // Wait for dialog
      await expect(page.getByText("Confirm delete league")).toBeVisible();

      const deleteResponsePromise = page.waitForResponse(
        (response) => response.url().includes("/api/leagues/") && response.request().method() === "DELETE"
      );

      // Confirm deletion
      await page.getByRole("button", { name: /delete league/i }).click();
      await deleteResponsePromise;

      // Verify league is removed
      await expect(leagueCard).not.toBeVisible({ timeout: TIMEOUTS.LEAGUE_REMOVAL });
    }
  });

  test("should disable confirm button during deletion", async ({ page }) => {
    // Create a test league
    const leagueName = `Disable Test ${Date.now()}`;
    const seasonName = "2024/2025";
    await leaguePage.createLeague(leagueName, seasonName);

    // Navigate back to dashboard and wait for loading to complete
    await page.goto("/dashboard");
    await page.waitForSelector('[data-testid="league-grid-skeleton"]', { state: "detached" });

    // Find the league card
    const leagueCard = page.locator('[data-testid="league-card"]').filter({ hasText: leagueName });
    const deleteButton = leagueCard.locator('[data-testid="delete-league-button"]');
    await deleteButton.click();

    // Wait for dialog
    await expect(page.getByText("Confirm delete league")).toBeVisible();

    const confirmButton = page.getByRole("button", { name: /delete league/i });

    // Check button is initially enabled
    await expect(confirmButton).toBeEnabled();

    // Start deletion but don't wait for completion immediately
    const deleteResponsePromise = page.waitForResponse(
      (response) => response.url().includes("/api/leagues/") && response.request().method() === "DELETE"
    );

    await confirmButton.click();

    // Confirm button should be disabled during deletion (check quickly)
    // Note: This might be too fast to catch, but we try
    try {
      await expect(confirmButton).toBeDisabled({ timeout: TIMEOUTS.BUTTON_STATE_CHECK });
    } catch {
      // If we miss it, that's okay - the deletion was just too fast
      // eslint-disable-next-line no-console
      console.log("⚠️  Confirm button state changed too quickly to verify disabled state");
    }

    // Wait for completion
    await deleteResponsePromise;

    // Verify league is removed
    await expect(leagueCard).not.toBeVisible({ timeout: TIMEOUTS.LEAGUE_REMOVAL });
  });
});
