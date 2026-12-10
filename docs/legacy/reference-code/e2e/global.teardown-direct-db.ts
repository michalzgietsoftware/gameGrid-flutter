import { test as teardown } from "@playwright/test";
import path from "path";
import fs from "fs";
import { fileURLToPath } from "url";
import { createClient } from "@supabase/supabase-js";
import dotenv from "dotenv";

// Ensure env variables are loaded
dotenv.config({ path: path.resolve(process.cwd(), ".env.test") });

const __dirname = path.dirname(fileURLToPath(import.meta.url));
const cleanupDataFile = path.join(__dirname, "../playwright/.cleanup/test-data.json");

/**
 * Alternative teardown using direct database deletion
 * Use this if API teardown fails due to CSRF or other issues
 *
 * Set environment variables:
 * - SUPABASE_URL: Your Supabase project URL
 * - SUPABASE_KEY: Service role key with admin permissions
 *
 * ⚠️ WARNING: SUPABASE_KEY must be the SERVICE ROLE KEY, NOT the anon key!
 * The service role key bypasses RLS policies and should NEVER be exposed to clients.
 * Only use in secure backend environments (CI/CD, server-side tests).
 */
teardown("cleanup database", async () => {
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

    // Step 3: Initialize Supabase client
    const supabaseUrl = process.env.SUPABASE_URL;
    const supabaseServiceKey = process.env.SUPABASE_SERVICE_KEY;

    if (!supabaseUrl || !supabaseServiceKey) {
      throw new Error("SUPABASE_URL and SUPABASE_SERVICE_KEY must be set for teardown");
    }

    const supabase = createClient(supabaseUrl, supabaseServiceKey, {});

    // Step 4: Delete each league
    let errorCount = 0;

    for (const leagueId of leagueIds) {
      // Delete related records first (matches, teams)
      await supabase.from("matches").delete().eq("league_id", leagueId);
      await supabase.from("teams").delete().eq("league_id", leagueId);

      // Delete the league itself
      const { error } = await supabase.from("leagues").delete().eq("id", leagueId);

      if (error) {
        errorCount++;
      }
    }

    // Step 5: Clear the tracking file
    try {
      fs.writeFileSync(cleanupDataFile, JSON.stringify({ leagueIds: [] }, null, 2));
    } catch {
      // Do nothing if clearing fails
    }

    if (errorCount > 0) {
      // Do nothing
    }
  } catch {
    // Do nothing
  }
});
