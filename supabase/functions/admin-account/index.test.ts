// Deno tests for admin-account (S144). No network: injected dependencies and a fake fetch.
// Run from the repo root: `deno test supabase/functions/admin-account/`.

import {
  type AdminAccountDeps,
  handleAdminAccount,
  type LogEntry,
  type ResetOutcome,
  type TargetUser,
} from "./account.ts";
import {
  type AdminAccountConfig,
  authenticateWith,
  consumeAttemptWith,
  getUserWith,
  isPlatformAdminWith,
  readAdminAccountConfig,
  sendPasswordResetWith,
  writeLogWith,
} from "./clients.ts";
import { allowedOrigins, withCors } from "./cors.ts";

const ADMIN = "11111111-aaaa-4bbb-8ccc-222222222222";
const TARGET = "33333333-aaaa-4bbb-8ccc-444444444444";
const TARGET_EMAIL = "target.user@example.test";
const NEW_EMAIL = "new.address@example.test";
const GOOD_JWT = "good.jwt.value";
const APP = "http://127.0.0.1:3000";
const FOREIGN = "https://evil.example.test";
const ANON = "anon-key-value";
const SERVICE = "service-key-value";
const CONFIG: AdminAccountConfig = {
  supabaseUrl: "https://project.example.test",
  anonKey: ANON,
  serviceKey: SERVICE,
  siteUrl: APP,
};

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
  return new Request("http://localhost/admin-account", init);
}

const RESET = { action: "send_password_reset", user_id: TARGET };
const CHANGE = { action: "change_email", user_id: TARGET, email: NEW_EMAIL };

interface Scenario {
  caller?: boolean;
  admin?: boolean;
  attemptAllowed?: boolean;
  target?: TargetUser | null;
  reset?: ResetOutcome;
  logFails?: boolean;
}

interface Harness {
  deps: AdminAccountDeps;
  /** Ordered record of the dependency calls, for the ordering assertions. */
  events: string[];
  logs: LogEntry[];
  audit: Array<{ action: string; admin: string; target: string; details: Record<string, string> }>;
  /** Addresses handed to the mail call. */
  sent: string[];
}

function harness(s: Scenario = {}): Harness {
  const events: string[] = [];
  const logs: LogEntry[] = [];
  const audit: Harness["audit"] = [];
  const sent: string[] = [];
  const target: TargetUser | null = s.target === undefined ? { id: TARGET, email: TARGET_EMAIL } : s.target;
  const deps: AdminAccountDeps = {
    authenticate: async (token) => {
      events.push("authenticate");
      return token === GOOD_JWT && s.caller !== false ? { id: ADMIN } : null;
    },
    isPlatformAdmin: async () => {
      events.push("isPlatformAdmin");
      return s.admin ?? true;
    },
    consumeAttempt: async () => {
      events.push("consumeAttempt");
      return s.attemptAllowed ?? true;
    },
    getUser: async () => {
      events.push("getUser");
      return target;
    },
    sendPasswordReset: async (email) => {
      events.push("sendPasswordReset");
      sent.push(email);
      return s.reset ?? "ok";
    },
    writeLog: async (action, admin, targetId, details) => {
      events.push("writeLog");
      if (s.logFails) throw new Error("rpc failed with a secret detail");
      audit.push({ action, admin, target: targetId, details });
    },
    log: (entry) => logs.push(entry),
  };
  return { deps, events, logs, audit, sent };
}

async function statusOf(deps: AdminAccountDeps, req: Request): Promise<{ status: number; body: Record<string, unknown> }> {
  const res = await handleAdminAccount(req, deps);
  const text = await res.text();
  return { status: res.status, body: text === "" ? {} : JSON.parse(text) };
}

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

// ---------- method, token, admin ----------

Deno.test("GET is refused with 405 and nothing is checked", async () => {
  const h = harness();
  const r = await statusOf(h.deps, request(null, { method: "GET" }));
  eq(r.status, 405, "status");
  eq(r.body.error, "method_not_allowed", "code");
  eq(h.events, [], "no dependency is called");
});

Deno.test("a missing Authorization header is 401 missing_token before any call", async () => {
  const h = harness();
  const r = await statusOf(h.deps, request(RESET, { auth: null }));
  eq(r.status, 401, "status");
  eq(r.body.error, "missing_token", "code");
  eq(h.events, [], "no dependency is called");
});

Deno.test("a blank Authorization header is 401 missing_token", async () => {
  const h = harness();
  const r = await statusOf(h.deps, request(RESET, { auth: "" }));
  eq(r.status, 401, "status");
  eq(r.body.error, "missing_token", "code");
  eq(h.events, [], "no dependency is called");
});

Deno.test("a non-bearer header is 401 invalid_token", async () => {
  const h = harness();
  const r = await statusOf(h.deps, request(RESET, { auth: "Basic abc" }));
  eq(r.status, 401, "status");
  eq(r.body.error, "invalid_token", "code");
  eq(h.events, [], "no dependency is called");
});

Deno.test("a header with a second word or no space after Bearer is 401 invalid_token", async () => {
  for (const auth of ["Bearer a b", "Bearera", `Bearer${GOOD_JWT}`]) {
    const h = harness();
    const r = await statusOf(h.deps, request(RESET, { auth }));
    eq(r.status, 401, `status for ${auth}`);
    eq(r.body.error, "invalid_token", `code for ${auth}`);
    eq(h.events, [], `no dependency is called for ${auth}`);
  }
});

Deno.test("an invalid token is 401 invalid_token and no admin check or service-role call follows", async () => {
  const h = harness({ caller: false });
  const r = await statusOf(h.deps, request(RESET));
  eq(r.status, 401, "status");
  eq(r.body.error, "invalid_token", "code");
  eq(h.events, ["authenticate"], "only the token is verified");
});

Deno.test("a signed-in non-admin is 403 not_admin before any service-role call, for a reset and a refused action", async () => {
  for (const body of [RESET, CHANGE]) {
    const h = harness({ admin: false });
    const r = await statusOf(h.deps, request(body));
    eq(r.status, 403, "status");
    eq(r.body.error, "not_admin", "code");
    eq(h.events, ["authenticate", "isPlatformAdmin"], "no attempt is counted, nothing is read, sent, changed or logged");
  }
});

// ---------- body ----------

Deno.test("a bad body is 400 invalid_body and nothing is counted", async () => {
  const raws = [
    "not json",
    "[]",
    "null",
    "{}",
    JSON.stringify({ action: "delete", user_id: TARGET }),
    JSON.stringify({ action: "send_password_reset" }),
    JSON.stringify({ action: "send_password_reset", user_id: "not-a-uuid" }),
    JSON.stringify({ action: "send_password_reset", user_id: `${TARGET}x` }),
    JSON.stringify({ action: "send_password_reset", user_id: `x${TARGET}` }),
    JSON.stringify({ action: "change_email", user_id: TARGET, email: NEW_EMAIL }),
    JSON.stringify({ action: "change_email", user_id: TARGET }),
  ];
  for (const raw of raws) {
    const h = harness();
    const r = await statusOf(h.deps, request(null, { raw }));
    eq(r.status, 400, `status for ${raw}`);
    eq(r.body.error, "invalid_body", `code for ${raw}`);
    ok(!h.events.includes("consumeAttempt"), `no attempt is counted for ${raw}`);
    ok(!h.events.includes("getUser"), `nothing is read for ${raw}`);
  }
});

// ---------- rate limit ----------

Deno.test("the rate limit answers 429 rate_limited before the target is read", async () => {
  const h = harness({ attemptAllowed: false });
  const r = await statusOf(h.deps, request(RESET));
  eq(r.status, 429, "status");
  eq(r.body.error, "rate_limited", "code");
  eq(h.events, ["authenticate", "isPlatformAdmin", "consumeAttempt"], "nothing else is called");
});

// ---------- target ----------

Deno.test("an unknown account is 404 no_user", async () => {
  const h = harness({ target: null });
  const r = await statusOf(h.deps, request(RESET));
  eq(r.status, 404, "status");
  eq(r.body.error, "no_user", "code");
  ok(!h.events.includes("sendPasswordReset"), "nothing is done");
  ok(!h.events.includes("writeLog"), "nothing is logged");
});

Deno.test("the system and archive accounts are 404 no_user, with nothing read or done", async () => {
  for (const id of ["00000000-0000-0000-0000-000000000001", "00000000-0000-0000-0000-000000000002"]) {
    const h = harness();
    const r = await statusOf(h.deps, request({ ...RESET, user_id: id }));
    eq(r.status, 404, "status");
    eq(r.body.error, "no_user", "code");
    eq(h.events, ["authenticate", "isPlatformAdmin", "consumeAttempt"], "the account is not read");
  }
});

// ---------- send_password_reset ----------

Deno.test("send_password_reset mails the target's address, logs it and answers 204", async () => {
  const h = harness();
  const r = await statusOf(h.deps, request(RESET));
  eq(r.status, 204, "status");
  eq(h.events, ["authenticate", "isPlatformAdmin", "consumeAttempt", "getUser", "sendPasswordReset", "writeLog"], "order");
  eq(h.sent, [TARGET_EMAIL], "the mail goes to the account's own address");
  eq(h.audit, [{ action: "password_reset_sent", admin: ADMIN, target: TARGET, details: {} }], "the audit row");
});

Deno.test("send_password_reset for an account without an e-mail is 409 no_email", async () => {
  for (const email of [null, ""]) {
    const h = harness({ target: { id: TARGET, email } });
    const r = await statusOf(h.deps, request(RESET));
    eq(r.status, 409, "status");
    eq(r.body.error, "no_email", "code");
    ok(!h.events.includes("sendPasswordReset"), "no mail is sent");
    ok(!h.events.includes("writeLog"), "nothing is logged");
  }
});

Deno.test("send_password_reset: Auth refusing the mail is 429 rate_limited and is not logged as sent", async () => {
  const h = harness({ reset: "rate_limited" });
  const r = await statusOf(h.deps, request(RESET));
  eq(r.status, 429, "status");
  eq(r.body.error, "rate_limited", "code");
  ok(!h.events.includes("writeLog"), "nothing is logged");
});

// ---------- change_email (removed by S169, decision 0025) ----------

Deno.test("change_email is refused with 400 invalid_body and changes no account", async () => {
  const h = harness();
  const r = await statusOf(h.deps, request(CHANGE));
  eq(r.status, 400, "status");
  eq(r.body.error, "invalid_body", "code");
  eq(h.events, ["authenticate", "isPlatformAdmin"], "nothing is counted, read, sent or logged");
  eq(h.sent, [], "no address is handed on");
  eq(h.audit, [], "nothing is logged");
});

Deno.test("an upper-case user id is accepted (the UUID check is case-insensitive)", async () => {
  const h = harness();
  const r = await statusOf(h.deps, request({ ...RESET, user_id: TARGET.toUpperCase() }));
  eq(r.status, 204, "status");
});

Deno.test("a failed audit write answers 500 internal", async () => {
  for (const body of [RESET]) {
    const h = harness({ logFails: true });
    const r = await statusOf(h.deps, request(body));
    eq(r.status, 500, "status");
    eq(r.body.error, "internal", "code");
  }
});

// ---------- logs ----------

Deno.test("the function's own logs carry no address, token or id", async () => {
  const everything: LogEntry[] = [];
  for (const [body, scenario] of [
    [RESET, {}],
    [CHANGE, {}],
    [{ ...RESET, user_id: "00000000-0000-0000-0000-000000000001" }, {}],
    [RESET, { logFails: true }],
    [CHANGE, { admin: false }],
  ] as Array<[unknown, Scenario]>) {
    const h = harness(scenario);
    await statusOf(h.deps, request(body));
    everything.push(...h.logs);
  }
  ok(everything.length > 0, "something was logged");
  const text = JSON.stringify(everything);
  for (const secret of [TARGET_EMAIL, NEW_EMAIL, "example.test", GOOD_JWT, ADMIN, TARGET, "secret detail"]) {
    ok(!text.includes(secret), `the logs do not contain ${secret}`);
  }
});

// ---------- clients over a fake fetch ----------

Deno.test("readAdminAccountConfig needs all four values and trims slashes", () => {
  const env = (m: Record<string, string>) => (key: string) => m[key];
  const full = {
    SUPABASE_URL: "https://p.example.test/",
    SUPABASE_ANON_KEY: "a",
    SUPABASE_SERVICE_ROLE_KEY: "s",
    SITE_URL: "https://app.example.test/",
  };
  eq(readAdminAccountConfig(env(full)), {
    supabaseUrl: "https://p.example.test",
    anonKey: "a",
    serviceKey: "s",
    siteUrl: "https://app.example.test",
  }, "config");
  for (const key of Object.keys(full)) {
    const partial: Record<string, string> = { ...full };
    delete partial[key];
    eq(readAdminAccountConfig(env(partial)), null, `missing ${key}`);
  }
});

Deno.test("authenticate: the user endpoint with the anon key and the caller's token; 401 is null", async () => {
  const good = fakeFetch(() => jsonResponse({ id: ADMIN }));
  eq(await authenticateWith(CONFIG, good.fetchImpl)(GOOD_JWT), { id: ADMIN }, "caller");
  eq(good.calls[0].url, "https://project.example.test/auth/v1/user", "url");
  eq(good.calls[0].headers.apikey, ANON, "anon key");
  eq(good.calls[0].headers.Authorization, `Bearer ${GOOD_JWT}`, "caller token");
  const bad = fakeFetch(() => jsonResponse({}, 401));
  eq(await authenticateWith(CONFIG, bad.fetchImpl)("x"), null, "invalid");
  // The real Auth answers 403 bad_jwt or session_not_found for a garbage token or a signed-out session.
  const gone = fakeFetch(() => jsonResponse({ error_code: "session_not_found" }, 403));
  eq(await authenticateWith(CONFIG, gone.fetchImpl)("x"), null, "session gone");
  const fault = fakeFetch(() => jsonResponse({}, 500));
  let threw = false;
  try {
    await authenticateWith(CONFIG, fault.fetchImpl)("x");
  } catch {
    threw = true;
  }
  ok(threw, "an Auth fault throws");
});

Deno.test("isPlatformAdmin: the RPC with the anon key and the caller's token, never the service key", async () => {
  const f = fakeFetch(() => jsonResponse(true));
  eq(await isPlatformAdminWith(CONFIG, f.fetchImpl)(GOOD_JWT), true, "admin");
  eq(f.calls[0].url, "https://project.example.test/rest/v1/rpc/is_platform_admin", "url");
  eq(f.calls[0].headers.apikey, ANON, "anon key");
  eq(f.calls[0].headers.Authorization, `Bearer ${GOOD_JWT}`, "caller token");
  const no = fakeFetch(() => jsonResponse(false));
  eq(await isPlatformAdminWith(CONFIG, no.fetchImpl)(GOOD_JWT), false, "not admin");
});

Deno.test("consumeAttempt, getUser and writeLog use the service role", async () => {
  const f = fakeFetch((url) => (url.endsWith("note_admin_action_attempt") ? jsonResponse(false) : jsonResponse({ id: TARGET, email: TARGET_EMAIL })));
  eq(await consumeAttemptWith(CONFIG, f.fetchImpl)(ADMIN), false, "limit reached");
  eq(await getUserWith(CONFIG, f.fetchImpl)(TARGET), { id: TARGET, email: TARGET_EMAIL }, "target");
  const g = fakeFetch(() => new Response(null, { status: 204 }));
  await writeLogWith(CONFIG, g.fetchImpl)("password_reset_sent", ADMIN, TARGET, {});
  for (const call of [...f.calls, ...g.calls]) {
    eq(call.headers.apikey, SERVICE, `service key for ${call.url}`);
    eq(call.headers.Authorization, `Bearer ${SERVICE}`, `service bearer for ${call.url}`);
  }
  eq(JSON.parse(g.calls[0].body), { p_action: "password_reset_sent", p_target: TARGET, p_details: {}, p_actor: ADMIN }, "log body");
  const missing = fakeFetch(() => jsonResponse({}, 404));
  eq(await getUserWith(CONFIG, missing.fetchImpl)(TARGET), null, "404 is no account");
});

Deno.test("writeLog and consumeAttempt throw on a non-OK answer (a missing RPC must not look like success)", async () => {
  const f = fakeFetch(() => new Response("{}", { status: 404 }));
  for (const call of [
    () => writeLogWith(CONFIG, f.fetchImpl)("password_reset_sent", ADMIN, TARGET, {}),
    () => consumeAttemptWith(CONFIG, f.fetchImpl)(ADMIN),
  ]) {
    let threw = false;
    try {
      await call();
    } catch {
      threw = true;
    }
    ok(threw, "a 404 throws");
  }
});

Deno.test("sendPasswordReset posts to /recover with the S15 redirect and the anon key", async () => {
  const f = fakeFetch(() => jsonResponse({}));
  eq(await sendPasswordResetWith(CONFIG, f.fetchImpl)(TARGET_EMAIL), "ok", "sent");
  eq(f.calls[0].url, `https://project.example.test/auth/v1/recover?redirect_to=${encodeURIComponent(`${APP}/auth/callback`)}`, "url");
  eq(f.calls[0].headers.apikey, ANON, "anon key");
  eq(JSON.parse(f.calls[0].body), { email: TARGET_EMAIL }, "body");
  const limited = fakeFetch(() => jsonResponse({}, 429));
  eq(await sendPasswordResetWith(CONFIG, limited.fetchImpl)(TARGET_EMAIL), "rate_limited", "limited");
});

// ---------- CORS ----------

Deno.test("CORS: a listed origin gets the headers, a foreign one does not, OPTIONS is 204", async () => {
  const allowed = allowedOrigins(APP, undefined);
  const preflight = await withCors(
    new Request("http://localhost/admin-account", { method: "OPTIONS", headers: { Origin: APP } }),
    allowed,
    () => Promise.reject(new Error("not called")),
  );
  eq(preflight.status, 204, "preflight");
  eq(preflight.headers.get("Access-Control-Allow-Origin"), APP, "allow-origin");
  const foreign = await withCors(
    new Request("http://localhost/admin-account", { method: "POST", headers: { Origin: FOREIGN } }),
    allowed,
    () => Promise.resolve(new Response(null, { status: 204 })),
  );
  eq(foreign.headers.get("Access-Control-Allow-Origin"), null, "foreign origin");
});
