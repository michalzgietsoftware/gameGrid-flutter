// The admin-account request handler (S144, S169: the only action is send_password_reset; the e-mail change was
// removed by decision 0025). Pure apart from the injected dependencies, so the Deno tests run it
// without a network. Order: method, caller (bearer token verified by Supabase Auth), platform_admin check with the
// caller's own token, body, rate limit, then the service-role work (read the target, act, log). Nothing that uses the
// service-role key runs before the caller is a verified platform admin and the body is valid.
//
// Logs carry outcome codes only: never an address, a token or an id.

export type LogEntry = Record<string, string | number | boolean>;

export interface CallerUser {
  id: string;
}

export interface TargetUser {
  id: string;
  email: string | null;
}

/** The recovery mail: `ok` or `rate_limited` (Auth itself refused the mail). */
export type ResetOutcome = "ok" | "rate_limited";

export interface AdminAccountDeps {
  /** Returns the caller when the access token is valid, or null when it is missing, invalid or expired. */
  authenticate(accessToken: string): Promise<CallerUser | null>;
  /** is_platform_admin() with the caller's own token (anon key client). */
  isPlatformAdmin(accessToken: string): Promise<boolean>;
  /** Records one action (note_admin_action_attempt). False means the limit of the admin is reached. */
  consumeAttempt(adminId: string): Promise<boolean>;
  /** Reads the account (service role), or null when there is none. */
  getUser(userId: string): Promise<TargetUser | null>;
  /** Sends the Supabase Auth recovery mail with the S15 redirect. */
  sendPasswordReset(email: string): Promise<ResetOutcome>;
  /** Writes admin_log with the admin as the actor. Throws on a transport failure. */
  writeLog(
    action: string,
    adminId: string,
    targetId: string,
    details: Record<string, string>,
  ): Promise<void>;
  log(entry: LogEntry): void;
}

export function json(body: unknown, status: number): Response {
  return new Response(JSON.stringify(body), {
    status,
    headers: { "Content-Type": "application/json" },
  });
}

const UUID = /^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$/i;

/** The structural system and archive accounts: never a target, like in the S143 search. The source of truth is
 *  public.is_system_user (20260101000400_system_users_guard.sql); keep this list in step with it. */
const SYSTEM_USERS = new Set(["00000000-0000-0000-0000-000000000001", "00000000-0000-0000-0000-000000000002"]);

export async function handleAdminAccount(req: Request, deps: AdminAccountDeps): Promise<Response> {
  if (req.method !== "POST") {
    return json({ error: "method_not_allowed" }, 405);
  }

  const header = req.headers.get("Authorization");
  if (header === null || header.trim() === "") {
    return refuse(deps, 401, "missing_token");
  }
  const accessToken = bearerToken(header);
  if (accessToken === null) {
    return refuse(deps, 401, "invalid_token");
  }
  const caller = await deps.authenticate(accessToken);
  if (caller === null) {
    return refuse(deps, 401, "invalid_token");
  }
  if (!(await deps.isPlatformAdmin(accessToken))) {
    return refuse(deps, 403, "not_admin");
  }

  let body: unknown;
  try {
    body = await req.json();
  } catch {
    return refuse(deps, 400, "invalid_body");
  }
  if (typeof body !== "object" || body === null || Array.isArray(body)) {
    return refuse(deps, 400, "invalid_body");
  }
  const fields = body as Record<string, unknown>;
  const action = fields.action;
  const userId = fields.user_id;
  if (action !== "send_password_reset") {
    return refuse(deps, 400, "invalid_body");
  }
  if (typeof userId !== "string" || !UUID.test(userId)) {
    return refuse(deps, 400, "invalid_body");
  }

  if (!(await deps.consumeAttempt(caller.id))) {
    return refuse(deps, 429, "rate_limited");
  }

  const target = SYSTEM_USERS.has(userId.toLowerCase()) ? null : await deps.getUser(userId);
  if (target === null) {
    return refuse(deps, 404, "no_user");
  }

  return await sendReset(deps, caller.id, target);
}

async function sendReset(deps: AdminAccountDeps, adminId: string, target: TargetUser): Promise<Response> {
  if (target.email === null || target.email === "") {
    return refuse(deps, 409, "no_email");
  }
  const outcome = await deps.sendPasswordReset(target.email);
  if (outcome !== "ok") {
    return refuse(deps, 429, "rate_limited");
  }
  if (!(await logAction(deps, "password_reset_sent", adminId, target.id, {}))) {
    return json({ error: "internal" }, 500);
  }
  deps.log({ event: "admin_account_result", action: "send_password_reset", outcome: "sent" });
  return new Response(null, { status: 204 });
}

async function logAction(
  deps: AdminAccountDeps,
  action: string,
  adminId: string,
  targetId: string,
  details: Record<string, string>,
): Promise<boolean> {
  try {
    await deps.writeLog(action, adminId, targetId, details);
    return true;
  } catch {
    deps.log({ event: "admin_account_failed", action, reason: "audit_log" });
    return false;
  }
}

function refuse(deps: AdminAccountDeps, status: number, code: string): Response {
  deps.log({ event: "admin_account_result", outcome: code, status });
  return json({ error: code }, status);
}

function bearerToken(header: string): string | null {
  const match = /^Bearer\s+(\S+)$/.exec(header.trim());
  return match ? match[1] : null;
}
