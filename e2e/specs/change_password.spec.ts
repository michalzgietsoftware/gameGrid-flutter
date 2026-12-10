import { expect, test } from "@playwright/test";
import { createE2eUser, randomTag, type E2eUser } from "../helpers/users";
import { control, enableSemantics, fillField, tap } from "../helpers/flutter_web";
import { signIn } from "../helpers/flows";

/**
 * Port of the legacy change-password spec, success path (S48 slice B). The app signs the user out after a
 * change (S16 Backtrack 1): the auth guard sends the browser to /login at once. The old password must then
 * fail and the new one must sign in.
 */
test("change password: the app signs out, the old password fails, the new one signs in", async ({ page }) => {
  test.setTimeout(300_000);
  const user: E2eUser = await createE2eUser();
  const newPassword = `New-${randomTag(10)}-Aa1`;

  await signIn(page, user);
  await page.goto("/profile");
  await enableSemantics(page);
  // The side navigation of a wide screen: each section is a button named "<section> Tab n of 3".
  await page.getByRole("button", { name: /^Change password Tab/ }).click();
  await expect(control(page, "change-password-current")).toBeVisible();

  await fillField(page, "change-password-current", user.password);
  await fillField(page, "change-password-new", newPassword);
  await fillField(page, "change-password-confirm", newPassword);
  await tap(page, "change-password-submit");

  // The change signs the user out; the guard redirects to the login page.
  await expect(page).toHaveURL(/\/login/, { timeout: 60_000 });
  await expect(control(page, "login-email")).toBeVisible();

  // The old password no longer works: the page stays on login and shows the invalid-credentials text.
  await fillField(page, "login-email", user.email);
  await fillField(page, "login-password", user.password);
  await tap(page, "login-submit");
  await expect(page.getByText("Invalid email or password", { exact: true }).first()).toBeVisible({ timeout: 30_000 });
  await expect(page).toHaveURL(/\/login/);

  // The new password signs in.
  await fillField(page, "login-email", user.email);
  await fillField(page, "login-password", newPassword);
  await tap(page, "login-submit");
  // The login returns to the page the guard saved (`?redirect=/profile`), so the signed-in user lands on the
  // profile page, not the dashboard. The account section shows the signed-in email.
  await expect(page).toHaveURL(/\/profile$/, { timeout: 60_000 });
  await expect(page.getByText(user.email).first()).toBeVisible();
});
