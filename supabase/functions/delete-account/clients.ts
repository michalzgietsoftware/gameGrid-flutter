// Supabase access for delete-account (S134), over plain fetch (no supabase-js import, so the tests need no network).
// Calls: Auth user (verify the caller's token, anon key), the RPC note_account_deletion_attempt (service role), Auth
// password grant (a temporary session, anon key), Auth logout with scope=global (the caller's token), and the admin
// user delete (service role, hard delete). Errors carry a status, never a response body or a credential.

import type { CallerUser, DeleteAccountDeps, PasswordOutcome } from "./account.ts";

export interface DeleteAccountConfig {
  supabaseUrl: string;
  anonKey: string;
  serviceKey: string;
}

/** The three values the Edge runtime provides. Returns null when any is missing (the function then refuses). */
export function readDeleteAccountConfig(env: (key: string) => string | undefined): DeleteAccountConfig | null {
  const supabaseUrl = (env("SUPABASE_URL") ?? "").trim();
  const anonKey = (env("SUPABASE_ANON_KEY") ?? "").trim();
  const serviceKey = (env("SUPABASE_SERVICE_ROLE_KEY") ?? "").trim();
  if (!supabaseUrl || !anonKey || !serviceKey) return null;
  return { supabaseUrl: supabaseUrl.replace(/\/+$/, ""), anonKey, serviceKey };
}

export function authenticateWith(config: DeleteAccountConfig, fetchImpl: typeof fetch = fetch) {
  return async (accessToken: string): Promise<CallerUser | null> => {
    const response = await fetchImpl(`${config.supabaseUrl}/auth/v1/user`, {
      headers: { apikey: config.anonKey, Authorization: `Bearer ${accessToken}` },
    });
    if (response.status === 401 || response.status === 403) return null;
    if (!response.ok) throw new Error(`auth_failed_${response.status}`);
    const user = (await response.json()) as { id?: unknown; email?: unknown; is_anonymous?: unknown };
    if (typeof user.id !== "string") return null;
    return {
      id: user.id,
      email: typeof user.email === "string" ? user.email : null,
      isAnonymous: user.is_anonymous === true,
    };
  };
}

export function consumeAttemptWith(config: DeleteAccountConfig, fetchImpl: typeof fetch = fetch) {
  return async (userId: string): Promise<boolean> => {
    const response = await fetchImpl(`${config.supabaseUrl}/rest/v1/rpc/note_account_deletion_attempt`, {
      method: "POST",
      headers: {
        apikey: config.serviceKey,
        Authorization: `Bearer ${config.serviceKey}`,
        "Content-Type": "application/json",
      },
      body: JSON.stringify({ p_user: userId }),
    });
    if (!response.ok) throw new Error(`rpc_note_account_deletion_attempt_failed_${response.status}`);
    const allowed = (await response.json()) as unknown;
    if (typeof allowed !== "boolean") throw new Error("rpc_unexpected_shape");
    return allowed;
  };
}

export function checkPasswordWith(config: DeleteAccountConfig, fetchImpl: typeof fetch = fetch) {
  return async (email: string, password: string): Promise<PasswordOutcome> => {
    const response = await fetchImpl(`${config.supabaseUrl}/auth/v1/token?grant_type=password`, {
      method: "POST",
      headers: { apikey: config.anonKey, "Content-Type": "application/json" },
      body: JSON.stringify({ email, password }),
    });
    if (response.status === 429) return { code: "rate_limited" };
    if (response.status === 400 || response.status === 401 || response.status === 403) {
      return { code: "invalid_credentials" };
    }
    if (!response.ok) throw new Error(`auth_password_failed_${response.status}`);
    const session = (await response.json()) as { access_token?: unknown };
    if (typeof session.access_token !== "string") throw new Error("auth_unexpected_shape");
    return { code: "ok", accessToken: session.access_token };
  };
}

/** Same call as supabase-js auth.admin.signOut(jwt, 'global'): the user's own token, scope global. */
export function revokeSessionsWith(config: DeleteAccountConfig, fetchImpl: typeof fetch = fetch) {
  return async (accessToken: string): Promise<void> => {
    const response = await fetchImpl(`${config.supabaseUrl}/auth/v1/logout?scope=global`, {
      method: "POST",
      headers: { apikey: config.serviceKey, Authorization: `Bearer ${accessToken}` },
    });
    // 401 or 403: the session is already gone (a global sign-out revokes the temporary session too), so there is
    // nothing left to revoke. Any other failure is a fault.
    if (response.status === 401 || response.status === 403) return;
    if (!response.ok) throw new Error(`auth_logout_failed_${response.status}`);
  };
}

/** Same call as supabase-js auth.admin.deleteUser(id) with the default hard delete (should_soft_delete false). */
export function deleteUserWith(config: DeleteAccountConfig, fetchImpl: typeof fetch = fetch) {
  return async (userId: string): Promise<void> => {
    const response = await fetchImpl(`${config.supabaseUrl}/auth/v1/admin/users/${encodeURIComponent(userId)}`, {
      method: "DELETE",
      headers: {
        apikey: config.serviceKey,
        Authorization: `Bearer ${config.serviceKey}`,
        "Content-Type": "application/json",
      },
      body: JSON.stringify({ should_soft_delete: false }),
    });
    if (!response.ok) throw new Error(`auth_admin_delete_failed_${response.status}`);
  };
}

/** The dependencies the handler needs, built from the config. */
export function deleteAccountDeps(
  config: DeleteAccountConfig,
  log: DeleteAccountDeps["log"],
  fetchImpl: typeof fetch = fetch,
): DeleteAccountDeps {
  return {
    authenticate: authenticateWith(config, fetchImpl),
    consumeAttempt: consumeAttemptWith(config, fetchImpl),
    checkPassword: checkPasswordWith(config, fetchImpl),
    revokeSessions: revokeSessionsWith(config, fetchImpl),
    deleteUser: deleteUserWith(config, fetchImpl),
    log,
  };
}
