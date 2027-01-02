// Deno tests for the email worker (S104). No network: a fake transport, a fake outbox and a fake fetch.
// Run from this folder: `deno test` (or `deno test supabase/functions/email-worker/` from the repo root).

import { BATCH_LIMIT, handleWorkerRequest, secretsMatch, SECRET_HEADER, type LogEntry } from "./worker.ts";
import type { ClaimedEmail, CompleteStatus, OutboxDb } from "./outbox_db.ts";
import { postgrestOutboxDb } from "./outbox_db.ts";
import { isHeaderSafe, isSafeAddress, type EmailTransport, type OutgoingEmail, type SendOutcome } from "./email_transport.ts";
import { buildMessage, deliverSmtp, dotStuff, type SmtpDelivery } from "./smtp_protocol.ts";
import { readSmtpConfig, SmtpTransport } from "./smtp_transport.ts";
import { addressOf } from "./inbucket_transport.ts";
import { payloadProblems, type TemplateDef } from "./templates/common.ts";
import { TEMPLATES } from "./templates/index.ts";

const SECRET = "test-secret-value";
const SITE = "https://app.example.test";
const TOKEN = "abcdefghijklmnop1234";
const MATCH_ID = "11111111-2222-3333-4444-555555555555";

// ---------- test doubles ----------

class FakeTransport implements EmailTransport {
  readonly name = "fake";
  sent: OutgoingEmail[] = [];
  outcome: SendOutcome | ((e: OutgoingEmail) => SendOutcome) = { ok: true };
  throwOnSend = false;
  constructor(private configured = true) {}
  isConfigured(): boolean {
    return this.configured;
  }
  async send(email: OutgoingEmail): Promise<SendOutcome> {
    this.sent.push(email);
    if (this.throwOnSend) throw new Error("boom " + email.to);
    return typeof this.outcome === "function" ? this.outcome(email) : this.outcome;
  }
}

class FakeOutbox implements OutboxDb {
  claimCalls = 0;
  completed: Array<{ id: string; ok: boolean; error: string | null; permanent: boolean }> = [];
  constructor(private rows: ClaimedEmail[] = [], private completeThrows = false) {}
  async claim(limit: number): Promise<ClaimedEmail[]> {
    this.claimCalls += 1;
    if (limit !== BATCH_LIMIT) throw new Error("unexpected limit " + limit);
    return this.rows;
  }
  async complete(id: string, ok: boolean, error: string | null, permanent: boolean): Promise<CompleteStatus> {
    if (this.completeThrows) throw new Error("db down");
    this.completed.push({ id, ok, error, permanent });
    if (ok) return "sent";
    return permanent ? "dead" : "failed";
  }
}

function row(overrides: Partial<ClaimedEmail> = {}): ClaimedEmail {
  return {
    id: "row-1",
    template: "league_invitation",
    locale: "en",
    to: "invitee@example.test",
    payload: { leagueName: "Spring Cup", role: "viewer", token: TOKEN },
    attempts: 1,
    ...overrides,
  };
}

function request(method: string, secret: string | null): Request {
  const headers: Record<string, string> = {};
  if (secret !== null) headers[SECRET_HEADER] = secret;
  return new Request("http://localhost/email-worker", { method, headers });
}

function harness(opts: { secret?: string | undefined; siteUrl?: string | undefined; transport?: FakeTransport; outbox?: FakeOutbox } = {}) {
  const logs: LogEntry[] = [];
  const transport = opts.transport ?? new FakeTransport();
  const outbox = opts.outbox ?? new FakeOutbox([row()]);
  const env = {
    secret: "secret" in opts ? opts.secret : SECRET,
    siteUrl: "siteUrl" in opts ? opts.siteUrl : SITE,
    transport,
    db: outbox,
    log: (entry: LogEntry) => logs.push(entry),
  };
  return { env, transport, outbox, logs };
}

function eq<T>(actual: T, expected: T, message: string): void {
  const a = JSON.stringify(actual);
  const b = JSON.stringify(expected);
  if (a !== b) throw new Error(`${message}: expected ${b}, got ${a}`);
}

function ok(condition: boolean, message: string): void {
  if (!condition) throw new Error(message);
}

// ---------- refusals and configuration ----------

Deno.test("GET is refused with 405 and nothing is claimed", async () => {
  const { env, outbox } = harness();
  const res = await handleWorkerRequest(request("GET", SECRET), env);
  eq(res.status, 405, "status");
  eq(outbox.claimCalls, 0, "claims");
});

Deno.test("unset EMAIL_WORKER_SECRET refuses every call (fail closed)", async () => {
  const { env, outbox, logs } = harness({ secret: undefined });
  const res = await handleWorkerRequest(request("POST", ""), env);
  eq(res.status, 503, "status");
  eq(outbox.claimCalls, 0, "claims");
  eq(logs[0].reason, "secret_not_configured", "log reason");
});

Deno.test("missing or wrong secret header is 401 and nothing is claimed", async () => {
  for (const given of [null, "wrong", SECRET + "x", SECRET.slice(1)]) {
    const { env, outbox } = harness();
    const res = await handleWorkerRequest(request("POST", given), env);
    eq(res.status, 401, `status for ${given}`);
    eq(outbox.claimCalls, 0, "claims");
  }
});

Deno.test("secretsMatch compares whole values", () => {
  ok(secretsMatch(SECRET, SECRET), "equal values match");
  ok(!secretsMatch(null, SECRET), "missing header does not match");
  ok(!secretsMatch("", SECRET), "empty header does not match");
  ok(!secretsMatch(SECRET + "!", SECRET), "longer value does not match");
});

Deno.test("missing SITE_URL is 503 and nothing is claimed", async () => {
  const { env, outbox } = harness({ siteUrl: undefined });
  const res = await handleWorkerRequest(request("POST", SECRET), env);
  eq(res.status, 503, "status");
  eq(outbox.claimCalls, 0, "claims");
});

Deno.test("transport not configured is 503 and claims nothing (no attempt spent)", async () => {
  const transport = new FakeTransport(false);
  const { env, outbox } = harness({ transport });
  const res = await handleWorkerRequest(request("POST", SECRET), env);
  eq(res.status, 503, "status");
  eq(outbox.claimCalls, 0, "claims");
  eq(transport.sent.length, 0, "sends");
});

// ---------- sending and outcomes ----------

Deno.test("claimed rows are rendered in their locale, sent and completed", async () => {
  const outbox = new FakeOutbox([
    row({ id: "en-row", locale: "en" }),
    row({ id: "pl-row", locale: "pl", to: "other@example.test" }),
  ]);
  const { env, transport, logs } = harness({ outbox });
  const res = await handleWorkerRequest(request("POST", SECRET), env);
  eq(res.status, 200, "status");
  const body = await res.json();
  eq(body.claimed, 2, "claimed");
  eq(body.sent, 2, "sent");
  eq(transport.sent.length, 2, "sends");
  ok(transport.sent[0].subject.startsWith("Invitation to league"), "english subject");
  ok(transport.sent[1].subject.startsWith("Zaproszenie do ligi"), "polish subject");
  ok(transport.sent[0].text.includes(`${SITE}/invitations/${TOKEN}`), "link uses SITE_URL");
  eq(outbox.completed.map((c) => [c.id, c.ok]), [["en-row", true], ["pl-row", true]], "completions");
  ok(logs.some((l) => l.event === "email_worker_run"), "run logged");
});

Deno.test("logs carry no recipient address and no token", async () => {
  const { env, logs } = harness();
  await handleWorkerRequest(request("POST", SECRET), env);
  const text = JSON.stringify(logs);
  ok(!text.includes("invitee@example.test"), "address in logs");
  ok(!text.includes(TOKEN), "token in logs");
});

Deno.test("transient transport failure completes with the code and not permanent", async () => {
  const transport = new FakeTransport();
  transport.outcome = { ok: false, permanent: false, error: "smtp_connection_closed" };
  const outbox = new FakeOutbox([row()]);
  const { env } = harness({ transport, outbox });
  await handleWorkerRequest(request("POST", SECRET), env);
  eq(outbox.completed, [{ id: "row-1", ok: false, error: "smtp_connection_closed", permanent: false }], "complete");
});

Deno.test("permanent rejection completes as permanent", async () => {
  const transport = new FakeTransport();
  transport.outcome = { ok: false, permanent: true, error: "smtp_rcpt_rejected" };
  const outbox = new FakeOutbox([row()]);
  const { env } = harness({ transport, outbox });
  const res = await handleWorkerRequest(request("POST", SECRET), env);
  eq((await res.json()).dead, 1, "dead count");
  eq(outbox.completed[0].permanent, true, "permanent flag");
});

Deno.test("a transport that throws is a transient failure with a fixed code", async () => {
  const transport = new FakeTransport();
  transport.throwOnSend = true;
  const outbox = new FakeOutbox([row()]);
  const { env } = harness({ transport, outbox });
  await handleWorkerRequest(request("POST", SECRET), env);
  eq(outbox.completed[0].error, "transport_exception", "code");
  eq(outbox.completed[0].permanent, false, "permanent");
});

Deno.test("a failing completion is logged without the address and does not fail the run", async () => {
  const outbox = new FakeOutbox([row()], true);
  const { env, logs } = harness({ outbox });
  const res = await handleWorkerRequest(request("POST", SECRET), env);
  eq(res.status, 200, "status");
  ok(logs.some((l) => l.event === "email_complete_failed" && l.id === "row-1"), "logged");
  ok(!JSON.stringify(logs).includes("invitee@example.test"), "no address");
});

Deno.test("invalid payload is permanent, sends nothing, and names only the keys", async () => {
  const outbox = new FakeOutbox([row({ payload: { role: "viewer", token: TOKEN } })]);
  const { env, transport } = harness({ outbox });
  await handleWorkerRequest(request("POST", SECRET), env);
  eq(transport.sent.length, 0, "sends");
  eq(outbox.completed[0].permanent, true, "permanent");
  eq(outbox.completed[0].error, "invalid_payload:missing:leagueName", "error names the key only");
});

Deno.test("unknown template and unknown locale are permanent", async () => {
  const outbox = new FakeOutbox([row({ id: "a", template: "nope" }), row({ id: "b", locale: "de" })]);
  const { env, transport } = harness({ outbox });
  await handleWorkerRequest(request("POST", SECRET), env);
  eq(transport.sent.length, 0, "sends");
  eq(outbox.completed.map((c) => c.error), ["unknown_template", "unknown_locale"], "errors");
});

// ---------- templates ----------

const REFEREE_PAYLOAD: Record<string, string> = {
  leagueName: "Spring Cup",
  season: "2027",
  teamA: "Blue",
  teamB: "Red",
  scheduledAt: "2027-01-10T17:00Z",
};

const SAMPLE: Record<string, Record<string, string>> = {
  league_invitation: { leagueName: "Spring Cup", role: "admin", token: TOKEN },
  referee_assignment_requested: REFEREE_PAYLOAD,
  referee_assignment_cancelled: REFEREE_PAYLOAD,
  referee_assignment_declined: { ...REFEREE_PAYLOAD, outcome: "declined" },
  team_link_requested: { teamName: "Blue", leagueName: "Spring Cup", season: "2027" },
  result_awaiting_approval: { leagueName: "Spring Cup", teamA: "Blue", teamB: "Red", matchId: MATCH_ID },
  playoff_tie: { leagueName: "Spring Cup", leagueId: MATCH_ID },
};

Deno.test("the registry holds exactly the seven templates of the outbox CHECK", () => {
  eq(Object.keys(TEMPLATES).sort(), Object.keys(SAMPLE).sort(), "template names");
});

Deno.test("every template renders in EN and PL with all payload keys", () => {
  for (const [name, def] of Object.entries(TEMPLATES)) {
    const payload = SAMPLE[name];
    eq(payloadProblems(def, payload), [], `${name} payload problems`);
    for (const locale of ["en", "pl"] as const) {
      const out = def.render(payload, locale, SITE);
      ok(out.subject.length > 0 && !/[\r\n]/.test(out.subject), `${name} ${locale} subject`);
      ok(out.text.includes("SMYLE-volley"), `${name} ${locale} signature`);
      ok(out.html.startsWith("<!doctype html>"), `${name} ${locale} html`);
    }
  }
});

Deno.test("a missing key fails for every template", () => {
  for (const [name, def] of Object.entries(TEMPLATES)) {
    for (const key of Object.keys(def.fields)) {
      const payload: Record<string, string> = { ...SAMPLE[name] };
      delete payload[key];
      eq(payloadProblems(def, payload), [`missing:${key}`], `${name} without ${key}`);
    }
  }
});

Deno.test("malformed values are refused by kind", () => {
  const def: TemplateDef = TEMPLATES.league_invitation;
  eq(payloadProblems(def, { leagueName: "Cup", role: "owner", token: TOKEN }), ["invalid:role"], "role");
  eq(payloadProblems(def, { leagueName: "Cup\nBcc: x", role: "viewer", token: TOKEN }), ["invalid:leagueName"], "newline");
  eq(payloadProblems(def, { leagueName: "Cup", role: "viewer", token: "short" }), ["invalid:token"], "token");
  eq(payloadProblems(def, "not an object"), ["payload_not_object"], "non-object");
});

Deno.test("payload text is escaped in the HTML part only", () => {
  const def = TEMPLATES.team_link_requested;
  const out = def.render(
    { teamName: `<img src=x onerror="alert(1)">`, leagueName: "Cup & Co", season: "2027" },
    "en",
    SITE,
  );
  ok(!out.html.includes("<img"), "raw tag in html");
  ok(out.html.includes("&lt;img"), "escaped tag in html");
  ok(out.html.includes("Cup &amp; Co"), "escaped ampersand");
  ok(out.text.includes("<img"), "plain text keeps the value");
});

Deno.test("team link mail points to /teams in both locales", () => {
  for (const locale of ["en", "pl"] as const) {
    const out = TEMPLATES.team_link_requested.render(SAMPLE.team_link_requested, locale, `${SITE}/`);
    ok(out.text.includes(`${SITE}/teams`), `${locale} link`);
  }
});

Deno.test("the playoff tie mail has the l10n subject and links to the league in both locales", () => {
  const subjects = { en: "Spring Cup: the playoff waits for your decision", pl: "Spring Cup: play-off czeka na Twoją decyzję" };
  for (const locale of ["en", "pl"] as const) {
    const out = TEMPLATES.playoff_tie.render(SAMPLE.playoff_tie, locale, `${SITE}/`);
    eq(out.subject, subjects[locale], `${locale} subject`);
    ok(out.text.includes(`${SITE}/leagues/${MATCH_ID}`), `${locale} link`);
  }
});

Deno.test("the site URL trailing slash is not doubled in links", () => {
  const out = TEMPLATES.referee_assignment_requested.render(REFEREE_PAYLOAD, "pl", `${SITE}/`);
  ok(out.text.includes(`${SITE}/referee-assignments`), "single slash");
  ok(!out.text.includes(`${SITE}//`), "no double slash");
});

Deno.test("referee mails link to My refereeing in both locales", () => {
  for (const name of ["referee_assignment_requested", "referee_assignment_cancelled"]) {
    for (const locale of ["en", "pl"] as const) {
      const out = TEMPLATES[name].render(REFEREE_PAYLOAD, locale, SITE);
      ok(out.text.includes(`${SITE}/referee-assignments`), `${name} ${locale} link`);
    }
  }
});

Deno.test("referee mails show the start in Warsaw time (17:00 UTC is 18:00 in January)", () => {
  for (const name of ["referee_assignment_requested", "referee_assignment_cancelled", "referee_assignment_declined"]) {
    for (const locale of ["en", "pl"] as const) {
      const out = TEMPLATES[name].render(SAMPLE[name], locale, SITE);
      ok(out.text.includes("18:00"), `${name} ${locale} local time`);
      ok(!out.text.includes("17:00"), `${name} ${locale} no UTC time`);
    }
  }
});

Deno.test("the declined mail words an expired assignment differently in both locales", () => {
  const def = TEMPLATES.referee_assignment_declined;
  for (const locale of ["en", "pl"] as const) {
    const declined = def.render({ ...REFEREE_PAYLOAD, outcome: "declined" }, locale, SITE);
    const expired = def.render({ ...REFEREE_PAYLOAD, outcome: "expired" }, locale, SITE);
    ok(declined.subject !== expired.subject, `${locale} subjects differ`);
    ok(declined.text !== expired.text, `${locale} bodies differ`);
  }
  eq(payloadProblems(def, { ...REFEREE_PAYLOAD, outcome: "revoked" }), ["invalid:outcome"], "outcome kind");
});

Deno.test("a malformed scheduledAt is refused", () => {
  eq(
    payloadProblems(TEMPLATES.referee_assignment_requested, { ...REFEREE_PAYLOAD, scheduledAt: "tomorrow" }),
    ["invalid:scheduledAt"],
    "timestamp kind",
  );
});

// ---------- transports and protocol ----------

Deno.test("SmtpTransport fails closed while secrets are unset or TODO", () => {
  const values = (over: Record<string, string>) => (key: string) =>
    ({
      SMTP_HOST: "smtp.example.test",
      SMTP_PORT: "587",
      SMTP_USER: "user",
      SMTP_PASS: "pass",
      EMAIL_FROM: "SMYLE-volley <no-reply@example.test>",
      ...over,
    })[key];
  eq(readSmtpConfig(values({})) !== null, true, "complete config is accepted");
  eq(readSmtpConfig(values({ SMTP_PASS: "TODO" })), null, "TODO password");
  eq(readSmtpConfig(values({ SMTP_HOST: "TODO" })), null, "TODO host");
  eq(readSmtpConfig(() => undefined), null, "nothing set");
  eq(new SmtpTransport(readSmtpConfig(values({ SMTP_USER: "TODO" }))).isConfigured(), false, "not configured");
});

Deno.test("SmtpTransport send refuses without configuration and never opens a socket", async () => {
  const outcome = await new SmtpTransport(null).send({ to: "a@example.test", subject: "s", text: "t", html: "h" });
  eq(outcome, { ok: false, permanent: false, error: "smtp_not_configured" }, "outcome");
});

Deno.test("addressOf takes the address out of a display name", () => {
  eq(addressOf("SMYLE-volley <no-reply@example.test>"), "no-reply@example.test", "display form");
  eq(addressOf("no-reply@example.test"), "no-reply@example.test", "bare form");
});

Deno.test("messages encode the subject and dot-stuff lines starting with a dot", () => {
  const msg = buildMessage(
    { headerFrom: "SMYLE-volley <no-reply@example.test>" },
    { to: "a@example.test", subject: "Zaproszenie do ligi", text: "Ąę", html: "<p>x</p>" },
    new Date("2026-12-14T10:00:00Z"),
    "BOUNDARY",
  );
  ok(/Subject: =\?UTF-8\?B\?[A-Za-z0-9+/=]+\?=/.test(msg), "encoded subject");
  ok(msg.includes('Content-Type: multipart/alternative; boundary="BOUNDARY"'), "boundary");
  eq(dotStuff("a\r\n.b\r\n.c"), "a\r\n..b\r\n..c", "dot stuffing");
});

// ---------- PostgREST adapter ----------

Deno.test("postgrestOutboxDb calls the RPCs with the service key and maps the claim", async () => {
  const calls: Array<{ url: string; init: RequestInit }> = [];
  const fetchImpl = (async (url: string | URL | Request, init?: RequestInit) => {
    calls.push({ url: String(url), init: init ?? {} });
    if (String(url).endsWith("/claim_email_batch")) {
      return new Response(
        JSON.stringify([
          {
            email_id: "row-9",
            email_template: "league_invitation",
            email_locale: "pl",
            email_to: "a@example.test",
            email_payload: { leagueName: "Cup", role: "viewer", token: TOKEN },
            email_attempts: 2,
          },
        ]),
        { status: 200 },
      );
    }
    return new Response(JSON.stringify("sent"), { status: 200 });
  }) as typeof fetch;

  const db = postgrestOutboxDb({ baseUrl: "https://project.example.test/", serviceKey: "svc-key", fetchImpl });
  const claimed = await db.claim(5);
  eq(claimed, [
    {
      id: "row-9",
      template: "league_invitation",
      locale: "pl",
      to: "a@example.test",
      payload: { leagueName: "Cup", role: "viewer", token: TOKEN },
      attempts: 2,
    },
  ], "mapped rows");
  eq(calls[0].url, "https://project.example.test/rest/v1/rpc/claim_email_batch", "claim url");
  eq(JSON.parse(String(calls[0].init.body)), { p_limit: 5 }, "claim body");
  const headers = calls[0].init.headers as Record<string, string>;
  eq(headers.apikey, "svc-key", "apikey");
  eq(headers.Authorization, "Bearer svc-key", "authorization");

  const status = await db.complete("row-9", false, "smtp_rcpt_rejected", true);
  eq(status, "sent", "complete returns the database status");
  eq(JSON.parse(String(calls[1].init.body)), { p_id: "row-9", p_ok: false, p_error: "smtp_rcpt_rejected", p_permanent: true }, "complete body");
});

Deno.test("a failed RPC throws with the status only, not the body", async () => {
  const fetchImpl = (async () => new Response("secret echo of payload", { status: 500 })) as typeof fetch;
  const db = postgrestOutboxDb({ baseUrl: "https://p.example.test", serviceKey: "k", fetchImpl });
  let message = "";
  try {
    await db.claim(1);
  } catch (e) {
    message = (e as Error).message;
  }
  eq(message, "rpc_claim_email_batch_failed_500", "message");
});

// ---------- address and header injection (CRLF) ----------

Deno.test("the worker refuses a recipient with CRLF, '>', a space or no '@' as invalid_recipient", async () => {
  const bad = [
    "victim@example.test\r\nBcc: spy@example.test",
    "victim@example.test\nRCPT TO:<spy@example.test>",
    "victim@example.test>, <spy@example.test",
    "victim @example.test",
    "victim.example.test",
  ];
  const outbox = new FakeOutbox(bad.map((to, i) => row({ id: `bad-${i}`, to })));
  const { env, transport } = harness({ outbox });
  const res = await handleWorkerRequest(request("POST", SECRET), env);
  eq((await res.json()).dead, bad.length, "dead count");
  eq(transport.sent.length, 0, "nothing is sent");
  eq(
    outbox.completed.map((c) => [c.error, c.permanent]),
    bad.map(() => ["invalid_recipient", true]),
    "permanent invalid_recipient",
  );
});

Deno.test("isSafeAddress accepts normal and +tag addresses and refuses the rest", () => {
  ok(isSafeAddress("invitee@example.test"), "normal");
  ok(isSafeAddress("invitee+league@example.test"), "+tag");
  ok(isSafeAddress("a@" + "b".repeat(250) + ".t"), "254 characters");
  ok(!isSafeAddress("a@" + "b".repeat(251) + ".t"), "255 characters");
  for (const bad of ["a\r\n@x.test", "a@x.test\r\n", "a>@x.test", "a @x.test", "a@x.test,b@x.test", "a;@x.test", 'a"@x.test', "nobody", ""]) {
    ok(!isSafeAddress(bad), `refused: ${JSON.stringify(bad)}`);
  }
});

Deno.test("isHeaderSafe refuses CR, LF and NUL in a header value", () => {
  ok(isHeaderSafe("SMYLE-volley <no-reply@example.test>"), "plain value");
  ok(!isHeaderSafe("SMYLE\r\nBcc: x@example.test"), "CRLF");
  ok(!isHeaderSafe("SMYLE\nBcc: x"), "LF");
  ok(!isHeaderSafe("SMYLE\u0000"), "NUL");
});

function smtpOptions(overrides: Partial<SmtpDelivery>, connected: { value: boolean }): SmtpDelivery {
  return {
    connect: () => {
      connected.value = true;
      return Promise.reject(new Error("no network in tests"));
    },
    security: "plain",
    host: "smtp.example.test",
    ehloName: "localhost",
    envelopeFrom: "no-reply@example.test",
    headerFrom: "SMYLE-volley <no-reply@example.test>",
    timeoutMs: 1000,
    ...overrides,
  };
}

Deno.test("deliverSmtp refuses CRLF in the recipient before any socket is opened", async () => {
  const connected = { value: false };
  const outcome = await deliverSmtp(
    smtpOptions({}, connected),
    { to: "victim@example.test\r\nBcc: spy@example.test", subject: "s", text: "t", html: "h" },
  );
  eq(outcome, { ok: false, permanent: true, error: "invalid_recipient" }, "outcome");
  eq(connected.value, false, "no connection");
});

Deno.test("deliverSmtp refuses CRLF in the display name (From header) before any socket is opened", async () => {
  const connected = { value: false };
  const outcome = await deliverSmtp(
    smtpOptions({ headerFrom: "SMYLE\r\nBcc: spy@example.test <no-reply@example.test>" }, connected),
    { to: "a@example.test", subject: "s", text: "t", html: "h" },
  );
  eq(outcome, { ok: false, permanent: false, error: "smtp_config_unsafe" }, "outcome");
  eq(connected.value, false, "no connection");
});

Deno.test("deliverSmtp refuses CRLF in the envelope sender before any socket is opened", async () => {
  const connected = { value: false };
  const outcome = await deliverSmtp(
    smtpOptions({ envelopeFrom: "no-reply@example.test>\r\nRCPT TO:<spy@example.test" }, connected),
    { to: "a@example.test", subject: "s", text: "t", html: "h" },
  );
  eq(outcome, { ok: false, permanent: false, error: "smtp_config_unsafe" }, "outcome");
  eq(connected.value, false, "no connection");
});

Deno.test("buildMessage refuses CRLF in the From value and in the To value", () => {
  const clean = { to: "a@example.test", subject: "s", text: "t", html: "h" };
  let fromRefused = false;
  let toRefused = false;
  try {
    buildMessage({ headerFrom: "SMYLE\r\nBcc: spy@example.test <no-reply@example.test>" }, clean);
  } catch {
    fromRefused = true;
  }
  try {
    buildMessage({ headerFrom: "SMYLE <no-reply@example.test>" }, { ...clean, to: "a@example.test\r\nBcc: x@y.test" });
  } catch {
    toRefused = true;
  }
  eq([fromRefused, toRefused], [true, true], "CRLF in From and in To refused");
});

Deno.test("readSmtpConfig refuses an EMAIL_FROM with CRLF (fails closed)", () => {
  const env = (from: string) => (key: string) =>
    ({
      SMTP_HOST: "smtp.example.test",
      SMTP_PORT: "587",
      SMTP_USER: "user",
      SMTP_PASS: "pass",
      EMAIL_FROM: from,
    })[key];
  eq(readSmtpConfig(env("SMYLE-volley <no-reply@example.test>")) !== null, true, "clean value accepted");
  eq(readSmtpConfig(env("SMYLE\r\nBcc: spy@example.test <no-reply@example.test>")), null, "CRLF refused");
});
