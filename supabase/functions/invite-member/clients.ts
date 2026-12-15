// Supabase access for invite-member (S60), over plain fetch (no supabase-js import, so the tests need no network).
// Two calls only: Auth (verify the caller's access token, with the anon key) and the RPC create_league_invitation
// (service role, server side). Errors carry a status or a stable code, never a response body.

import { newInviteToken, type CreateOutcome, type CreateParams, type InviteDeps } from "./invite.ts";

export interface InviteConfig {
  supabaseUrl: string;
  anonKey: string;
  serviceKey: string;
}

/** The three values the Edge runtime provides. Returns null when any is missing (the function then refuses). */
export function readInviteConfig(env: (key: string) => string | undefined): InviteConfig | null {
  const supabaseUrl = (env("SUPABASE_URL") ?? "").trim();
  const anonKey = (env("SUPABASE_ANON_KEY") ?? "").trim();
  const serviceKey = (env("SUPABASE_SERVICE_ROLE_KEY") ?? "").trim();
  if (!supabaseUrl || !anonKey || !serviceKey) return null;
  return { supabaseUrl: supabaseUrl.replace(/\/+$/, ""), anonKey, serviceKey };
}

/** Codes the RPC raises on purpose (fixed strings in the migration). Any other failure is a transport fault. */
const RAISED_CODES = new Set(["not_league_admin", "rate_limited", "role_not_grantable", "invalid_token_input"]);

export function authenticateWith(config: InviteConfig, fetchImpl: typeof fetch = fetch) {
  return async (accessToken: string): Promise<string | null> => {
    const response = await fetchImpl(`${config.supabaseUrl}/auth/v1/user`, {
      headers: { apikey: config.anonKey, Authorization: `Bearer ${accessToken}` },
    });
    if (response.status === 401 || response.status === 403) return null;
    if (!response.ok) throw new Error(`auth_failed_${response.status}`);
    const user = (await response.json()) as { id?: unknown };
    return typeof user.id === "string" ? user.id : null;
  };
}

export function createInvitationWith(config: InviteConfig, fetchImpl: typeof fetch = fetch) {
  return async (params: CreateParams): Promise<CreateOutcome> => {
    const response = await fetchImpl(`${config.supabaseUrl}/rest/v1/rpc/create_league_invitation`, {
      method: "POST",
      headers: {
        apikey: config.serviceKey,
        Authorization: `Bearer ${config.serviceKey}`,
        "Content-Type": "application/json",
      },
      body: JSON.stringify({
        p_league_id: params.leagueId,
        p_invited_by: params.invitedBy,
        p_email: params.email,
        p_role: params.role,
        p_token: params.token,
      }),
    });

    if (response.ok) {
      const rows = (await response.json()) as unknown;
      const row = Array.isArray(rows) ? (rows[0] as { result?: unknown; invitation_id?: unknown }) : undefined;
      if (!row || typeof row.result !== "string") throw new Error("rpc_unexpected_shape");
      return {
        code: row.result,
        invitationId: typeof row.invitation_id === "string" ? row.invitation_id : undefined,
      };
    }

    // A raised refusal carries its fixed message; anything else is reported by status only.
    const error = (await response.json().catch(() => null)) as { message?: unknown } | null;
    const message = typeof error?.message === "string" ? error.message : "";
    if (RAISED_CODES.has(message)) return { code: message };
    throw new Error(`rpc_create_league_invitation_failed_${response.status}`);
  };
}

/** The dependencies the handler needs, built from the config. */
export function inviteDeps(
  config: InviteConfig,
  log: InviteDeps["log"],
  fetchImpl: typeof fetch = fetch,
): InviteDeps {
  return {
    authenticate: authenticateWith(config, fetchImpl),
    createInvitation: createInvitationWith(config, fetchImpl),
    newToken: newInviteToken,
    log,
  };
}
