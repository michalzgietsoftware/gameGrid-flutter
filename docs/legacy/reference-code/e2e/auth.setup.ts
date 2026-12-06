import { test as setup, expect } from "@playwright/test";
import path from "path";
import { fileURLToPath } from "url";

const __dirname = path.dirname(fileURLToPath(import.meta.url));
const authFile = path.join(__dirname, "../playwright/.auth/user.json");

/**
 * Global setup that runs once before all tests.
 * Authenticates a test user and saves the auth state for reuse.
 */
setup("authenticate", async ({ page }) => {
  const username = process.env.E2E_USERNAME;
  const password = process.env.E2E_PASSWORD;

  if (!username || !password) {
    throw new Error("E2E_USERNAME and E2E_PASSWORD must be set in your .env.test file");
  }

  // Navigate to login page
  await page.goto("/login");

  // Fill in the login form using data-testid selectors for consistency
  await page.fill('input[data-testid="email-input"]', username);
  await page.fill('input[data-testid="password-input"]', password);

  // Click the login button
  await page.click('button[type="submit"]');

  // Wait for navigation to dashboard
  await page.waitForURL("/dashboard");

  // Verify we're logged in by checking for dashboard content
  await expect(page.locator("h1")).toContainText("Dashboard");

  // Save signed-in state to 'authFile'
  await page.context().storageState({ path: authFile });
});
