import { expect, test } from "@playwright/test";
import { createE2eUser, randomTag, type E2eUser } from "../helpers/users";
import { control, enableSemantics } from "../helpers/flutter_web";
import { createLeague, signIn } from "../helpers/flows";

/**
 * Port of the legacy delete-league flow for a PLANNED league (S48 slice B, S23 rules): the league has no
 * results and the status is PLANNED; the delete button on its card is confirmed in the dialog, and the
 * dashboard no longer lists it. A STARTED or FINISHED league has no delete button (archive instead).
 */
let user: E2eUser;

test.beforeAll(async () => {
  user = await createE2eUser();
});

test("delete PLANNED league: confirm dialog, then the dashboard no longer lists it", async ({ page }) => {
  test.setTimeout(300_000);
  const leagueName = `e2e-${randomTag(4)} Delete`;
  await signIn(page, user);
  await createLeague(page, leagueName);

  await page.goto("/dashboard");
  await enableSemantics(page);
  const card = page.getByRole("group", { name: new RegExp(`^${leagueName} PLANNED`) }).first();
  await expect(card).toBeVisible({ timeout: 30_000 });

  await card.getByRole("button", { name: "Delete league" }).click();
  const dialog = page.getByRole("alertdialog");
  await expect(dialog).toContainText(`Are you sure you want to delete league "${leagueName}"?`);
  await expect(dialog).toContainText("All associated data (teams, matches, results) will be permanently deleted.");
  await dialog.getByRole("button", { name: "Delete", exact: true }).click();

  await expect(page.getByRole("group", { name: new RegExp(`^${leagueName} `) })).toHaveCount(0, { timeout: 30_000 });
  await expect(control(page, "create-league-button")).toBeVisible();
});
