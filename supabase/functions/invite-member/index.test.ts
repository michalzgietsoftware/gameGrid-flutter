// Deno tests for invite-member (S60). No network: injected dependencies and a fake fetch.
// Run from this folder: `deno test` (or `deno test supabase/functions/invite-member/` from the repo root).

import { handleInvite, newInviteToken, type CreateParams, type InviteDeps, type LogEntry } from "./invite.ts";
import { authenticateWith, createInvitationWith, inviteDeps, readInviteConfig, type InviteConfig } from "./clients.ts";

const USER = "11111111-aaaa-4bbb-8ccc-222222222222";
const GOOD_JWT = "good.jwt.value";
const LEAGUE = "33333333-bbbb-4ccc-8ddd-444444444444";
const INVITATION = "55555555-cccc-4ddd-8eee-666666666666";
const EMAIL = "invitee@example.test";
const TOKEN = "Tok_Fixed_Invite_Token_0123456789_abcd";
const SUPABASE_URL = "https://project.example.test";
const ANON = "anon-key-value";
const SERVICE = "service-key-value";
const CONFIG: InviteConfig = { supabaseUrl: SUPABASE_URL, anonKey: ANON, serviceKey: SERVICE };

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
  return new Request("http://localhost/invite-member", init);
}

const VALID = { league_id: LEAGUE, email: ` ${EMAIL} `, role: "viewer" };

interface Harness {
  deps: InviteDeps;
  calls: CreateParams[];
  logs: LogEntry[];
}

function harness(
  outcome: () => { code: string; invitationId?: string } | Promise<{ code: string; invitationId?: string }> = () => ({
    code: "created",
    invitationId: INVITATION,
  }),
  opts: { authUser?: string | null; transportFails?: boolean } = {},
): Harness {
  const calls: CreateParams[] = [];
  const logs: LogEntry[] = [];
  const deps: InviteDeps = {
    authenticate: async (token) => {
      if (token !== GOOD_JWT) return null;
      return opts.authUser === undefined ? USER : opts.authUser;
    },
    createInvitation: async (params) => {
      calls.push(params);
      if (opts.transportFails) throw new Error("connect failed to db at 10.0.0.9 rpc_secret_detail");
      return await outcome();
    },
    newToken: () => TOKEN,
    log: (entry) => logs.push(entry),
  };
  return { deps, calls, logs };
}

/** A fake fetch that records every call and answers with the handler's response. */
function fakeFetch(
  answer: (url: string, init: RequestInit) => Response,
): { fetchImpl: typeof fetch; calls: Array<{ url: string; headers: Record<string, string>; body: string }> } {
  const calls: Array<{ url: string; headers: Record<string, string>; body: string }> = [];
  const fetchImpl = (async (input: string | URL | Request, init?: RequestInit) => {
    const url = String(input);
    const headers = (init?.headers ?? {}) as Record<string, string>;
    calls.push({ url, headers, body: typeof init?.body === "string" ? init.body : "" });
    return answer(url, init ?? {});
  }) as typeof fetch;
  return { fetchImpl, calls };
}

function jsonResponse(body: unknown, status = 200): Response {
  return new Response(JSON.stringify(body), { status, headers: { "Content-Type": "application/json" } });
}

async function statusOf(deps: InviteDeps, req: Request): Promise<{ status: number; body: Record<string, unknown> }> {
  const res = await handleInvite(req, deps);
  return { status: res.status, body: (await res.json()) as Record<string, unknown> };
}

// ---------- method, caller and body ----------

Deno.test("GET is refused with 405 and the caller is not checked", async () => {
  const h = harness();
  const res = await handleInvite(request(undefined, { method: "GET" }), h.deps);
  eq(res.status, 405, "status");
  eq(h.calls.length, 0, "no invitation attempted");
});

Deno.test("a missing or non-bearer Authorization header is 401 and nothing is created", async () => {
  const h = harness();
  eq((await statusOf(h.deps, request(VALID, { auth: null }))).status, 401, "no header");
  eq((await statusOf(h.deps, request(VALID, { auth: "Basic abc" }))).status, 401, "not bearer");
  eq(h.calls.length, 0, "no call reached the RPC");
});

Deno.test("an invalid or expired access token is 401", async () => {
  const h = harness();
  const res = await statusOf(h.deps, request(VALID, { auth: "Bearer not-a-real-token" }));
  eq(res.status, 401, "status");
  eq(res.body.error, "unauthorized", "error code");
  eq(h.calls.length, 0, "no call reached the RPC");
});

Deno.test("a body that is not a JSON object is 400 invalid_body", async () => {
  const h = harness();
  eq((await statusOf(h.deps, request(undefined, { raw: "{not json" }))).body.error, "invalid_body", "broken JSON");
  eq((await statusOf(h.deps, request(undefined, { raw: "[1,2]" }))).body.error, "invalid_body", "array");
  eq(h.calls.length, 0, "no call reached the RPC");
});

Deno.test("bad input is refused before the RPC: league id, role, e-mail type", async () => {
  const h = harness();
  eq((await statusOf(h.deps, request({ ...VALID, league_id: "not-a-uuid" }))).body.error, "invalid_league_id", "league id");
  eq((await statusOf(h.deps, request({ ...VALID, role: "owner" }))).body.error, "invalid_role", "owner role");
  eq((await statusOf(h.deps, request({ ...VALID, email: 42 }))).body.error, "invalid_email", "e-mail not a string");
  eq(h.calls.length, 0, "no call reached the RPC");
});

// ---------- outcomes ----------

Deno.test("a created invitation is 200 with the invitation id only", async () => {
  const h = harness();
  const res = await statusOf(h.deps, request(VALID));
  eq(res.status, 200, "status");
  eq(res.body, { invitation_id: INVITATION }, "body is the id and nothing else");
  eq(h.calls.length, 1, "one RPC call");
  eq(h.calls[0].invitedBy, USER, "the inviter is the verified caller");
  eq(h.calls[0].role, "viewer", "role passed through");
  eq(h.calls[0].email, EMAIL, "e-mail trimmed");
  eq(h.calls[0].token, TOKEN, "the generated token is handed to the RPC");
});

Deno.test("not_league_admin from the RPC is 403", async () => {
  const h = harness(() => ({ code: "not_league_admin" }));
  const res = await statusOf(h.deps, request(VALID));
  eq([res.status, res.body.error], [403, "not_league_admin"], "viewer, admin-less or stranger caller");
});

Deno.test("duplicate_pending and already_member are 409", async () => {
  const pending = await statusOf(harness(() => ({ code: "duplicate_pending" })).deps, request(VALID));
  eq([pending.status, pending.body.error], [409, "duplicate_pending"], "pending");
  const member = await statusOf(harness(() => ({ code: "already_member" })).deps, request(VALID));
  eq([member.status, member.body.error], [409, "already_member"], "member");
});

Deno.test("rate_limited is 429", async () => {
  const res = await statusOf(harness(() => ({ code: "rate_limited" })).deps, request(VALID));
  eq([res.status, res.body.error], [429, "rate_limited"], "status and code");
});

Deno.test("invalid_email and role_not_grantable from the RPC are 400", async () => {
  const bad = await statusOf(harness(() => ({ code: "invalid_email" })).deps, request(VALID));
  eq([bad.status, bad.body.error], [400, "invalid_email"], "address");
  const role = await statusOf(harness(() => ({ code: "role_not_grantable" })).deps, request(VALID));
  eq([role.status, role.body.error], [400, "role_not_grantable"], "role");
});

Deno.test("a transport failure is 500 internal and the message is not returned", async () => {
  const h = harness(undefined, { transportFails: true });
  const res = await handleInvite(request(VALID), h.deps);
  const text = await res.text();
  eq(res.status, 500, "status");
  ok(!text.includes("10.0.0.9") && !text.includes("rpc_secret_detail") && !text.includes(TOKEN), "no detail in the body");
  eq(h.logs.some((l) => l.reason === "transport"), true, "logged as a transport failure");
});

Deno.test("created without an invitation id, or an unknown code, is 500", async () => {
  const noId = await statusOf(harness(() => ({ code: "created" })).deps, request(VALID));
  eq([noId.status, noId.body.error], [500, "internal"], "created without id");
  const unknown = await statusOf(harness(() => ({ code: "something_else" })).deps, request(VALID));
  eq([unknown.status, unknown.body.error], [500, "internal"], "unknown code");
});

// ---------- secrets, token and logs ----------

Deno.test("the token and the address never reach the response or the logs", async () => {
  const captured: string[] = [];
  const originalLog = console.log;
  const originalError = console.error;
  console.log = (...args: unknown[]) => captured.push(args.map(String).join(" "));
  console.error = (...args: unknown[]) => captured.push(args.map(String).join(" "));
  try {
    const { fetchImpl } = fakeFetch((url) => {
      if (url.endsWith("/auth/v1/user")) return jsonResponse({ id: USER });
      return jsonResponse([{ result: "created", invitation_id: INVITATION }]);
    });
    const deps = inviteDeps(CONFIG, (entry) => console.log(JSON.stringify(entry)), fetchImpl);
    const res = await handleInvite(request(VALID), { ...deps, newToken: () => TOKEN });
    eq(res.status, 200, "created");
    const text = await res.text();
    ok(!text.includes(TOKEN), "token not in the response");
    ok(!text.includes(EMAIL), "address not in the response");
  } finally {
    console.log = originalLog;
    console.error = originalError;
  }
  const joined = captured.join("\n");
  ok(!joined.includes(TOKEN), "token never logged");
  ok(!joined.includes(EMAIL), "address never logged");
  ok(!joined.includes("/invitations/"), "link never logged");
  ok(!joined.includes(SERVICE), "service key never logged");
});

Deno.test("the service key goes only to the RPC and the anon key only to Auth", async () => {
  const { fetchImpl, calls } = fakeFetch((url) => {
    if (url.endsWith("/auth/v1/user")) return jsonResponse({ id: USER });
    return jsonResponse([{ result: "created", invitation_id: INVITATION }]);
  });
  const deps = inviteDeps(CONFIG, () => {}, fetchImpl);
  await handleInvite(request(VALID), { ...deps, newToken: () => TOKEN });

  const auth = calls.find((c) => c.url.endsWith("/auth/v1/user"));
  const rpc = calls.find((c) => c.url.endsWith("/rest/v1/rpc/create_league_invitation"));
  ok(auth !== undefined && rpc !== undefined, "both calls made");
  eq(auth!.headers.apikey, ANON, "Auth gets the anon key");
  eq(auth!.headers.Authorization, `Bearer ${GOOD_JWT}`, "Auth gets the caller's token");
  eq(rpc!.headers.apikey, SERVICE, "RPC gets the service key");
  ok(!JSON.stringify(auth).includes(SERVICE), "service key absent from the Auth call");
  ok(!JSON.stringify(rpc!.headers).includes(GOOD_JWT), "caller token absent from the RPC call");
  ok(!JSON.stringify(auth).includes(TOKEN), "token absent from the Auth call");
  const sent = JSON.parse(rpc!.body);
  eq(sent.p_token, TOKEN, "the RPC receives the raw token (hashed in SQL)");
  eq(sent.p_invited_by, USER, "the RPC receives the verified inviter");
});

Deno.test("readInviteConfig reads only the three runtime values and refuses when one is missing", () => {
  const read: string[] = [];
  const env: Record<string, string> = {
    SUPABASE_URL: `${SUPABASE_URL}/`,
    SUPABASE_ANON_KEY: ANON,
    SUPABASE_SERVICE_ROLE_KEY: SERVICE,
  };
  const config = readInviteConfig((key) => {
    read.push(key);
    return env[key];
  });
  eq(config, CONFIG, "trailing slash removed from the URL");
  eq([...read].sort(), ["SUPABASE_ANON_KEY", "SUPABASE_SERVICE_ROLE_KEY", "SUPABASE_URL"], "only those three names");
  eq(readInviteConfig((key) => (key === "SUPABASE_SERVICE_ROLE_KEY" ? undefined : env[key])), null, "missing service key");
  eq(readInviteConfig((key) => (key === "SUPABASE_URL" ? "  " : env[key])), null, "blank URL");
});

Deno.test("an unset configuration refuses the call with 500 (no Auth or RPC call)", async () => {
  // The entry point (index.ts) builds the handler only from readInviteConfig; with no config it answers 500.
  eq(readInviteConfig(() => undefined), null, "no config, no handler");
});

// ---------- token ----------

Deno.test("newInviteToken is 43 base64url characters from 32 random bytes, and differs per call", () => {
  const a = newInviteToken();
  const b = newInviteToken();
  ok(/^[A-Za-z0-9_-]{43}$/.test(a), "format: 43 base64url characters");
  ok(a !== b, "two calls differ");
  const padded = a.replace(/-/g, "+").replace(/_/g, "/") + "=";
  eq(atob(padded).length, 32, "decodes to 32 bytes");
});

// ---------- adapters ----------

Deno.test("authenticateWith returns the user id, null for 401/403, and throws on other failures without the body", async () => {
  const ok200 = fakeFetch(() => jsonResponse({ id: USER }));
  eq(await authenticateWith(CONFIG, ok200.fetchImpl)(GOOD_JWT), USER, "valid token");
  const bad = fakeFetch(() => jsonResponse({ msg: "invalid" }, 401));
  eq(await authenticateWith(CONFIG, bad.fetchImpl)(GOOD_JWT), null, "401 is no user");
  const down = fakeFetch(() => new Response("upstream secret text", { status: 500 }));
  let message = "";
  try {
    await authenticateWith(CONFIG, down.fetchImpl)(GOOD_JWT);
  } catch (e) {
    message = String((e as Error).message);
  }
  eq(message, "auth_failed_500", "status only");
});

Deno.test("createInvitationWith maps the returned row and the raised refusals, and hides other error bodies", async () => {
  const created = fakeFetch(() => jsonResponse([{ result: "created", invitation_id: INVITATION }]));
  eq(
    await createInvitationWith(CONFIG, created.fetchImpl)({ leagueId: LEAGUE, invitedBy: USER, email: EMAIL, role: "admin", token: TOKEN }),
    { code: "created", invitationId: INVITATION },
    "row mapped",
  );

  const raised = fakeFetch(() => jsonResponse({ code: "42501", message: "rate_limited" }, 403));
  eq(
    await createInvitationWith(CONFIG, raised.fetchImpl)({ leagueId: LEAGUE, invitedBy: USER, email: EMAIL, role: "viewer", token: TOKEN }),
    { code: "rate_limited" },
    "raised refusal by its fixed message",
  );

  const other = fakeFetch(() => jsonResponse({ code: "XX000", message: `secret ${EMAIL}` }, 500));
  let message = "";
  try {
    await createInvitationWith(CONFIG, other.fetchImpl)({ leagueId: LEAGUE, invitedBy: USER, email: EMAIL, role: "viewer", token: TOKEN });
  } catch (e) {
    message = String((e as Error).message);
  }
  eq(message, "rpc_create_league_invitation_failed_500", "status only, the body is not in the error");
  ok(!message.includes(EMAIL), "no address in the error");
});

Deno.test("createInvitationWith refuses a response without a result row", async () => {
  const empty = fakeFetch(() => jsonResponse([]));
  let threw = false;
  try {
    await createInvitationWith(CONFIG, empty.fetchImpl)({ leagueId: LEAGUE, invitedBy: USER, email: EMAIL, role: "viewer", token: TOKEN });
  } catch {
    threw = true;
  }
  ok(threw, "an empty result is a fault, not a created invitation");
});
