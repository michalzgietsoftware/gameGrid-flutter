import { test, expect } from "@playwright/test";

/**
 * E2E Test: Change Password Flow
 *
 * Tests the complete password change workflow:
 * 1. Login with original password
 * 2. Navigate to profile page
 * 3. Fill out change password form
 * 4. Verify user is logged out after password change
 * 5. Verify old password no longer works
 * 6. Login with new password
 * 7. Change password back to original (cleanup)
 */
const originalPassword = process.env.E2E_PASSWORD;
const newPassword = "NewTestPassword123!";
const email = process.env.E2E_USERNAME;

if (!email || !originalPassword) {
  throw new Error("E2E_USERNAME and E2E_PASSWORD must be set");
}

test.describe("Change Password Flow - Authenticated", () => {
  // Use authenticated state from auth.setup.ts
  test.use({ storageState: "playwright/.auth/user.json" });

  test("should successfully change password and require re-login", async ({ page }) => {
    // Step 1: Already authenticated (from auth.setup.ts), navigate to profile
    await page.goto("/profile");
    await expect(page.locator("h1")).toContainText("Profile");

    // Step 2: Navigate to Change Password tab (sidebar button)
    await page.click('aside button:has-text("Change Password")');
    await expect(page.locator("h1")).toContainText("Change Password");

    // Step 3: Fill out change password form
    await page.fill('input[id="old-password"]', originalPassword);
    await page.fill('input[id="new-password"]', newPassword);
    await page.fill('input[id="confirm-password"]', newPassword);

    // Step 4: Submit form
    await page.click('button[type="submit"]:has-text("Change password")');

    // Step 5: Wait for success toast and redirect to login
    await page.waitForURL("/login", { timeout: 10000 });
    await expect(page).toHaveURL("/login");

    // Step 6: SECURITY TEST - Verify old password NO LONGER WORKS (should fail login)
    await page.fill('input[data-testid="email-input"]', email);
    await page.fill('input[data-testid="password-input"]', originalPassword); // Using OLD password intentionally
    await page.click('button[type="submit"]');

    // Should show error message (stay on login page) - OLD PASSWORD SHOULD NOT WORK
    // Wait for inline error message to appear (LoginForm uses inline error, not toast)
    const errorMessage = page.locator('.bg-destructive\\/10:has-text("Invalid email or password")');
    await expect(errorMessage).toBeVisible({ timeout: 5000 });
    await expect(page).toHaveURL("/login"); // Still on login page = good!

    // Step 7: Login with new password (should succeed)
    await page.fill('input[data-testid="email-input"]', email);
    await page.fill('input[data-testid="password-input"]', newPassword);
    await page.click('button[type="submit"]');

    // Should redirect to dashboard
    await page.waitForURL("/dashboard", { timeout: 10000 });
    await expect(page).toHaveURL("/dashboard");

    // Step 8: Change password back to original (cleanup)
    await page.goto("/profile");
    await page.click('aside button:has-text("Change Password")');

    await page.fill('input[id="old-password"]', newPassword);
    await page.fill('input[id="new-password"]', originalPassword);
    await page.fill('input[id="confirm-password"]', originalPassword);

    await page.click('button[type="submit"]:has-text("Change password")');

    // Wait for redirect to login
    await page.waitForURL("/login", { timeout: 10000 });

    // Verify original password works again
    await page.fill('input[data-testid="email-input"]', email);
    await page.fill('input[data-testid="password-input"]', originalPassword);
    await page.click('button[type="submit"]');

    await page.waitForURL("/dashboard", { timeout: 10000 });
    await expect(page).toHaveURL("/dashboard");
  });
});

test.describe("Change Password Flow - Validation Tests", () => {
  // These tests require manual login to avoid session conflicts

  test("should show error for incorrect old password", async ({ page }) => {
    // Login first
    await page.goto("/login");
    await page.fill('input[data-testid="email-input"]', email);
    await page.fill('input[data-testid="password-input"]', originalPassword);
    await page.click('button[type="submit"]');
    await page.waitForURL("/dashboard", { timeout: 10000 });

    // Navigate to profile
    await page.goto("/profile");
    await expect(page.locator("h1")).toContainText("Profile");

    // Navigate to Change Password tab (sidebar button)
    await page.click('aside button:has-text("Change Password")');
    await expect(page.locator("h1")).toContainText("Change Password");

    // Fill out form with incorrect old password
    await page.fill('input[id="old-password"]', "WrongPassword123!");
    await page.fill('input[id="new-password"]', newPassword);
    await page.fill('input[id="confirm-password"]', newPassword);

    // Submit form
    await page.click('button[type="submit"]:has-text("Change password")');

    // Should show error message and stay on profile page
    // Wait for inline error to appear under the input field
    const inlineError = page.locator('p.text-destructive:has-text("Current password is incorrect")');
    await expect(inlineError).toBeVisible({ timeout: 5000 });
    await expect(page).toHaveURL("/profile");
  });

  test("should show validation error when passwords don't match", async ({ page }) => {
    // Login first
    await page.goto("/login");
    await page.fill('input[data-testid="email-input"]', email);
    await page.fill('input[data-testid="password-input"]', originalPassword);
    await page.click('button[type="submit"]');
    await page.waitForURL("/dashboard", { timeout: 10000 });

    // Navigate to profile
    await page.goto("/profile");
    await expect(page.locator("h1")).toContainText("Profile");

    // Navigate to Change Password tab (sidebar button)
    await page.click('aside button:has-text("Change Password")');
    await expect(page.locator("h1")).toContainText("Change Password");

    // Fill out form with mismatched passwords
    await page.fill('input[id="old-password"]', originalPassword);
    await page.fill('input[id="new-password"]', newPassword);
    await page.fill('input[id="confirm-password"]', "DifferentPassword123!");

    // Submit form
    await page.click('button[type="submit"]:has-text("Change password")');

    // Should show validation error and stay on profile page
    // Wait for validation error to appear
    await expect(page.locator('text="Passwords do not match"')).toBeVisible({ timeout: 3000 });
    await expect(page).toHaveURL("/profile");
  });

  test("should show validation error when new password is too short", async ({ page }) => {
    // Login first
    await page.goto("/login");
    await page.fill('input[data-testid="email-input"]', email);
    await page.fill('input[data-testid="password-input"]', originalPassword);
    await page.click('button[type="submit"]');
    await page.waitForURL("/dashboard", { timeout: 10000 });

    // Navigate to profile
    await page.goto("/profile");
    await expect(page.locator("h1")).toContainText("Profile");

    // Navigate to Change Password tab (sidebar button)
    await page.click('aside button:has-text("Change Password")');
    await expect(page.locator("h1")).toContainText("Change Password");

    // Fill out form with short password
    await page.fill('input[id="old-password"]', originalPassword);
    await page.fill('input[id="new-password"]', "short");
    await page.fill('input[id="confirm-password"]', "short");

    // Submit form
    await page.click('button[type="submit"]:has-text("Change password")');

    // Should show validation error and stay on profile page
    // Wait for validation error to appear
    await expect(page.locator('text="Password must be at least 8 characters"')).toBeVisible({ timeout: 3000 });
    await expect(page).toHaveURL("/profile");
  });

  test("should require all fields to be filled", async ({ page }) => {
    // Login first
    await page.goto("/login");
    await page.fill('input[data-testid="email-input"]', email);
    await page.fill('input[data-testid="password-input"]', originalPassword);
    await page.click('button[type="submit"]');
    await page.waitForURL("/dashboard", { timeout: 10000 });

    // Navigate to profile
    await page.goto("/profile");
    await expect(page.locator("h1")).toContainText("Profile");

    // Navigate to Change Password tab (sidebar button)
    await page.click('aside button:has-text("Change Password")');
    await expect(page.locator("h1")).toContainText("Change Password");

    // Try to submit with empty fields
    await page.click('button[type="submit"]:has-text("Change password")');

    // Form should not submit (HTML5 validation)
    // Check that we're still on the profile page and the required field validation triggered
    await expect(page).toHaveURL("/profile");
    // Verify HTML5 validation prevented submission (form is still visible)
    await expect(page.locator('button[type="submit"]:has-text("Change password")')).toBeVisible();
  });
});
