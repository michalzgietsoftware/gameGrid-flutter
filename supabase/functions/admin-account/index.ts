/**
 * Supabase Edge Function: admin-account (S144, decision 0024).
 *
 * POST {"action": "send_password_reset" | "change_email", "user_id": uuid, "email"?: string} with the caller's access
 * token (Authorization: Bearer). The function verifies the caller with Supabase Auth, checks is_platform_admin() with
 * the caller's own token, and only then uses the service-role key: it reads the target account, sends the recovery
 * mail (redirect <SITE_URL>/auth/callback, as the app does) or changes the e-mail (checked with admin_email_in_use first, then email_confirm true, trimmed and
 * lower-cased) and ends every session of the user, and writes the admin audit log (admin_log, service role).
 * Rate limit: 10 actions per admin per minute (note_admin_action_attempt).
 *
 * Environment (provided by the Edge runtime, never in the repo): SUPABASE_URL, SUPABASE_ANON_KEY,
 * SUPABASE_SERVICE_ROLE_KEY, and SITE_URL (also the CORS origin, cors.ts, plus the optional CORS_ALLOWED_ORIGINS).
 * A missing value refuses every call (500 not_configured).
 *
 * Responses: 204 done; 400 invalid_body, invalid_email; 401 missing_token, invalid_token; 403 not_admin; 404 no_user;
 * 405 method_not_allowed; 409 no_email, same_email, email_taken; 429 rate_limited; 500 internal, not_configured.
 * Every response carries the CORS headers; OPTIONS is 204. Logs carry outcome codes only, never an address.
 */

import { adminAccountDeps, readAdminAccountConfig } from "./clients.ts";
import { allowedOrigins, withCors } from "./cors.ts";
import { handleAdminAccount, json, type LogEntry } from "./account.ts";

const log = (entry: LogEntry): void => {
  console.log(JSON.stringify(entry));
};

Deno.serve((req) => {
  const allowed = allowedOrigins(Deno.env.get("SITE_URL"), Deno.env.get("CORS_ALLOWED_ORIGINS"));
  return withCors(req, allowed, async (request) => {
    const config = readAdminAccountConfig((key) => Deno.env.get(key));
    if (config === null) {
      log({ event: "admin_account_failed", reason: "not_configured" });
      return json({ error: "not_configured" }, 500);
    }
    try {
      return await handleAdminAccount(request, adminAccountDeps(config, log));
    } catch {
      // A transport fault of an Auth or RPC call: the message is not logged, the client gets a generic 500.
      log({ event: "admin_account_failed", reason: "transport" });
      return json({ error: "internal" }, 500);
    }
  });
});
