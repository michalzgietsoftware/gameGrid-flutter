// Supabase access for admin-account (S144), over plain fetch (no supabase-js import, so the tests need no network).
// Calls: Auth user (verify the caller's token, anon key), the RPC is_platform_admin (the caller's token, anon key),
// the RPCs note_admin_action_attempt, admin_email_in_use, admin_log and admin_end_user_sessions (service role), the admin user read and
// update (service role), and the recovery mail (anon key). Errors carry a status, never a response body or a
// credential.

import type { AdminAccountDeps, AuthOutcome, CallerUser, ResetOutcome, TargetUser } from "./account.ts";

export interface AdminAccountConfig {
  supabaseUrl: string;
  anonKey: string;
  serviceKey: string;
  /** SITE_URL without a trailing slash: the origin of the recovery redirect. */
  siteUrl: string;
}

/** The values the Edge runtime provides, plus SITE_URL. Returns null when any is missing (the function refuses). */
export function readAdminAccountConfig(env: (key: string) => string | undefined): AdminAccountConfig | null {
  const supabaseUrl = (env("SUPABASE_URL") ?? "").trim();
  const anonKey = (env("SUPABASE_ANON_KEY") ?? "").trim();
  const serviceKey = (env("SUPABASE_SERVICE_ROLE_KEY") ?? "").trim();
  const siteUrl = (env("SITE_URL") ?? "").trim();
  if (!supabaseUrl || !anonKey || !serviceKey || !siteUrl) return null;
  return {
    supabaseUrl: supabaseUrl.replace(/\/+$/, ""),
    anonKey,
    serviceKey,
    siteUrl: siteUrl.replace(/\/+$/, ""),
  };
}

/** The recovery redirect of the app (S15): the callback that the Auth allow-list holds (docs/auth-redirect-urls.md). */
export function recoveryRedirect(config: AdminAccountConfig): string {
  return `${config.siteUrl}/auth/callback`;
}

function serviceHeaders(config: AdminAccountConfig): Record<string, string> {
  return {
    apikey: config.serviceKey,
    Authorization: `Bearer ${config.serviceKey}`,
    "Content-Type": "application/json",
  };
}

export function authenticateWith(config: AdminAccountConfig, fetchImpl: typeof fetch = fetch) {
  return async (accessToken: string): Promise<CallerUser | null> => {
    const response = await fetchImpl(`${config.supabaseUrl}/auth/v1/user`, {
      headers: { apikey: config.anonKey, Authorization: `Bearer ${accessToken}` },
    });
    if (response.status === 401 || response.status === 403) return null;
    if (!response.ok) throw new Error(`auth_failed_${response.status}`);
    const user = (await response.json()) as { id?: unknown };
    return typeof user.id === "string" ? { id: user.id } : null;
  };
}

export function isPlatformAdminWith(config: AdminAccountConfig, fetchImpl: typeof fetch = fetch) {
  return async (accessToken: string): Promise<boolean> => {
    const response = await fetchImpl(`${config.supabaseUrl}/rest/v1/rpc/is_platform_admin`, {
      method: "POST",
      headers: {
        apikey: config.anonKey,
        Authorization: `Bearer ${accessToken}`,
        "Content-Type": "application/json",
      },
      body: "{}",
    });
    if (!response.ok) throw new Error(`rpc_is_platform_admin_failed_${response.status}`);
    return (await response.json()) === true;
  };
}

export function consumeAttemptWith(config: AdminAccountConfig, fetchImpl: typeof fetch = fetch) {
  return async (adminId: string): Promise<boolean> => {
    const response = await fetchImpl(`${config.supabaseUrl}/rest/v1/rpc/note_admin_action_attempt`, {
      method: "POST",
      headers: serviceHeaders(config),
      body: JSON.stringify({ p_user: adminId }),
    });
    if (!response.ok) throw new Error(`rpc_note_admin_action_attempt_failed_${response.status}`);
    const allowed = (await response.json()) as unknown;
    if (typeof allowed !== "boolean") throw new Error("rpc_unexpected_shape");
    return allowed;
  };
}

/** Same call as supabase-js auth.admin.getUserById(id). A 404 is a missing account. */
export function getUserWith(config: AdminAccountConfig, fetchImpl: typeof fetch = fetch) {
  return async (userId: string): Promise<TargetUser | null> => {
    const response = await fetchImpl(`${config.supabaseUrl}/auth/v1/admin/users/${encodeURIComponent(userId)}`, {
      headers: serviceHeaders(config),
    });
    if (response.status === 404) return null;
    if (!response.ok) throw new Error(`auth_admin_get_failed_${response.status}`);
    const user = (await response.json()) as { id?: unknown; email?: unknown };
    if (typeof user.id !== "string") throw new Error("auth_unexpected_shape");
    return { id: user.id, email: typeof user.email === "string" ? user.email : null };
  };
}

/** Same call as supabase-js auth.resetPasswordForEmail(email, { redirectTo }): POST /recover?redirect_to=. */
export function sendPasswordResetWith(config: AdminAccountConfig, fetchImpl: typeof fetch = fetch) {
  return async (email: string): Promise<ResetOutcome> => {
    const url = `${config.supabaseUrl}/auth/v1/recover?redirect_to=${encodeURIComponent(recoveryRedirect(config))}`;
    const response = await fetchImpl(url, {
      method: "POST",
      headers: { apikey: config.anonKey, "Content-Type": "application/json" },
      body: JSON.stringify({ email }),
    });
    if (response.status === 429) return "rate_limited";
    if (!response.ok) throw new Error(`auth_recover_failed_${response.status}`);
    return "ok";
  };
}

/** Same call as supabase-js auth.admin.updateUserById(id, { email, email_confirm: true }). Answers: 409, or 422 with
 *  the code email_exists, for an address of another account (the local Auth answers 500 for a duplicate, so the
 *  handler asks emailInUse first); 429 rate limited; any other 400 or 422 is an address Auth refuses. */
export function updateEmailWith(config: AdminAccountConfig, fetchImpl: typeof fetch = fetch) {
  return async (userId: string, email: string): Promise<AuthOutcome> => {
    const response = await fetchImpl(`${config.supabaseUrl}/auth/v1/admin/users/${encodeURIComponent(userId)}`, {
      method: "PUT",
      headers: serviceHeaders(config),
      body: JSON.stringify({ email, email_confirm: true }),
    });
    if (response.ok) return "ok";
    if (response.status === 409) return "email_taken";
    if (response.status === 429) return "rate_limited";
    if (response.status === 422 || response.status === 400) {
      const answer = (await response.json().catch(() => ({}))) as { error_code?: unknown };
      return answer.error_code === "email_exists" ? "email_taken" : "invalid_email";
    }
    throw new Error(`auth_admin_update_failed_${response.status}`);
  };
}

/** The address is used by another account (service role RPC admin_email_in_use). */
export function emailInUseWith(config: AdminAccountConfig, fetchImpl: typeof fetch = fetch) {
  return async (email: string, exceptUserId: string): Promise<boolean> => {
    const response = await fetchImpl(`${config.supabaseUrl}/rest/v1/rpc/admin_email_in_use`, {
      method: "POST",
      headers: serviceHeaders(config),
      body: JSON.stringify({ p_email: email, p_except: exceptUserId }),
    });
    if (!response.ok) throw new Error(`rpc_admin_email_in_use_failed_${response.status}`);
    const used = (await response.json()) as unknown;
    if (typeof used !== "boolean") throw new Error("rpc_unexpected_shape");
    return used;
  };
}

export function endSessionsWith(config: AdminAccountConfig, fetchImpl: typeof fetch = fetch) {
  return async (userId: string): Promise<void> => {
    const response = await fetchImpl(`${config.supabaseUrl}/rest/v1/rpc/admin_end_user_sessions`, {
      method: "POST",
      headers: serviceHeaders(config),
      body: JSON.stringify({ p_user: userId }),
    });
    if (!response.ok) throw new Error(`rpc_admin_end_user_sessions_failed_${response.status}`);
  };
}

export function writeLogWith(config: AdminAccountConfig, fetchImpl: typeof fetch = fetch) {
  return async (
    action: string,
    adminId: string,
    targetId: string,
    details: Record<string, string>,
  ): Promise<void> => {
    const response = await fetchImpl(`${config.supabaseUrl}/rest/v1/rpc/admin_log`, {
      method: "POST",
      headers: serviceHeaders(config),
      body: JSON.stringify({ p_action: action, p_target: targetId, p_details: details, p_actor: adminId }),
    });
    if (!response.ok) throw new Error(`rpc_admin_log_failed_${response.status}`);
  };
}

/** The dependencies the handler needs, built from the config. */
export function adminAccountDeps(
  config: AdminAccountConfig,
  log: AdminAccountDeps["log"],
  fetchImpl: typeof fetch = fetch,
): AdminAccountDeps {
  return {
    authenticate: authenticateWith(config, fetchImpl),
    isPlatformAdmin: isPlatformAdminWith(config, fetchImpl),
    consumeAttempt: consumeAttemptWith(config, fetchImpl),
    getUser: getUserWith(config, fetchImpl),
    sendPasswordReset: sendPasswordResetWith(config, fetchImpl),
    emailInUse: emailInUseWith(config, fetchImpl),
    updateEmail: updateEmailWith(config, fetchImpl),
    endSessions: endSessionsWith(config, fetchImpl),
    writeLog: writeLogWith(config, fetchImpl),
    log,
  };
}
