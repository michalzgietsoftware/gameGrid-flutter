/**
 * Supabase Edge Function: invite-member (S60).
 *
 * POST {league_id, email, role} with the caller's access token (Authorization: Bearer). The function verifies
 * the caller with Supabase Auth, creates the invitation through create_league_invitation (service role, one
 * transaction with the S104 outbox row for the e-mail) and answers 200 {invitation_id}. The e-mail is sent later
 * by the email-worker function; the link is built by its template (SITE_URL/invitations/<token>).
 *
 * Environment (provided by the Edge runtime, never in the repo): SUPABASE_URL, SUPABASE_ANON_KEY,
 * SUPABASE_SERVICE_ROLE_KEY. Missing values refuse every call (500 not_configured).
 *
 * Responses: 200 created; 400 invalid_body, invalid_league_id, invalid_email, invalid_role, role_not_grantable;
 * 401 unauthorized; 403 not_league_admin; 405 method_not_allowed; 409 already_member, duplicate_pending;
 * 429 rate_limited; 500 internal, not_configured. Logs carry outcome codes only.
 */

import { inviteDeps, readInviteConfig } from "./clients.ts";
import { handleInvite, json, type LogEntry } from "./invite.ts";

const log = (entry: LogEntry): void => {
  console.log(JSON.stringify(entry));
};

Deno.serve(async (req) => {
  const config = readInviteConfig((key) => Deno.env.get(key));
  if (config === null) {
    log({ event: "invite_failed", reason: "not_configured" });
    return json({ error: "not_configured" }, 500);
  }
  return await handleInvite(req, inviteDeps(config, log));
});
