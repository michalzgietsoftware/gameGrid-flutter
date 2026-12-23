// The delete-account request handler (S134). Pure apart from the injected dependencies, so the Deno tests run it
// without a network. Order: method, caller (bearer token verified by Supabase Auth), caller kind (anonymous and
// e-mail-less accounts refused), body, rate limit (before any password check), password re-check, global sign-out,
// hard delete of the auth user.
//
// The password is checked with a temporary session of the caller's own e-mail; that session is signed out again
// with the rest. Nothing is deleted before the password is right, and a failed sign-out stops the flow before the
// delete. Logs carry the outcome code only: never an address, a token, a password or an id.

export type LogEntry = Record<string, string | number | boolean>;

export interface CallerUser {
  id: string;
  email: string | null;
  isAnonymous: boolean;
}

/** `code` is ok (the password is right; `accessToken` is the temporary session, to sign out), invalid_credentials
 *  (wrong password) or rate_limited (Auth itself refused the sign-in). */
export interface PasswordOutcome {
  code: "ok" | "invalid_credentials" | "rate_limited";
  accessToken?: string;
}

export interface DeleteAccountDeps {
  /** Returns the caller when the access token is valid, or null when it is missing, invalid or expired. */
  authenticate(accessToken: string): Promise<CallerUser | null>;
  /** Records one attempt (note_account_deletion_attempt). False means the limit of the user is reached. */
  consumeAttempt(userId: string): Promise<boolean>;
  /** Signs in with the e-mail and the password, on a fresh session that is not kept anywhere. */
  checkPassword(email: string, password: string): Promise<PasswordOutcome>;
  /** Revokes every session of the user that owns this access token (global scope). Throws on a transport failure. */
  revokeSessions(accessToken: string): Promise<void>;
  /** Hard-deletes the auth user (the rows of the account follow the database rules). Throws on a transport failure. */
  deleteUser(userId: string): Promise<void>;
  log(entry: LogEntry): void;
}

export function json(body: unknown, status: number): Response {
  return new Response(JSON.stringify(body), {
    status,
    headers: { "Content-Type": "application/json" },
  });
}

export async function handleDeleteAccount(req: Request, deps: DeleteAccountDeps): Promise<Response> {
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
  if (caller.isAnonymous) {
    return refuse(deps, 403, "anonymous_not_allowed");
  }
  if (caller.email === null || caller.email === "") {
    return refuse(deps, 403, "no_email_account");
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
  const password = (body as Record<string, unknown>).password;
  if (typeof password !== "string" || password === "") {
    return refuse(deps, 400, "invalid_body");
  }

  // Rate limit first: every attempt that reaches the password check is counted, a refused one is not checked.
  if (!(await deps.consumeAttempt(caller.id))) {
    return refuse(deps, 429, "rate_limited");
  }

  const check = await deps.checkPassword(caller.email, password);
  if (check.code === "invalid_credentials") {
    return refuse(deps, 401, "invalid_credentials");
  }
  if (check.code === "rate_limited") {
    return refuse(deps, 429, "rate_limited");
  }

  try {
    await deps.revokeSessions(accessToken);
  } catch {
    deps.log({ event: "delete_failed", reason: "signout" });
    return json({ error: "internal" }, 500);
  }
  if (check.accessToken !== undefined) {
    // The re-check session was revoked with the global sign-out above; signing it out again is best effort.
    try {
      await deps.revokeSessions(check.accessToken);
    } catch {
      deps.log({ event: "delete_result", outcome: "temp_signout_failed" });
    }
  }

  try {
    await deps.deleteUser(caller.id);
  } catch {
    deps.log({ event: "delete_failed", reason: "transport" });
    return json({ error: "internal" }, 500);
  }

  deps.log({ event: "delete_result", outcome: "deleted" });
  return new Response(null, { status: 204 });
}

function refuse(deps: DeleteAccountDeps, status: number, code: string): Response {
  deps.log({ event: "delete_result", outcome: code, status });
  return json({ error: code }, status);
}

function bearerToken(header: string): string | null {
  const match = /^Bearer\s+(\S+)$/.exec(header.trim());
  return match ? match[1] : null;
}
