/**
 * Supabase Edge Function: delete-account (S134).
 *
 * POST {"password"} with the caller's access token (Authorization: Bearer). The function verifies the caller with
 * Supabase Auth, refuses anonymous and e-mail-less accounts, rate-limits the attempt (5 per user per 10 minutes,
 * note_account_deletion_attempt), re-checks the password of the caller's own e-mail, signs out every session of the
 * user (global scope) and hard-deletes the auth user. The rows of the account follow the database rules (owned
 * leagues go to the archive user, as on any profile deletion). Answers 204 on success.
 *
 * Environment (provided by the Edge runtime, never in the repo): SUPABASE_URL, SUPABASE_ANON_KEY,
 * SUPABASE_SERVICE_ROLE_KEY. Missing values refuse every call (500 not_configured).
 * Browser access (cors.ts): SITE_URL (the allowed origin) and the optional CORS_ALLOWED_ORIGINS.
 *
 * Responses: 204 deleted; 400 invalid_body; 401 missing_token, invalid_token, invalid_credentials; 403
 * anonymous_not_allowed, no_email_account; 405 method_not_allowed; 429 rate_limited; 500 internal, not_configured.
 * Every response carries the CORS headers; OPTIONS is 204. Logs carry outcome codes only.
 */

import { deleteAccountDeps, readDeleteAccountConfig } from "./clients.ts";
import { allowedOrigins, withCors } from "./cors.ts";
import { handleDeleteAccount, json, type LogEntry } from "./account.ts";

const log = (entry: LogEntry): void => {
  console.log(JSON.stringify(entry));
};

Deno.serve((req) => {
  const allowed = allowedOrigins(Deno.env.get("SITE_URL"), Deno.env.get("CORS_ALLOWED_ORIGINS"));
  return withCors(req, allowed, async (request) => {
    const config = readDeleteAccountConfig((key) => Deno.env.get(key));
    if (config === null) {
      log({ event: "delete_failed", reason: "not_configured" });
      return json({ error: "not_configured" }, 500);
    }
    try {
      return await handleDeleteAccount(request, deleteAccountDeps(config, log));
    } catch {
      // A transport fault of an Auth or RPC call: the message is not logged, the client gets a generic 500.
      log({ event: "delete_failed", reason: "transport" });
      return json({ error: "internal" }, 500);
    }
  });
});
