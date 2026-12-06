/**
 * Supabase Edge Function: transition-league-status
 *
 * Automatically transitions leagues from PLANNED to STARTED status when their start_date is reached.
 * This function is designed to be invoked by a cron job (daily at 00:00 UTC).
 *
 * It calls the database function `transition_planned_leagues_to_started()` which:
 * - Finds all PLANNED leagues where start_date <= current_date
 * - Updates their status to STARTED
 * - Excludes archived leagues
 *
 * Usage:
 * - Deployed as a Supabase Edge Function
 * - Scheduled via Supabase Dashboard (Database > Cron Jobs) or pg_cron
 * - Can also be triggered manually via HTTP POST request
 *
 * Security:
 * - Requires SUPABASE_SERVICE_ROLE_KEY for authentication
 * - Only accessible via service role (not public)
 */

import { createClient } from "https://esm.sh/@supabase/supabase-js@2.39.0";

const SUPABASE_URL = Deno.env.get("SUPABASE_URL") ?? "";
const SUPABASE_SERVICE_ROLE_KEY = Deno.env.get("SUPABASE_SERVICE_ROLE_KEY") ?? "";

/**
 * Edge Function handler
 * Transitions PLANNED leagues to STARTED status based on start_date
 */
Deno.serve(async (req) => {
  try {
    // Verify this is a POST request (cron jobs use POST)
    if (req.method !== "POST") {
      return new Response(JSON.stringify({ error: "Method not allowed. Use POST." }), {
        status: 405,
        headers: { "Content-Type": "application/json" },
      });
    }

    // Create Supabase client with service role key
    // Service role bypasses RLS policies
    const supabase = createClient(SUPABASE_URL, SUPABASE_SERVICE_ROLE_KEY, {
      auth: {
        autoRefreshToken: false,
        persistSession: false,
      },
    });

    // Call the database function to transition leagues
    const { error } = await supabase.rpc("transition_planned_leagues_to_started");

    if (error) {
      // eslint-disable-next-line no-console
      console.error("Error calling transition_planned_leagues_to_started:", error);
      return new Response(
        JSON.stringify({
          success: false,
          error: error.message,
        }),
        { status: 500, headers: { "Content-Type": "application/json" } }
      );
    }

    // Log success
    // eslint-disable-next-line no-console
    console.log("League status transition completed successfully");

    return new Response(
      JSON.stringify({
        success: true,
        message: "League status transitions completed",
        timestamp: new Date().toISOString(),
      }),
      { status: 200, headers: { "Content-Type": "application/json" } }
    );
  } catch (error) {
    // eslint-disable-next-line no-console
    console.error("Unexpected error in transition-league-status function:", error);
    return new Response(
      JSON.stringify({
        success: false,
        error: error instanceof Error ? error.message : "Unknown error",
      }),
      { status: 500, headers: { "Content-Type": "application/json" } }
    );
  }
});
