import { expect, type Page } from "@playwright/test";
import type { E2eUser } from "./users";
import { control, enableSemantics, fillField, settleFrames, tap } from "./flutter_web";

/** Shared UI steps of the e2e specs (S48 slice B): sign in, league, teams, schedule. */

/** Signs in on /login and waits for the dashboard. */
export async function signIn(page: Page, user: E2eUser): Promise<void> {
  await page.goto("/login");
  await enableSemantics(page);
  await fillField(page, "login-email", user.email);
  await fillField(page, "login-password", user.password);
  await tap(page, "login-submit");
  await expect(page).toHaveURL(/\/dashboard$/, { timeout: 60_000 });
}

/**
 * Creates a league from the dashboard (season 2026), public or private (the dialog default), and opens
 * its page. The card is one group named "<name> PLANNED ..."; its top-left is the name area, not the
 * buttons.
 */
export async function createLeague(page: Page, name: string, options: { isPublic?: boolean } = {}): Promise<void> {
  await tap(page, "create-league-button");
  await expect(control(page, "create-league-name")).toBeVisible();
  await fillField(page, "create-league-name", name);
  await fillField(page, "create-league-season", "2026");
  if (options.isPublic) {
    const box = page.getByRole("checkbox", { name: "Public League" });
    await box.click();
    await expect(box).toHaveAttribute("aria-checked", "true");
  }
  await tap(page, "create-league-submit");
  await expect(control(page, "create-league-name")).toBeHidden({ timeout: 30_000 });
  await page.getByRole("group", { name: new RegExp(`^${escapeRegExp(name)} `) }).first().click({ position: { x: 24, y: 16 } });
  await expect(control(page, "add-team-button")).toBeVisible({ timeout: 30_000 });
}

/** Adds one team on the league page (Teams tab). */
export async function addTeam(page: Page, name: string): Promise<void> {
  await tap(page, "add-team-button");
  await expect(control(page, "team-name-input")).toBeVisible();
  await settleFrames(page);
  await fillField(page, "team-name-input", name);
  await tap(page, "add-team-submit");
  await expect(control(page, "team-name-input")).toBeHidden({ timeout: 30_000 });
  await expect(control(page, "team-name").filter({ hasText: name })).toBeVisible();
}

/** Generates the schedule with the default options and waits for `matches` rows. */
export async function generateSchedule(page: Page, matches: number): Promise<void> {
  await tap(page, "generate-schedule-button");
  await tap(page, "schedule-options-submit");
  await expect(control(page, "match-row")).toHaveCount(matches, { timeout: 60_000 });
}

/** Enters the set-by-set scores of match row `index` (3 to 5 sets, home first). */
export async function enterSets(page: Page, index: number, sets: [number, number][]): Promise<void> {
  await control(page, "match-row").nth(index).click();
  await expect(control(page, "add-result-submit")).toBeVisible();
  for (const [n, [home, away]] of sets.entries()) {
    await fillField(page, `set-${n + 1}-home`, String(home));
    await fillField(page, `set-${n + 1}-away`, String(away));
  }
  await tap(page, "add-result-submit");
  await expect(control(page, "add-result-submit")).toBeHidden({ timeout: 30_000 });
}

/**
 * Enters the result of match row `index` in "Final score only" mode (S37): the chip is the sets won by
 * each side, derived from the legacy set scores. Used for one match, to keep that path covered.
 */
export async function enterFinal(page: Page, index: number, sets: [number, number][]): Promise<void> {
  const homeWins = sets.filter(([home, away]) => home > away).length;
  const awayWins = sets.length - homeWins;
  await control(page, "match-row").nth(index).click();
  await expect(control(page, "add-result-submit")).toBeVisible();
  await page.getByText("Final score only", { exact: true }).click();
  await tap(page, `final-${homeWins}-${awayWins}`);
  await tap(page, "add-result-submit");
  await expect(control(page, "add-result-submit")).toBeHidden({ timeout: 30_000 });
}

/** The two team names of schedule row `index`, home first (the order of the row text). */
export async function readRowTeams(page: Page, index: number, teams: readonly string[]): Promise<{ home: string; away: string }> {
  const text = await control(page, "match-row").nth(index).innerText();
  const found = teams.map((team) => ({ team, at: text.indexOf(team) }))
    .filter((entry) => entry.at >= 0)
    .sort((a, b) => a.at - b.at);
  expect(found).toHaveLength(2);
  return { home: found[0].team, away: found[1].team };
}

function escapeRegExp(text: string): string {
  return text.replace(/[.*+?^${}()|[\]\\]/g, "\\$&");
}
