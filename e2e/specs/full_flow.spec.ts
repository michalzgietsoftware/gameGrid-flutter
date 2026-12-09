import { expect, test, type Page } from "@playwright/test";
import { createE2eUser, randomTag, type E2eUser } from "../helpers/users";
import { control, disabledIn, tap } from "../helpers/flutter_web";
import { addTeam, createLeague, enterFinal, enterSets, generateSchedule, readRowTeams, signIn } from "../helpers/flows";
import { expectedStandings, setsWonBy, type ExpectedRow, type PlayedMatch } from "../helpers/standings";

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

test("full flow: login, league, 4 teams, 12 matches, 8 results, standings", async ({ page }) => {
  test.setTimeout(600_000);
  const leagueName = `e2e-${randomTag(4)} League`;
  await signIn(page, user);
  await createLeague(page, leagueName);
  for (const team of TEAMS) {
    await addTeam(page, team);
  }
  await generateSchedule(page, 12);

  // Seven results set by set (the spec's flow); the last one in "Final score only" mode.
  for (const result of RESULTS.slice(0, -1)) {
    await enterSets(page, result.match, result.sets);
  }
  const last = RESULTS[RESULTS.length - 1];
  await enterFinal(page, last.match, last.sets);

  // The teams of each entered match come from its row, so the expected table is computed from what the
  // schedule shows, not from a fixed pairing.
  const played: PlayedMatch[] = [];
  for (const result of RESULTS) {
    const { home, away } = await readRowTeams(page, result.match, TEAMS);
    const sets = setsWonBy(result.sets);
    played.push({ home, away, homeSets: sets.home, awaySets: sets.away });
  }

  await page.getByRole("tab", { name: "Standings" }).click();
  await expect(control(page, "standings-table")).toBeVisible();
  const standings = parseStandings(await control(page, "standings-table").innerText());

  // Exact table: matches, wins, losses, sets won and lost, points and the order (points, set ratio, name).
  expect(standings).toEqual(expectedStandings(TEAMS, played));
  // Invariants that hold for any results: points never increase down the table, 8 finished matches give
  // 16 team appearances and 3 points per match in total (3:0, 3:1 -> 3; 3:2 -> 2 + 1).
  const points = standings.map((row) => row.points);
  expect(points).toEqual([...points].sort((a, b) => b - a));
  expect(standings.reduce((sum, row) => sum + row.matches, 0)).toBe(RESULTS.length * 2);
  expect(standings.reduce((sum, row) => sum + row.points, 0)).toBe(RESULTS.length * 3);
});

/**
 * Reads the standings table text: the team names in row order, then six numbers per row (Matches, Wins,
 * Losses, Sets won, Sets lost, Points). The semantics text is flat, so the rows are split by the numbers.
 */
function parseStandings(text: string): ExpectedRow[] {
  const order = TEAMS.filter((team) => text.includes(team)).sort((a, b) => text.indexOf(a) - text.indexOf(b));
  const numbers = text
    .slice(text.lastIndexOf("Points") + "Points".length)
    .trim()
    .split(/\s+/)
    .map(Number);
  expect(numbers).toHaveLength(order.length * 6);
  return order.map((team, index) => {
    const [matches, wins, losses, setsWon, setsLost, points] = numbers.slice(index * 6, index * 6 + 6);
    return { team, matches, wins, losses, setsWon, setsLost, points };
  });
}

test("schedule needs 4 teams: the generate button stays disabled with 3", async ({ page }) => {
  test.setTimeout(300_000);
  await signIn(page, user);
  await createLeague(page, `e2e-${randomTag(4)} Three`);
  for (const team of TEAMS.slice(0, 3)) {
    await addTeam(page, team);
  }
  await expect(disabledIn(page, "generate-schedule-button")).toHaveCount(1);

  await addTeam(page, TEAMS[3]);
  await expect(disabledIn(page, "generate-schedule-button")).toHaveCount(0);
});
