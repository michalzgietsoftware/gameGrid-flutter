/**
 * Expected standings for the e2e flows (S48 slice B). A plain copy of the rules in lib/domain
 * (scoring/match_points.dart and standings/sort_standings.dart), so the test can state the exact table
 * the app must show for the entered results. Keep it in step with those files.
 */

/** One finished match from the schedule: the sets each side won (= the match score). */
export interface PlayedMatch {
  readonly home: string;
  readonly away: string;
  readonly homeSets: number;
  readonly awaySets: number;
}

/** One expected row of the standings table. */
export interface ExpectedRow {
  readonly team: string;
  readonly matches: number;
  readonly wins: number;
  readonly losses: number;
  readonly setsWon: number;
  readonly setsLost: number;
  readonly points: number;
}

/** Standings points for one finished match (lib/domain/scoring/match_points.dart). */
export function matchPoints(setsWon: number, setsLost: number): number {
  if (setsWon === 3) return setsLost <= 1 ? 3 : 2;
  if (setsLost === 3) return setsWon === 2 ? 1 : 0;
  throw new Error(`Not a legal final score: ${setsWon}:${setsLost}`);
}

/** Set ratio (lib/domain/standings/sort_standings.dart): infinity when no set is lost. */
function setRatio(row: ExpectedRow): number {
  if (row.setsLost === 0) return row.setsWon > 0 ? Infinity : 0;
  return row.setsWon / row.setsLost;
}

/** Table order: points desc, set ratio desc, team name asc (lowercased, code-unit order). */
function compareRows(a: ExpectedRow, b: ExpectedRow): number {
  if (a.points !== b.points) return b.points - a.points;
  const ra = setRatio(a);
  const rb = setRatio(b);
  if (ra !== rb) return rb > ra ? 1 : -1;
  const na = a.team.toLowerCase();
  const nb = b.team.toLowerCase();
  if (na === nb) return 0;
  return na < nb ? -1 : 1;
}

/** The table the app must show for `teams` after `played` matches (every team gets a row). */
export function expectedStandings(teams: readonly string[], played: readonly PlayedMatch[]): ExpectedRow[] {
  const rows = new Map<string, { -readonly [K in keyof ExpectedRow]: ExpectedRow[K] }>();
  for (const team of teams) {
    rows.set(team, { team, matches: 0, wins: 0, losses: 0, setsWon: 0, setsLost: 0, points: 0 });
  }
  for (const match of played) {
    const home = rows.get(match.home);
    const away = rows.get(match.away);
    if (!home || !away) throw new Error(`Unknown team in ${match.home} vs ${match.away}.`);
    home.matches++;
    away.matches++;
    if (match.homeSets > match.awaySets) {
      home.wins++;
      away.losses++;
    } else {
      home.losses++;
      away.wins++;
    }
    home.setsWon += match.homeSets;
    home.setsLost += match.awaySets;
    away.setsWon += match.awaySets;
    away.setsLost += match.homeSets;
    home.points += matchPoints(match.homeSets, match.awaySets);
    away.points += matchPoints(match.awaySets, match.homeSets);
  }
  return [...rows.values()].sort(compareRows);
}

/** Sets won by each side of a set-by-set result (or of a final score given as the sets won). */
export function setsWonBy(sets: readonly [number, number][]): { home: number; away: number } {
  const home = sets.filter(([h, a]) => h > a).length;
  return { home, away: sets.length - home };
}
