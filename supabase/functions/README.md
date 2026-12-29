# Supabase Edge Functions

This directory contains Supabase Edge Functions for the SMYLE application.

## Tests (S127)

Run all function tests from the repo root with `deno test supabase/functions/` (Deno 2.9.8, type check on). They need no secrets and no network: the tests use fakes. CI runs the same command in the `test` job of `.github/workflows/ci.yml` (see `agent_docs/ci-cd.md`), so a failing test fails the required `CI / test` check.

## Available Functions

### email-worker (S104)

**Purpose:** sends the app emails queued in `email_outbox` (league invitations, referee assignments, team link requests). The database does the state changes; the function claims a batch, renders the EN or PL template, sends it through the transport and reports the result.

**Schedule:** the pg_cron job `email-worker-tick` runs every minute and calls `public.email_worker_tick()`, which posts to the function URL (Vault secret `email_worker_url`) with the header `x-email-worker-secret` (Vault secret `email_worker_secret`). Without both Vault secrets the tick does nothing.

**Configuration:** the Edge Function secrets `EMAIL_WORKER_SECRET` (unset refuses every call), `SITE_URL` and `EMAIL_TRANSPORT` (`inbucket` locally; anything else, including unset, is SMTP, which fails closed until its values are set, see `docs/smtp-setup.md`). `verify_jwt` is off for this function in `config.toml`.

**Local run:** `supabase start` does not start the edge runtime in this CLI version. Serve the function with the committed dev values in a scratch env file, not with a `.env` file:

```bash
printf 'EMAIL_WORKER_SECRET=local-dev-email-worker-secret\nEMAIL_TRANSPORT=inbucket\nSITE_URL=http://127.0.0.1:3000\n' > <scratch>/s104-dev.env
supabase functions serve email-worker --env-file <scratch>/s104-dev.env --no-verify-jwt
```

`--env-file` overrides the `.env` files in `supabase/functions/`, so those are not read. Tests: `deno test` in `supabase/functions/email-worker/` (no network).

**Logs:** ids, template names and outcomes only: no recipient address, no token, no payload value.

**Delivery:** at least once. If the worker crashes after the SMTP send but before `complete_email`, the row stays `sending` and is reclaimed after 10 minutes, so that mail is sent again. The idempotency key prevents duplicate rows, not a duplicate send after a crash.


### invite-member (S60)

**Purpose:** an owner or admin invites a person to a league by e-mail (role admin or viewer). The caller's access token is verified with Supabase Auth, a random token is generated, and `create_league_invitation` (service role, one transaction) stores the invitation (sha256 of the token only) and queues the e-mail in `email_outbox` (template `league_invitation`, idempotency key `league_invitation:<invitation id>`). The email-worker sends it; the link is `SITE_URL/invitations/<token>`, built by the template.

**Request:** `POST` with `Authorization: Bearer <access token>` and JSON `{"league_id", "email", "role"}` (`role` is `admin` or `viewer`). **Response:** `200 {"invitation_id"}`; `400`, `401`, `403` (not owner or admin), `409` (`already_member`, `duplicate_pending`), `429` (`rate_limited`, 20 per league per hour), `500`.

**Configuration:** the runtime values `SUPABASE_URL`, `SUPABASE_ANON_KEY` and `SUPABASE_SERVICE_ROLE_KEY` (provided by Supabase). No other secret; the token is never logged or returned. Tests: `deno test supabase/functions/invite-member/` (no network).

**Browser access (S61):** the web app calls the function, so every response carries the CORS headers (`cors.ts`) and the preflight `OPTIONS` answers 204. The allowed origin is `SITE_URL` plus the optional `CORS_ALLOWED_ORIGINS` (comma-separated), never `*`; a foreign origin gets no `Access-Control-Allow-Origin`. Set both as Edge Function secrets (`docs/smtp-setup.md` section 1; the hosted step is in `docs/cutover-runbook.md`, step 4a).

**Known limit:** the raw token sits in `email_outbox.payload` until the row is sent or dead (`complete_email` wipes the payload then, not while a row is `failed`). S125 limits this to 30 days: a daily cron job (`email-outbox-payload-purge`) wipes the payload of older rows and moves pending or failed ones to `dead` (`retention_expired`). See the S60 Backtrack and the S125 spec.

### delete-account (S134)

**Purpose:** a signed-in user deletes their own account on the web (`/account/delete`). The caller's access token is verified with Supabase Auth; anonymous accounts (S130) and accounts without an e-mail are refused. The attempt is rate limited per user (`note_account_deletion_attempt`, 5 per user per 10 minutes, table `account_deletion_attempts`, migration `20261222134100`) before any password check. The password is re-checked with a password sign-in for the caller's own e-mail (a temporary session). Then every session of the user is signed out (`/auth/v1/logout?scope=global`, the caller's token), and the auth user is hard-deleted (`DELETE /auth/v1/admin/users/<id>`, service role, `should_soft_delete` false). The rows of the account follow the database rules: owned leagues go to the archive user, as on any profile deletion.

**Request:** `POST` with `Authorization: Bearer <access token>` and JSON `{"password"}` (a non-empty string). **Response:** `204` (deleted, no body); `400` `invalid_body`; `401` `missing_token`, `invalid_token`, `invalid_credentials` (wrong password: nothing is deleted); `403` `anonymous_not_allowed`, `no_email_account`; `405` `method_not_allowed`; `429` `rate_limited` (the password is not checked then); `500` `internal`, `not_configured`.

**Configuration:** the runtime values `SUPABASE_URL`, `SUPABASE_ANON_KEY` and `SUPABASE_SERVICE_ROLE_KEY` (provided by Supabase), and `SITE_URL` (plus the optional `CORS_ALLOWED_ORIGINS`) for the CORS allow-list, as for invite-member. The function keeps the default `verify_jwt` (no `[functions.delete-account]` block in `config.toml`). No secret is in the repo; the token, the password and the e-mail are never logged or returned, and the logs carry outcome codes only. Tests: `deno test supabase/functions/delete-account/` (no network). Local live check: `supabase functions serve delete-account --env-file <scratch>/delete-account.env`, with `SITE_URL` only in the scratch file.

**Browser access:** CORS like invite-member (`cors.ts`, a copy of its module): every response carries the CORS headers, the preflight `OPTIONS` answers 204, the allowed origin is never `*`.

### admin-account (S144)

**Purpose:** the platform admin's account actions in the admin panel (decision 0024): send a user a password reset link, change a user's e-mail address. The caller's access token is verified with Supabase Auth, then `is_platform_admin()` is called with the caller's own token (anon key client); only a platform admin goes on (`403 not_admin` otherwise), and nothing with the service-role key runs before that. The action is rate limited per admin (`note_admin_action_attempt`, 10 per admin per minute, table `admin_action_attempts`, migrations `20261229110000` and `20261229120000`). `send_password_reset` sends the Supabase Auth recovery mail to the account's own address with the app's redirect (`<SITE_URL>/auth/callback`, the S15 entry of the Auth allow-list). `change_email` trims and lower-cases the new address, sets it with `email_confirm: true` (`PUT /auth/v1/admin/users/<id>`, service role), after `admin_email_in_use` has confirmed that no other account uses it (the Auth update answers 500 for a duplicate; the function answers `409 email_taken`), then ends every session of the user (`admin_end_user_sessions`, which deletes the `auth.sessions` rows; the Auth logout API needs the user's own token). Both actions are written to `admin_audit_log` through `admin_log` with the admin as the actor (service role only). The name change is not here: it is the RPC `admin_update_full_name`.

**Request:** `POST` with `Authorization: Bearer <access token>` and JSON `{"action": "send_password_reset" | "change_email", "user_id": "<uuid>", "email"?: "<new address>"}`. **Response:** `204` (done, no body); `400` `invalid_body`, `invalid_email`; `401` `missing_token`, `invalid_token`; `403` `not_admin`; `404` `no_user` (also the system and archive accounts); `405` `method_not_allowed`; `409` `no_email`, `same_email`, `email_taken`; `429` `rate_limited` (also when Auth refuses the mail); `500` `internal`, `not_configured`.

**Configuration:** `SUPABASE_URL`, `SUPABASE_ANON_KEY` and `SUPABASE_SERVICE_ROLE_KEY` (provided by Supabase), and `SITE_URL` (the recovery redirect and the CORS origin; plus the optional `CORS_ALLOWED_ORIGINS`). `config.toml` has `[functions.admin-account] verify_jwt = true`. No secret is in the repo; tokens and addresses are never logged, and the logs carry outcome codes only. Deploy it per hosted project (`hitl-todo.md`); the reset mail needs Auth mail (the built-in mailer limits apply until SMTP, S104). Tests: `deno test supabase/functions/admin-account/` (no network). Local live check: `supabase functions serve admin-account --env-file <scratch>/admin-account.env`, with `SITE_URL` only in the scratch file.

**Browser access:** CORS like delete-account (`cors.ts`, a copy of its module).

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
