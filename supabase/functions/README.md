# Supabase Edge Functions

This directory contains Supabase Edge Functions for the GameGrid application.

## Available Functions

### transition-league-status

**Purpose:** Automatically transitions leagues from PLANNED to STARTED status when their start_date is reached.

**Schedule:** Runs daily at 00:05 UTC via pg_cron

**How it works:**

1. Calls the database function `transition_planned_leagues_to_started()`
2. Updates all PLANNED leagues where `start_date <= current_date`
3. Sets their status to STARTED
4. Excludes archived leagues

**Deployment:**

```bash
# Deploy the Edge Function to Supabase
supabase functions deploy transition-league-status

# Test locally
supabase functions serve transition-league-status

# Invoke manually (for testing)
curl -X POST 'https://<project-ref>.supabase.co/functions/v1/transition-league-status' \
  -H 'Authorization: Bearer <service-role-key>' \
  -H 'Content-Type: application/json'
```

**Configuration:**

The function requires the following environment variables (automatically provided by Supabase):

- `SUPABASE_URL` - Your Supabase project URL
- `SUPABASE_SERVICE_ROLE_KEY` - Service role key (bypasses RLS)

**Cron Setup:**

The cron job is configured via the migration `20251106130000_setup_league_status_cron.sql`.

To verify the cron job is running:

```sql
-- View all scheduled cron jobs
SELECT * FROM cron.job;

-- View cron job execution history
SELECT * FROM cron.job_run_details
WHERE jobid = (SELECT jobid FROM cron.job WHERE jobname = 'transition-planned-leagues-to-started')
ORDER BY start_time DESC
LIMIT 10;
```

To manually trigger the transition (for testing):

```sql
SELECT transition_planned_leagues_to_started();
```

**Local Development:**

For local development, pg_cron may not be available. You can:

1. **Option A:** Manually call the database function when needed:

   ```sql
   SELECT transition_planned_leagues_to_started();
   ```

2. **Option B:** Run the Edge Function locally:

   ```bash
   supabase functions serve transition-league-status

   # In another terminal, trigger it
   curl -X POST 'http://localhost:54321/functions/v1/transition-league-status' \
     -H 'Authorization: Bearer <anon-key>' \
     -H 'Content-Type: application/json'
   ```

3. **Option C:** Use the trigger-based transition:
   The database already has a trigger `update_league_status_from_matches()` that transitions
   leagues to STARTED when a match is marked as FINISHED. This provides a fallback mechanism.

**Monitoring:**

Check function logs in Supabase Dashboard:

- Go to Edge Functions > transition-league-status > Logs
- Monitor for errors or successful executions

**Security:**

- The function uses the service role key, bypassing RLS
- Only accessible via POST request
- Designed to be called by Supabase's internal cron scheduler
- Can be manually invoked for testing/debugging
