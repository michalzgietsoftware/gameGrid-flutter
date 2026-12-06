import { test as teardown, expect } from "@playwright/test";
import path from "path";
import fs from "fs";
import { fileURLToPath } from "url";

const __dirname = path.dirname(fileURLToPath(import.meta.url));
const cleanupDataFile = path.join(__dirname, "../playwright/.cleanup/test-data.json");

/**
 * Global teardown that runs after all tests
 *
 * This teardown:
 * 1. Reads league IDs tracked during test execution from playwright/.cleanup/test-data.json
 * 2. Authenticates using stored auth state from auth setup
 * 3. Calls DELETE /api/leagues/{league_id} for each tracked league
 * 4. Cleans up the tracking file
 *
 * Uses project dependencies pattern (Playwright recommended approach)
 */
teardown("cleanup database", async ({ page }) => {
  // Step 1: Check if cleanup file exists
  if (!fs.existsSync(cleanupDataFile)) {
    return;
  }

  try {
    // Step 2: Read tracked league IDs
    const fileContent = fs.readFileSync(cleanupDataFile, "utf-8");
    const testData = JSON.parse(fileContent) as { leagueIds: string[] };
    const leagueIds = testData.leagueIds || [];

    if (leagueIds.length === 0) {
      fs.unlinkSync(cleanupDataFile);
      return;
    }

    // Step 3: Authenticate and prepare for API calls
    const authFile = path.join(__dirname, "../playwright/.auth/user.json");
    if (!fs.existsSync(authFile)) {
      throw new Error("Auth state not found - teardown cannot proceed safely");
    }

    // Load auth cookies into page
    const authState = JSON.parse(fs.readFileSync(authFile, "utf-8"));
    await page.context().addCookies(authState.cookies);
    await page.context().addInitScript(({ state }) => {
      localStorage.setItem("auth.0.json", JSON.stringify(state));
    }, authState);

    await page.goto("/dashboard");
    await expect(page.locator("h1"))
      .toContainText("Dashboard", { timeout: 10000 })
      .catch(() => {
        // Continue even if dashboard load fails
      });

    // Step 4: Delete each league via API
    for (const leagueId of leagueIds) {
      try {
        await page.request.delete(`/api/leagues/${leagueId}`, {
          headers: {
            "Content-Type": "application/json",
            Accept: "application/json",
            "Accept-Language": "en-US,en;q=0.9",
            "Sec-Fetch-Dest": "empty",
            "Sec-Fetch-Mode": "cors",
            "Sec-Fetch-Site": "same-origin",
          },
        });
      } catch {
        // Continue to next league on error
      }
      await page.waitForTimeout(100);
    }

    // Step 5: Clear the tracking file
    try {
      fs.writeFileSync(cleanupDataFile, JSON.stringify({ leagueIds: [] }, null, 2));
    } catch {
      // Do nothing if clearing fails
    }
  } catch {
    // Do nothing if teardown fails
  }
});
