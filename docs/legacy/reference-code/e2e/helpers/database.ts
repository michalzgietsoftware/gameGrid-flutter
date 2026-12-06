import path from "path";
import fs from "fs/promises";
import fsSync from "fs";
import { fileURLToPath } from "url";
import { createClient } from "@supabase/supabase-js";
import type { SupabaseClient } from "@supabase/supabase-js";

const __dirname = path.dirname(fileURLToPath(import.meta.url));
const cleanupDir = path.join(__dirname, "../../playwright/.cleanup");
const cleanupDataFile = path.join(cleanupDir, "test-data.json");

let supabase: SupabaseClient | null = null;

function getSupabaseClient(): SupabaseClient {
  if (supabase) {
    return supabase;
  }

  const supabaseUrl = process.env.SUPABASE_URL;
  const supabaseServiceKey = process.env.SUPABASE_SERVICE_KEY;

  if (!supabaseUrl || !supabaseServiceKey) {
    throw new Error("SUPABASE_URL and SUPABASE_SERVICE_KEY must be set");
  }

  supabase = createClient(supabaseUrl, supabaseServiceKey);
  return supabase;
}

export async function getLeagueIdByName(name: string): Promise<string | null> {
  const client = getSupabaseClient();
  const { data } = await client.from("leagues").select("id").eq("name", name).single();

  if (data === null) {
    // PGRST116: The result contains 0 rows
    return null;
  }
  return data?.id || null;
}

export async function getTeamCountByLeagueId(leagueId: string): Promise<number> {
  const client = getSupabaseClient();
  const { count } = await client.from("teams").select("*", { count: "exact" }).eq("league_id", leagueId);
  return count || 0;
}

export async function getMatchCountByLeagueId(leagueId: string): Promise<number> {
  const client = getSupabaseClient();
  const { count } = await client.from("matches").select("*", { count: "exact" }).eq("league_id", leagueId);
  return count || 0;
}

export async function cleanupLeaguesByName(substring: string): Promise<void> {
  const client = getSupabaseClient();
  const { data: leagues } = await client.from("leagues").select("id").like("name", `%${substring}%`);

  if (leagues && leagues.length > 0) {
    const leagueIds = leagues.map((l) => l.id);
    await client.from("matches").delete().in("league_id", leagueIds);
    await client.from("teams").delete().in("league_id", leagueIds);
    await client.from("leagues").delete().in("id", leagueIds);
  }
}

/**
 * Initialize cleanup directory and data file if they don't exist
 *
 * @private
 */
async function ensureCleanupFile(): Promise<void> {
  try {
    // Check and create directory if needed
    if (!fsSync.existsSync(cleanupDir)) {
      await fs.mkdir(cleanupDir, { recursive: true });
    }

    // Check and create data file if needed
    if (!fsSync.existsSync(cleanupDataFile)) {
      await fs.writeFile(cleanupDataFile, JSON.stringify({ leagueIds: [] }, null, 2));
    }
  } catch {
    // console.error("Failed to ensure cleanup file:", error); // Removed console.error
  }
}

/**
 * Track a league ID for cleanup during teardown
 *
 * This function stores league IDs that were created during test execution
 * in a JSON file. The global teardown process will read this file and
 * delete all tracked leagues after tests complete.
 *
 * @param leagueId - The UUID of the league to track for cleanup
 *
 * @example
 * ```typescript
 * const leagueId = "123e4567-e89b-12d3-a456-426614174000";
 * await trackLeagueForCleanup(leagueId);
 * ```
 */
export async function trackLeagueForCleanup(leagueId: string): Promise<void> {
  await ensureCleanupFile();

  try {
    const fileContent = await fs.readFile(cleanupDataFile, "utf-8");
    const testData = JSON.parse(fileContent) as { leagueIds: string[] };

    // Avoid duplicates
    if (!testData.leagueIds.includes(leagueId)) {
      testData.leagueIds.push(leagueId);
      await fs.writeFile(cleanupDataFile, JSON.stringify(testData, null, 2));
    }
  } catch {
    // console.error("Failed to track league for cleanup:", error); // Removed console.error
  }
}

/**
 * Get all tracked league IDs pending cleanup
 *
 * @returns Array of league IDs that will be cleaned up during teardown
 *
 * @example
 * ```typescript
 * const leagueIds = await getTrackedLeagues();
 * console.log(`${leagueIds.length} leagues pending cleanup`);
 * ```
 */
export async function getTrackedLeagues(): Promise<string[]> {
  await ensureCleanupFile();

  try {
    const fileContent = await fs.readFile(cleanupDataFile, "utf-8");
    const testData = JSON.parse(fileContent) as { leagueIds: string[] };
    return testData.leagueIds || [];
  } catch {
    // console.error("Failed to read tracked leagues:", error); // Removed console.error
    return [];
  }
}

/**
 * Clear all tracked league IDs (used for testing or manual cleanup)
 *
 * @example
 * ```typescript
 * await clearTrackedLeagues();
 * ```
 */
export async function clearTrackedLeagues(): Promise<void> {
  await ensureCleanupFile();

  try {
    await fs.writeFile(cleanupDataFile, JSON.stringify({ leagueIds: [] }, null, 2));
  } catch {
    // console.error("Failed to clear tracked leagues:", error); // Removed console.error
  }
}
