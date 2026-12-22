// Deno tests for delete-account (S134). No network: injected dependencies and a fake fetch.
// Run from the repo root: `deno test supabase/functions/delete-account/`.

import { handleDeleteAccount, type CallerUser, type DeleteAccountDeps, type LogEntry, type PasswordOutcome } from "./account.ts";
import {
  authenticateWith,
  checkPasswordWith,
  consumeAttemptWith,
  deleteUserWith,
  readDeleteAccountConfig,
  revokeSessionsWith,
  type DeleteAccountConfig,
} from "./clients.ts";
import { allowedOrigins, withCors } from "./cors.ts";

const USER = "11111111-aaaa-4bbb-8ccc-222222222222";
const EMAIL = "del-user@example.test";
const GOOD_JWT = "good.jwt.value";
const TEMP_JWT = "temp.session.value";
const PASSWORD = "Correct-Horse-9";
const APP = "http://127.0.0.1:3000";
const FOREIGN = "https://evil.example.test";
const SUPABASE_URL = "https://project.example.test";
const ANON = "anon-key-value";
const SERVICE = "service-key-value";
const CONFIG: DeleteAccountConfig = { supabaseUrl: SUPABASE_URL, anonKey: ANON, serviceKey: SERVICE };

// ---------- helpers ----------

function eq<T>(actual: T, expected: T, message: string): void {
  const a = JSON.stringify(actual);
  const b = JSON.stringify(expected);
  if (a !== b) throw new Error(`${message}: expected ${b}, got ${a}`);
}

function ok(condition: boolean, message: string): void {
  if (!condition) throw new Error(message);
}

function request(body: unknown, opts: { auth?: string | null; method?: string; raw?: string } = {}): Request {
  const headers: Record<string, string> = { "Content-Type": "application/json" };
  const auth = opts.auth === undefined ? `Bearer ${GOOD_JWT}` : opts.auth;
  if (auth !== null) headers.Authorization = auth;
  const init: RequestInit = { method: opts.method ?? "POST", headers };
  if (opts.method !== "GET") init.body = opts.raw ?? JSON.stringify(body);
  return new Request("http://localhost/delete-account", init);
}

const VALID = { password: PASSWORD };

interface Scenario {
  caller?: CallerUser | null;
  attemptAllowed?: boolean;
  password?: PasswordOutcome;
  revokeFails?: boolean;
  deleteFails?: boolean;
  authFails?: boolean;
}

interface Harness {
  deps: DeleteAccountDeps;
  /** Ordered record of the dependency calls, for the ordering assertions. */
  events: string[];
  logs: LogEntry[];
  /** Every value the handler handed to a dependency, for the no-leak assertion. */
  seen: string[];
}

function harness(s: Scenario = {}): Harness {
  const events: string[] = [];
  const logs: LogEntry[] = [];
  const seen: string[] = [];
  const caller: CallerUser | null = s.caller === undefined ? { id: USER, email: EMAIL, isAnonymous: false } : s.caller;
  const deps: DeleteAccountDeps = {
    authenticate: async (token) => {
      events.push("authenticate");
      seen.push(token);
      if (s.authFails) throw new Error("connect failed to auth at 10.0.0.9");
      return token === GOOD_JWT ? caller : null;
    },
    consumeAttempt: async (userId) => {
      events.push("consumeAttempt");
      seen.push(userId);
      return s.attemptAllowed ?? true;
    },
    checkPassword: async (email, password) => {
      events.push("checkPassword");
      seen.push(email, password);
      return s.password ?? { code: "ok", accessToken: TEMP_JWT };
    },
    revokeSessions: async (token) => {
      events.push(`revokeSessions:${token === GOOD_JWT ? "caller" : token === TEMP_JWT ? "temp" : "other"}`);
      seen.push(token);
      if (s.revokeFails) throw new Error("logout failed with a secret detail");
    },
    deleteUser: async (userId) => {
      events.push("deleteUser");
      seen.push(userId);
      if (s.deleteFails) throw new Error("admin delete failed with a secret detail");
    },
    log: (entry) => logs.push(entry),
  };
  return { deps, events, logs, seen };
}

async function statusOf(deps: DeleteAccountDeps, req: Request): Promise<{ status: number; body: Record<string, unknown> }> {
  const res = await handleDeleteAccount(req, deps);
  const text = await res.text();
  return { status: res.status, body: text === "" ? {} : JSON.parse(text) };
}

/** A fake fetch that records every call and answers with the given response. */
function fakeFetch(
  answer: (url: string, init: RequestInit) => Response,
): { fetchImpl: typeof fetch; calls: Array<{ url: string; method: string; headers: Record<string, string>; body: string }> } {
  const calls: Array<{ url: string; method: string; headers: Record<string, string>; body: string }> = [];
  const fetchImpl = (async (input: string | URL | Request, init?: RequestInit) => {
    const url = String(input);
    const headers = (init?.headers ?? {}) as Record<string, string>;
    calls.push({ url, method: init?.method ?? "GET", headers, body: typeof init?.body === "string" ? init.body : "" });
    return answer(url, init ?? {});
  }) as typeof fetch;
  return { fetchImpl, calls };
}

function jsonResponse(body: unknown, status = 200): Response {
  return new Response(JSON.stringify(body), { status, headers: { "Content-Type": "application/json" } });
}

// ---------- method, token, caller ----------

Deno.test("GET is refused with 405 and nothing is checked", async () => {
  const h = harness();
  const r = await statusOf(h.deps, request(null, { method: "GET" }));
  eq(r.status, 405, "status");
  eq(r.body.error, "method_not_allowed", "code");
  eq(h.events, [], "no dependency is called");
});

Deno.test("a missing Authorization header is 401 missing_token and nothing is checked", async () => {
  const h = harness();
  const r = await statusOf(h.deps, request(VALID, { auth: null }));
  eq(r.status, 401, "status");
  eq(r.body.error, "missing_token", "code");
  eq(h.events, [], "no dependency is called");
});

Deno.test("a non-bearer Authorization header is 401 invalid_token", async () => {
  const h = harness();
  const r = await statusOf(h.deps, request(VALID, { auth: "Basic abc" }));
  eq(r.status, 401, "status");
  eq(r.body.error, "invalid_token", "code");
  eq(h.events, [], "no dependency is called");
});

Deno.test("an invalid or expired token is 401 invalid_token and no password is checked", async () => {
  const h = harness();
  const r = await statusOf(h.deps, request(VALID, { auth: "Bearer not.a.valid.token" }));
  eq(r.status, 401, "status");
  eq(r.body.error, "invalid_token", "code");
  eq(h.events, ["authenticate"], "only the token is verified");
});

Deno.test("an anonymous account is 403 anonymous_not_allowed and nothing is counted or checked", async () => {
  const h = harness({ caller: { id: USER, email: null, isAnonymous: true } });
  const r = await statusOf(h.deps, request(VALID));
  eq(r.status, 403, "status");
  eq(r.body.error, "anonymous_not_allowed", "code");
  eq(h.events, ["authenticate"], "no attempt is counted, no password is checked, nothing is deleted");
});

Deno.test("an account without an e-mail is 403 no_email_account", async () => {
  const h = harness({ caller: { id: USER, email: null, isAnonymous: false } });
  const r = await statusOf(h.deps, request(VALID));
  eq(r.status, 403, "status");
  eq(r.body.error, "no_email_account", "code");
  eq(h.events, ["authenticate"], "nothing else is called");
});

// ---------- body ----------

Deno.test("a body that is not JSON, not an object or without a string password is 400 invalid_body", async () => {
  for (const raw of ["not json", "[]", "null", "{}", JSON.stringify({ password: 12 }), JSON.stringify({ password: "" })]) {
    const h = harness();
    const r = await statusOf(h.deps, request(null, { raw }));
    eq(r.status, 400, `status for ${raw}`);
    eq(r.body.error, "invalid_body", `code for ${raw}`);
    ok(!h.events.includes("consumeAttempt"), `no attempt is counted for ${raw}`);
    ok(!h.events.includes("checkPassword"), `no password is checked for ${raw}`);
  }
});

// ---------- rate limit ----------

Deno.test("the rate limit is checked before the password: 429 rate_limited and no password check", async () => {
  const h = harness({ attemptAllowed: false });
  const r = await statusOf(h.deps, request(VALID));
  eq(r.status, 429, "status");
  eq(r.body.error, "rate_limited", "code");
  eq(h.events, ["authenticate", "consumeAttempt"], "the password is never checked and nothing is signed out or deleted");
});

// ---------- password ----------

Deno.test("a wrong password is 401 invalid_credentials and deleteUser is NOT called", async () => {
  const h = harness({ password: { code: "invalid_credentials" } });
  const r = await statusOf(h.deps, request(VALID));
  eq(r.status, 401, "status");
  eq(r.body.error, "invalid_credentials", "code");
  ok(!h.events.includes("deleteUser"), "deleteUser is not called");
  ok(!h.events.some((e) => e.startsWith("revokeSessions")), "no session is revoked");
});

Deno.test("Auth refusing the sign-in with a rate limit is 429 rate_limited and nothing is deleted", async () => {
  const h = harness({ password: { code: "rate_limited" } });
  const r = await statusOf(h.deps, request(VALID));
  eq(r.status, 429, "status");
  eq(r.body.error, "rate_limited", "code");
  ok(!h.events.includes("deleteUser"), "deleteUser is not called");
});

Deno.test("the password is checked for the caller's own e-mail", async () => {
  const h = harness();
  await statusOf(h.deps, request(VALID));
  ok(h.seen.includes(EMAIL), "the caller's e-mail is the one checked");
});

// ---------- success ----------

Deno.test("success is 204 with the global sign-out before the hard delete, and the temporary session is signed out", async () => {
  const h = harness();
  const res = await handleDeleteAccount(request(VALID), h.deps);
  eq(res.status, 204, "status");
  eq(await res.text(), "", "no body");
  eq(
    h.events,
    [
      "authenticate",
      "consumeAttempt",
      "checkPassword",
      "revokeSessions:caller",
      "revokeSessions:temp",
      "deleteUser",
    ],
    "order of the calls",
  );
  ok(h.seen.includes(USER), "deleteUser gets the verified user id");
});

Deno.test("success without a temporary session still signs out the caller and deletes", async () => {
  const h = harness({ password: { code: "ok" } });
  const res = await handleDeleteAccount(request(VALID), h.deps);
  eq(res.status, 204, "status");
  eq(h.events.slice(-2), ["revokeSessions:caller", "deleteUser"], "caller sign-out, then delete");
});

Deno.test("a failed global sign-out is 500 internal and the user is NOT deleted", async () => {
  const h = harness({ revokeFails: true });
  const r = await statusOf(h.deps, request(VALID));
  eq(r.status, 500, "status");
  eq(r.body.error, "internal", "code");
  ok(!h.events.includes("deleteUser"), "deleteUser is not called");
});

Deno.test("a failed hard delete is 500 internal with no detail in the response", async () => {
  const h = harness({ deleteFails: true });
  const r = await statusOf(h.deps, request(VALID));
  eq(r.status, 500, "status");
  eq(r.body.error, "internal", "code");
});

Deno.test("a transport failure of the token check propagates to the wrapper (500 internal there)", async () => {
  const h = harness({ authFails: true });
  let thrown = false;
  try {
    await handleDeleteAccount(request(VALID), h.deps);
  } catch {
    thrown = true;
  }
  ok(thrown, "the handler does not swallow the fault; the entry point answers 500");
});

// ---------- logs and secrets ----------

Deno.test("logs carry outcome codes only: no token, no password, no e-mail, no id", async () => {
  for (const s of [{}, { password: { code: "invalid_credentials" } as PasswordOutcome }, { attemptAllowed: false }]) {
    const h = harness(s);
    await statusOf(h.deps, request(VALID));
    const logged = JSON.stringify(h.logs);
    for (const secret of [GOOD_JWT, TEMP_JWT, PASSWORD, EMAIL, USER]) {
      ok(!logged.includes(secret), `the log does not contain ${secret.slice(0, 6)}...`);
    }
  }
});

// ---------- clients (fake fetch, no network) ----------

Deno.test("readDeleteAccountConfig refuses when any of the three values is missing", () => {
  const full: Record<string, string> = {
    SUPABASE_URL: `${SUPABASE_URL}/`,
    SUPABASE_ANON_KEY: ANON,
    SUPABASE_SERVICE_ROLE_KEY: SERVICE,
  };
  const config = readDeleteAccountConfig((key) => full[key]);
  eq(config, { supabaseUrl: SUPABASE_URL, anonKey: ANON, serviceKey: SERVICE }, "trailing slash removed");
  for (const key of Object.keys(full)) {
    const partial = { ...full, [key]: "  " };
    eq(readDeleteAccountConfig((k) => partial[k]), null, `refused without ${key}`);
  }
});

Deno.test("authenticateWith reads the user with the bearer token and the anon key", async () => {
  const { fetchImpl, calls } = fakeFetch(() =>
    jsonResponse({ id: USER, email: EMAIL, is_anonymous: false }),
  );
  const user = await authenticateWith(CONFIG, fetchImpl)(GOOD_JWT);
  eq(user, { id: USER, email: EMAIL, isAnonymous: false }, "the user");
  eq(calls[0].url, `${SUPABASE_URL}/auth/v1/user`, "the Auth user endpoint");
  eq(calls[0].headers.Authorization, `Bearer ${GOOD_JWT}`, "the caller's token");
  eq(calls[0].headers.apikey, ANON, "the anon key, never the service key");
});

Deno.test("authenticateWith maps 401 to null and a missing e-mail to null", async () => {
  const refused = fakeFetch(() => jsonResponse({ msg: "invalid" }, 401));
  eq(await authenticateWith(CONFIG, refused.fetchImpl)("x"), null, "401 is no user");
  const anonymous = fakeFetch(() => jsonResponse({ id: USER, email: "", is_anonymous: true }));
  const user = await authenticateWith(CONFIG, anonymous.fetchImpl)("x");
  eq(user, { id: USER, email: "", isAnonymous: true }, "anonymous user kept for the handler to refuse");
  const other = fakeFetch(() => jsonResponse({ id: USER }));
  eq(await authenticateWith(CONFIG, other.fetchImpl)("x"), { id: USER, email: null, isAnonymous: false }, "no e-mail is null");
});

Deno.test("consumeAttemptWith calls the RPC with the service role and reads a boolean", async () => {
  const allowed = fakeFetch(() => jsonResponse(true));
  eq(await consumeAttemptWith(CONFIG, allowed.fetchImpl)(USER), true, "true is allowed");
  eq(allowed.calls[0].url, `${SUPABASE_URL}/rest/v1/rpc/note_account_deletion_attempt`, "the RPC endpoint");
  eq(allowed.calls[0].headers.Authorization, `Bearer ${SERVICE}`, "service role for the rate limit");
  eq(JSON.parse(allowed.calls[0].body), { p_user: USER }, "the user id as p_user");
  const refused = fakeFetch(() => jsonResponse(false));
  eq(await consumeAttemptWith(CONFIG, refused.fetchImpl)(USER), false, "false is refused");
  const broken = fakeFetch(() => jsonResponse({ message: "x" }, 500));
  let thrown = false;
  try {
    await consumeAttemptWith(CONFIG, broken.fetchImpl)(USER);
  } catch {
    thrown = true;
  }
  ok(thrown, "a failed RPC throws (the entry point answers 500)");
});

Deno.test("checkPasswordWith: 200 is ok with the temporary token, 400 is invalid, 429 is rate limited", async () => {
  const good = fakeFetch(() => jsonResponse({ access_token: TEMP_JWT }));
  eq(await checkPasswordWith(CONFIG, good.fetchImpl)(EMAIL, PASSWORD), { code: "ok", accessToken: TEMP_JWT }, "ok");
  eq(good.calls[0].url, `${SUPABASE_URL}/auth/v1/token?grant_type=password`, "the password grant");
  eq(good.calls[0].headers.apikey, ANON, "anon key on the sign-in");
  eq(JSON.parse(good.calls[0].body), { email: EMAIL, password: PASSWORD }, "e-mail and password in the body");
  const bad = fakeFetch(() => jsonResponse({ error_code: "invalid_credentials" }, 400));
  eq(await checkPasswordWith(CONFIG, bad.fetchImpl)(EMAIL, PASSWORD), { code: "invalid_credentials" }, "invalid");
  const limited = fakeFetch(() => jsonResponse({}, 429));
  eq(await checkPasswordWith(CONFIG, limited.fetchImpl)(EMAIL, PASSWORD), { code: "rate_limited" }, "rate limited");
  const broken = fakeFetch(() => jsonResponse({}, 500));
  let thrown = false;
  try {
    await checkPasswordWith(CONFIG, broken.fetchImpl)(EMAIL, PASSWORD);
  } catch {
    thrown = true;
  }
  ok(thrown, "a server fault throws");
});

Deno.test("revokeSessionsWith signs out globally with the user's own token", async () => {
  const { fetchImpl, calls } = fakeFetch(() => new Response(null, { status: 204 }));
  await revokeSessionsWith(CONFIG, fetchImpl)(GOOD_JWT);
  eq(calls[0].url, `${SUPABASE_URL}/auth/v1/logout?scope=global`, "scope global");
  eq(calls[0].method, "POST", "POST");
  eq(calls[0].headers.Authorization, `Bearer ${GOOD_JWT}`, "the user's token, as supabase-js admin.signOut does");
});

Deno.test("revokeSessionsWith treats 401 or 403 as an already-revoked session and other failures as faults", async () => {
  for (const status of [401, 403]) {
    const gone = fakeFetch(() => jsonResponse({ error_code: "session_not_found" }, status));
    await revokeSessionsWith(CONFIG, gone.fetchImpl)(TEMP_JWT);
  }
  const broken = fakeFetch(() => jsonResponse({}, 500));
  let thrown = false;
  try {
    await revokeSessionsWith(CONFIG, broken.fetchImpl)(GOOD_JWT);
  } catch {
    thrown = true;
  }
  ok(thrown, "a server fault throws");
});

Deno.test("deleteUserWith hard-deletes the user with the service role (should_soft_delete false)", async () => {
  const { fetchImpl, calls } = fakeFetch(() => jsonResponse({}, 200));
  await deleteUserWith(CONFIG, fetchImpl)(USER);
  eq(calls[0].url, `${SUPABASE_URL}/auth/v1/admin/users/${USER}`, "the admin user endpoint");
  eq(calls[0].method, "DELETE", "DELETE");
  eq(calls[0].headers.Authorization, `Bearer ${SERVICE}`, "service role");
  eq(JSON.parse(calls[0].body), { should_soft_delete: false }, "hard delete, not soft");
});

// ---------- CORS and OPTIONS (the entry point's wrapper) ----------

const ALLOWED = allowedOrigins(APP, undefined);

/** Runs one request through the same wrapper as index.ts, with the handler harness. */
async function viaEntry(req: Request, s: Scenario = {}): Promise<{ res: Response; events: string[] }> {
  const h = harness(s);
  const res = await withCors(req, ALLOWED, (r) => handleDeleteAccount(r, h.deps));
  return { res, events: h.events };
}

Deno.test("OPTIONS is 204 with the CORS headers and the handler is not called", async () => {
  const req = new Request("http://localhost/delete-account", {
    method: "OPTIONS",
    headers: { Origin: APP, "Access-Control-Request-Method": "POST" },
  });
  const { res, events } = await viaEntry(req);
  eq(res.status, 204, "status");
  eq(res.headers.get("Access-Control-Allow-Origin"), APP, "allowed origin");
  eq(res.headers.get("Access-Control-Allow-Methods"), "POST, OPTIONS", "methods");
  ok((res.headers.get("Access-Control-Allow-Headers") ?? "").includes("authorization"), "authorization allowed");
  eq(events, [], "no dependency is called");
});

Deno.test("an allowed origin gets Allow-Origin on every response, the refusals included", async () => {
  const url = "http://localhost/delete-account";
  const json = { "Content-Type": "application/json" };
  const cases: Array<[Request, number]> = [
    [new Request(url, { method: "GET", headers: { Origin: APP } }), 405],
    [new Request(url, { method: "POST", headers: { ...json, Origin: APP }, body: JSON.stringify(VALID) }), 401],
    [
      new Request(url, { method: "POST", headers: { ...json, Origin: APP, Authorization: `Bearer ${GOOD_JWT}` }, body: "not json" }),
      400,
    ],
    [
      new Request(url, { method: "POST", headers: { ...json, Origin: APP, Authorization: `Bearer ${GOOD_JWT}` }, body: JSON.stringify(VALID) }),
      204,
    ],
  ];
  for (const [req, status] of cases) {
    const { res } = await viaEntry(req);
    eq(res.status, status, "status");
    eq(res.headers.get("Access-Control-Allow-Origin"), APP, `Allow-Origin on ${status}`);
    eq(res.headers.get("Vary"), "Origin", `Vary on ${status}`);
  }
});

Deno.test("a foreign origin gets no Allow-Origin header, on the answer or the preflight", async () => {
  const req = request(VALID);
  req.headers.set("Origin", FOREIGN);
  const { res } = await viaEntry(req);
  eq(res.headers.get("Access-Control-Allow-Origin"), null, "no Allow-Origin for a foreign origin");
  const preflight = new Request("http://localhost/delete-account", { method: "OPTIONS", headers: { Origin: FOREIGN } });
  const pre = await viaEntry(preflight);
  eq(pre.res.status, 204, "preflight still 204");
  eq(pre.res.headers.get("Access-Control-Allow-Origin"), null, "no Allow-Origin on the preflight");
});

Deno.test("the allow-list is never a wildcard, and SITE_URL plus CORS_ALLOWED_ORIGINS are both listed", () => {
  eq(allowedOrigins(APP, undefined), [APP], "SITE_URL only");
  eq(allowedOrigins(`${APP}/`, `${FOREIGN}, ,`), [APP, FOREIGN], "trailing slash and empty items dropped");
  ok(!allowedOrigins(APP, undefined).includes("*"), "no wildcard");
});
