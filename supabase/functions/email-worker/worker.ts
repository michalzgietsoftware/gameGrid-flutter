// The email worker's request handler (S104). Pure apart from the injected transport, database and log,
// so the Deno tests run it without a network.
//
// Order of checks: method, shared secret (constant time), configuration (secret, SITE_URL, transport).
// Only after these pass does it claim rows. Logs carry ids, template names and outcomes only: never a
// recipient address, a token or a payload value.

import { payloadProblems, type Locale } from "./templates/common.ts";
import { TEMPLATES } from "./templates/index.ts";
import { isSafeAddress, type EmailTransport } from "./email_transport.ts";
import type { CompleteStatus, OutboxDb } from "./outbox_db.ts";

export const SECRET_HEADER = "x-email-worker-secret";
/** Rows per run. Matches the claim_email_batch cap (30 per run until app_config_int exists, S91). */
export const BATCH_LIMIT = 30;

export type LogEntry = Record<string, string | number | boolean>;
export type LogFn = (entry: LogEntry) => void;

export interface WorkerEnv {
  secret: string | undefined;
  siteUrl: string | undefined;
  transport: EmailTransport;
  db: OutboxDb;
  log: LogFn;
}

export async function handleWorkerRequest(req: Request, env: WorkerEnv): Promise<Response> {
  if (req.method !== "POST") {
    return json({ error: "method_not_allowed" }, 405);
  }
  if (!env.secret) {
    // Fail closed: an unset secret would otherwise accept any caller.
    env.log({ event: "email_worker_refused", reason: "secret_not_configured" });
    return json({ error: "worker_not_configured" }, 503);
  }
  if (!secretsMatch(req.headers.get(SECRET_HEADER), env.secret)) {
    env.log({ event: "email_worker_refused", reason: "bad_secret" });
    return json({ error: "unauthorized" }, 401);
  }
  if (!env.siteUrl) {
    return json({ error: "site_url_not_configured" }, 503);
  }
  if (!env.transport.isConfigured()) {
    // Nothing is claimed, so no attempt is spent while the provider is not set up.
    env.log({ event: "email_worker_idle", reason: "transport_not_configured", transport: env.transport.name });
    return json({ error: "transport_not_configured" }, 503);
  }

  let rows;
  try {
    rows = await env.db.claim(BATCH_LIMIT);
  } catch {
    env.log({ event: "email_worker_failed", reason: "claim_failed" });
    return json({ error: "claim_failed" }, 500);
  }

  const counts: Record<CompleteStatus, number> = { sent: 0, failed: 0, dead: 0, ignored: 0 };
  for (const row of rows) {
    const status = await processRow(row, env, env.siteUrl);
    counts[status] += 1;
  }

  env.log({
    event: "email_worker_run",
    claimed: rows.length,
    sent: counts.sent,
    failed: counts.failed,
    dead: counts.dead,
    ignored: counts.ignored,
  });
  return json({ claimed: rows.length, ...counts }, 200);
}

async function processRow(
  row: Awaited<ReturnType<OutboxDb["claim"]>>[number],
  env: WorkerEnv,
  siteUrl: string,
): Promise<CompleteStatus> {
  const complete = async (ok: boolean, error: string | null, permanent: boolean, outcome: string) => {
    let status: CompleteStatus;
    try {
      status = await env.db.complete(row.id, ok, error, permanent);
    } catch {
      // The row stays 'sending' and is reclaimed after 10 minutes.
      env.log({ event: "email_complete_failed", id: row.id });
      return "ignored" as CompleteStatus;
    }
    env.log({ event: "email_send", id: row.id, template: row.template, outcome: status, reason: outcome });
    return status;
  };

  // The address goes into `RCPT TO` and the To header: refuse anything outside the shared rule (permanent).
  if (!isSafeAddress(row.to)) {
    return await complete(false, "invalid_recipient", true, "invalid_recipient");
  }

  const def = Object.hasOwn(TEMPLATES, row.template) ? TEMPLATES[row.template] : undefined;
  if (!def) return await complete(false, "unknown_template", true, "unknown_template");
  if (row.locale !== "en" && row.locale !== "pl") {
    return await complete(false, "unknown_locale", true, "unknown_locale");
  }

  const problems = payloadProblems(def, row.payload);
  if (problems.length > 0) {
    // Key names only: `missing:<key>` / `invalid:<key>`.
    return await complete(false, `invalid_payload:${problems.join(",")}`, true, "invalid_payload");
  }

  const payload = row.payload as Record<string, string>;
  let rendered;
  try {
    rendered = def.render(payload, row.locale as Locale, siteUrl);
  } catch {
    return await complete(false, "render_failed", true, "render_failed");
  }

  let outcome;
  try {
    outcome = await env.transport.send({
      to: row.to,
      subject: rendered.subject,
      text: rendered.text,
      html: rendered.html,
    });
  } catch {
    outcome = { ok: false as const, permanent: false, error: "transport_exception" };
  }

  if (outcome.ok) return await complete(true, null, false, "sent");
  return await complete(false, outcome.error, outcome.permanent, outcome.error);
}

/** Constant-time comparison; a missing header never matches. */
export function secretsMatch(given: string | null, expected: string): boolean {
  if (given === null) return false;
  const a = new TextEncoder().encode(given);
  const b = new TextEncoder().encode(expected);
  let diff = a.length ^ b.length;
  const len = Math.max(a.length, b.length);
  for (let i = 0; i < len; i++) {
    diff |= (a[i] ?? 0) ^ (b[i] ?? 0);
  }
  return diff === 0;
}

function json(body: unknown, status: number): Response {
  return new Response(JSON.stringify(body), {
    status,
    headers: { "Content-Type": "application/json" },
  });
}
