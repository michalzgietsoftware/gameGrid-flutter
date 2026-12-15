// Deno tests for the CORS layer of invite-member (S61). No network: handleInvite gets fake dependencies.
// Run with `deno test supabase/functions/invite-member/` from the repo root.

import { allowedOrigins, corsHeaders, withCors } from "./cors.ts";
import { handleInvite, type InviteDeps } from "./invite.ts";

const APP = "http://127.0.0.1:3000";
const FOREIGN = "https://evil.example.test";
const LEAGUE = "33333333-bbbb-4ccc-8ddd-444444444444";
const TOKEN = "Tok_Fixed_Invite_Token_0123456789_abcd";
const EMAIL = "invitee@example.test";
const GOOD_JWT = "good.jwt.value";
const ALLOWED = [APP];

function eq<T>(actual: T, expected: T, message: string): void {
  const a = JSON.stringify(actual);
  const b = JSON.stringify(expected);
  if (a !== b) throw new Error(`${message}: expected ${b}, got ${a}`);
}

function ok(condition: boolean, message: string): void {
  if (!condition) throw new Error(message);
}

interface Scenario {
  /** What the fake RPC answers: a code, or "transport" for a thrown failure. */
  outcome: string;
  authUser?: string | null;
}

/** Runs one request through withCors and handleInvite with fake dependencies. */
async function call(
  method: string,
  origin: string | null,
  scenario: Scenario,
  body: unknown = { league_id: LEAGUE, email: EMAIL, role: "viewer" },
  auth: string | null = `Bearer ${GOOD_JWT}`,
): Promise<Response> {
  const headers: Record<string, string> = { "Content-Type": "application/json" };
  if (origin !== null) headers.Origin = origin;
  if (auth !== null) headers.Authorization = auth;
  const init: RequestInit = { method, headers };
  if (method !== "GET" && method !== "OPTIONS") init.body = JSON.stringify(body);
  const req = new Request("http://localhost/invite-member", init);

  const deps: InviteDeps = {
    authenticate: async (token) => {
      if (token !== GOOD_JWT) return null;
      return scenario.authUser === undefined ? "user-1" : scenario.authUser;
    },
    createInvitation: async () => {
      if (scenario.outcome === "transport") throw new Error("boom: secret detail");
      return scenario.outcome === "created"
        ? { code: "created", invitationId: "inv-1" }
        : { code: scenario.outcome };
    },
    newToken: () => TOKEN,
    log: () => {},
  };
  return await withCors(req, ALLOWED, (r) => handleInvite(r, deps));
}

function assertCorsHeaders(res: Response, origin: string | null, label: string): void {
  eq(res.headers.get("Access-Control-Allow-Headers"), "authorization, apikey, content-type, x-client-info", `${label} allow-headers`);
  eq(res.headers.get("Access-Control-Allow-Methods"), "POST, OPTIONS", `${label} allow-methods`);
  eq(res.headers.get("Vary"), "Origin", `${label} vary`);
  const allowOrigin = res.headers.get("Access-Control-Allow-Origin");
  if (origin === APP) {
    eq(allowOrigin, APP, `${label} allow-origin for the app`);
  } else {
    eq(allowOrigin, null, `${label} allow-origin for a foreign or missing origin`);
  }
}

// ---------- allow-list ----------

Deno.test("allowedOrigins takes SITE_URL and the comma list, trims and drops empty and duplicate values", () => {
  eq(allowedOrigins(APP, undefined), [APP], "SITE_URL only");
  eq(allowedOrigins(" http://localhost:3000/ ", " , http://127.0.0.1:3000 ,"), ["http://localhost:3000", APP], "extra list");
  eq(allowedOrigins(undefined, undefined), [], "nothing set: no origin is allowed");
  eq(allowedOrigins(APP, APP), [APP], "duplicate kept once");
});

Deno.test("the allowed origin is never a wildcard", () => {
  const headers = corsHeaders("https://anything.example.test", ["*"]);
  eq(headers.get("Access-Control-Allow-Origin"), null, "a literal * entry does not match a real origin");
  ok(corsHeaders(APP, ALLOWED).get("Access-Control-Allow-Origin") !== "*", "never *");
});

// ---------- preflight ----------

Deno.test("a preflight from the app is 204 with an empty body and the CORS headers", async () => {
  const res = await call("OPTIONS", APP, { outcome: "created" });
  eq(res.status, 204, "preflight status");
  eq(await res.text(), "", "preflight body");
  assertCorsHeaders(res, APP, "preflight");
});

Deno.test("a preflight from a foreign origin is 204 without an allow-origin header", async () => {
  const res = await call("OPTIONS", FOREIGN, { outcome: "created" });
  eq(res.status, 204, "preflight status");
  assertCorsHeaders(res, FOREIGN, "preflight foreign");
});

Deno.test("a preflight never reaches the handler (no Auth or RPC call)", async () => {
  let touched = false;
  const req = new Request("http://localhost/invite-member", { method: "OPTIONS", headers: { Origin: APP } });
  const res = await withCors(req, ALLOWED, async () => {
    touched = true;
    return new Response("x", { status: 200 });
  });
  eq(touched, false, "handler not called");
  eq(res.status, 204, "status");
});

// ---------- every response carries the headers ----------

const CASES: Array<{ name: string; method: string; scenario: Scenario; body?: unknown; auth?: string | null; status: number }> = [
  { name: "200 created", method: "POST", scenario: { outcome: "created" }, status: 200 },
  { name: "400 invalid_role", method: "POST", scenario: { outcome: "created" }, body: { league_id: LEAGUE, email: EMAIL, role: "owner" }, status: 400 },
  { name: "401 no token", method: "POST", scenario: { outcome: "created" }, auth: null, status: 401 },
  { name: "401 bad token", method: "POST", scenario: { outcome: "created", authUser: null }, auth: "Bearer nope", status: 401 },
  { name: "403 not_league_admin", method: "POST", scenario: { outcome: "not_league_admin" }, status: 403 },
  { name: "409 duplicate_pending", method: "POST", scenario: { outcome: "duplicate_pending" }, status: 409 },
  { name: "429 rate_limited", method: "POST", scenario: { outcome: "rate_limited" }, status: 429 },
  { name: "500 transport", method: "POST", scenario: { outcome: "transport" }, status: 500 },
  { name: "405 GET", method: "GET", scenario: { outcome: "created" }, status: 405 },
];

for (const c of CASES) {
  Deno.test(`${c.name} carries the CORS headers for the app origin`, async () => {
    const res = await call(c.method, APP, c.scenario, c.body, c.auth === undefined ? `Bearer ${GOOD_JWT}` : c.auth);
    eq(res.status, c.status, "status");
    assertCorsHeaders(res, APP, c.name);
  });

  Deno.test(`${c.name} from a foreign origin gets no allow-origin header`, async () => {
    const res = await call(c.method, FOREIGN, c.scenario, c.body, c.auth === undefined ? `Bearer ${GOOD_JWT}` : c.auth);
    eq(res.status, c.status, "status is unchanged by the origin");
    assertCorsHeaders(res, FOREIGN, `${c.name} foreign`);
  });
}

Deno.test("a request without an Origin header is answered as before, with Vary and no allow-origin", async () => {
  const res = await call("POST", null, { outcome: "created" });
  eq(res.status, 200, "status");
  eq(res.headers.get("Access-Control-Allow-Origin"), null, "no origin, no allow-origin");
  eq(res.headers.get("Vary"), "Origin", "vary");
});

Deno.test("the CORS headers do not leak the token, the address or the invitation id into the answers", async () => {
  const res = await call("POST", APP, { outcome: "created" });
  const text = await res.text();
  ok(!text.includes(TOKEN), "raw token absent from the body");
  ok(!text.includes(EMAIL), "address absent from the body");
  for (const [, value] of res.headers) {
    ok(!value.includes(TOKEN) && !value.includes(GOOD_JWT), "no token in any header");
  }
});

Deno.test("a 500 from a transport fault does not return the fault message, with CORS headers", async () => {
  const res = await call("POST", APP, { outcome: "transport" });
  const text = await res.text();
  ok(!text.includes("secret detail"), "fault message not returned");
  eq(JSON.parse(text), { error: "internal" }, "body");
  assertCorsHeaders(res, APP, "500 body");
});
