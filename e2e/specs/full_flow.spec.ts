import { expect, test, type Page } from "@playwright/test";
import { createE2eUser, randomTag, type E2eUser } from "../helpers/users";
import { control, disabledIn, enableSemantics, fillField, settleFrames, tap } from "../helpers/flutter_web";

/**
 * Port of the legacy full-flow and comprehensive-flow (docs/legacy/reference-code/e2e): login, create a
 * league, add 4 teams, generate the double round robin (12 matches), enter the results of 8 matches (scores from the legacy set scores)
 * and check the standings. Data: one e2e-* user and one league named e2e-<tag>; both are purged by
 * helpers/teardown.ts and scripts/run_e2e.sh.
 */

// Set scores of the legacy comprehensive flow, match index 0 to 7 (home first).
const RESULTS: { match: number; sets: [number, number][] }[] = [
  { match: 0, sets: [[25, 23], [25, 22], [25, 20]] },
  { match: 1, sets: [[25, 23], [25, 20], [20, 25], [25, 19]] },
  { match: 2, sets: [[25, 23], [20, 25], [25, 22], [24, 26], [15, 12]] },
  { match: 3, sets: [[25, 23], [25, 20], [20, 25], [22, 25], [10, 15]] },
  { match: 4, sets: [[20, 25], [22, 25], [25, 23], [20, 25]] },
  { match: 5, sets: [[20, 25], [22, 25], [20, 25]] },
  { match: 6, sets: [[25, 20], [25, 22], [25, 19]] },
  { match: 7, sets: [[25, 20], [25, 23], [24, 26], [25, 22]] },
];

const TEAMS = ["Team Alpha", "Team Beta", "Team Gamma", "Team Delta"];

let user: E2eUser;

test.beforeAll(async () => {
  user = await createE2eUser();
});

async function signIn(page: Page): Promise<void> {
  await page.goto("/login");
  await enableSemantics(page);
  await fillField(page, "login-email", user.email);
  await fillField(page, "login-password", user.password);
  await tap(page, "login-submit");
  await expect(page).toHaveURL(/\/dashboard$/, { timeout: 60_000 });
}

async function createLeague(page: Page, name: string): Promise<void> {
  await tap(page, "create-league-button");
  await expect(control(page, "create-league-name")).toBeVisible();
  await fillField(page, "create-league-name", name);
  await fillField(page, "create-league-season", "2026");
  await tap(page, "create-league-submit");
  await expect(control(page, "create-league-name")).toBeHidden({ timeout: 30_000 });
  // The league card is one group named "<name> PLANNED ..."; its top-left is the name area, not the buttons.
  await page.getByRole("group", { name: new RegExp(`^${name} `) }).first().click({ position: { x: 24, y: 16 } });
  await expect(control(page, "add-team-button")).toBeVisible({ timeout: 30_000 });
}

async function addTeam(page: Page, name: string): Promise<void> {
  await tap(page, "add-team-button");
  await expect(control(page, "team-name-input")).toBeVisible();
  await settleFrames(page);
  await fillField(page, "team-name-input", name);
  await tap(page, "add-team-submit");
  await expect(control(page, "team-name-input")).toBeHidden({ timeout: 30_000 });
  await expect(control(page, "team-name").filter({ hasText: name })).toBeVisible();
}

/** Enters the set-by-set scores of match row `index` (3 to 5 sets, home first). */
async function enterSets(page: Page, index: number, sets: [number, number][]): Promise<void> {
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
async function enterFinal(page: Page, index: number, sets: [number, number][]): Promise<void> {
  const homeWins = sets.filter(([home, away]) => home > away).length;
  const awayWins = sets.length - homeWins;
  await control(page, "match-row").nth(index).click();
  await expect(control(page, "add-result-submit")).toBeVisible();
  await page.getByText("Final score only", { exact: true }).click();
  await tap(page, `final-${homeWins}-${awayWins}`);
  await tap(page, "add-result-submit");
  await expect(control(page, "add-result-submit")).toBeHidden({ timeout: 30_000 });
}

test("full flow: login, league, 4 teams, 12 matches, 8 results, standings", async ({ page }) => {
  test.setTimeout(600_000);
  const leagueName = `e2e-${randomTag(4)} League`;
  await signIn(page);
  await createLeague(page, leagueName);
  for (const team of TEAMS) {
    await addTeam(page, team);
  }

  await tap(page, "generate-schedule-button");
  await tap(page, "schedule-options-submit");
  await expect(control(page, "match-row")).toHaveCount(12, { timeout: 60_000 });

  // Seven results set by set (the spec's flow); the last one in "Final score only" mode.
  for (const result of RESULTS.slice(0, -1)) {
    await enterSets(page, result.match, result.sets);
  }
  const last = RESULTS[RESULTS.length - 1];
  await enterFinal(page, last.match, last.sets);

  await page.getByRole("tab", { name: "Standings" }).click();
  await expect(control(page, "standings-table")).toBeVisible();
  const standings = parseStandings(await control(page, "standings-table").innerText());

  // Every team is listed once, in the table order: points descending (the rule of lib/domain/standings).
  expect(standings.map((row) => row.team).sort()).toEqual([...TEAMS].sort());
  const points = standings.map((row) => row.points);
  expect(points).toEqual([...points].sort((a, b) => b - a));
  for (const row of standings) {
    expect(row.matches).toBe(row.wins + row.losses);
  }
  // 8 finished matches: 16 team appearances, and 3 points per match in total (3:0, 3:1 -> 3; 3:2 -> 2 + 1).
  expect(standings.reduce((sum, row) => sum + row.matches, 0)).toBe(RESULTS.length * 2);
  expect(standings.reduce((sum, row) => sum + row.points, 0)).toBe(RESULTS.length * 3);
});

/**
 * Reads the standings table text: the team names in row order, then six numbers per row (Matches, Wins,
 * Losses, Sets won, Sets lost, Points). The semantics text is flat, so the rows are split by the numbers.
 */
function parseStandings(text: string): { team: string; matches: number; wins: number; losses: number; points: number }[] {
  const order = TEAMS.filter((team) => text.includes(team)).sort((a, b) => text.indexOf(a) - text.indexOf(b));
  const numbers = text
    .slice(text.lastIndexOf("Points") + "Points".length)
    .trim()
    .split(/\s+/)
    .map(Number);
  expect(numbers).toHaveLength(order.length * 6);
  return order.map((team, index) => {
    const [matches, wins, losses, , , points] = numbers.slice(index * 6, index * 6 + 6);
    return { team, matches, wins, losses, points };
  });
}

test("schedule needs 4 teams: the generate button stays disabled with 3", async ({ page }) => {
  test.setTimeout(300_000);
  await signIn(page);
  await createLeague(page, `e2e-${randomTag(4)} Three`);
  for (const team of TEAMS.slice(0, 3)) {
    await addTeam(page, team);
  }
  await expect(disabledIn(page, "generate-schedule-button")).toHaveCount(1);

  await addTeam(page, TEAMS[3]);
  await expect(disabledIn(page, "generate-schedule-button")).toHaveCount(0);
});
