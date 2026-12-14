// SmtpTransport (S104): production transport. Decision 0009: the provider is NOT chosen yet, so the
// configuration comes from environment secrets that stay unset or `TODO` until the owner fills them
// (docs/smtp-setup.md, hitl-todo.md). While any value is missing or `TODO` the transport reports
// isConfigured() = false, and the worker then neither claims nor sends (fail closed: no attempt is spent).

import { deliverSmtp } from "./smtp_protocol.ts";
import { addressOf } from "./inbucket_transport.ts";
import {
  isHeaderSafe,
  isSafeAddress,
  type EmailTransport,
  type OutgoingEmail,
  type SendOutcome,
} from "./email_transport.ts";

export interface SmtpConfig {
  host: string;
  port: number;
  user: string;
  pass: string;
  from: string;
}

/** Reads SMTP_HOST, SMTP_PORT (465 = TLS, else STARTTLS), SMTP_USER, SMTP_PASS and EMAIL_FROM. */
export function readSmtpConfig(env: (key: string) => string | undefined): SmtpConfig | null {
  const values = {
    host: (env("SMTP_HOST") ?? "").trim(),
    user: (env("SMTP_USER") ?? "").trim(),
    pass: env("SMTP_PASS") ?? "",
    from: (env("EMAIL_FROM") ?? "").trim(),
  };
  const missing = Object.values(values).some((v) => v === "" || v === "TODO");
  if (missing) return null;
  // EMAIL_FROM goes into the envelope and the From header: CR, LF or NUL is refused (fail closed).
  if (!isHeaderSafe(values.from) || !isSafeAddress(addressOf(values.from))) return null;
  const port = Number(env("SMTP_PORT") ?? "587");
  if (!Number.isInteger(port) || port <= 0) return null;
  return { ...values, port };
}

export class SmtpTransport implements EmailTransport {
  readonly name = "smtp";

  constructor(private readonly config: SmtpConfig | null) {}

  isConfigured(): boolean {
    return this.config !== null;
  }

  async send(email: OutgoingEmail): Promise<SendOutcome> {
    const config = this.config;
    if (!config) return { ok: false, permanent: false, error: "smtp_not_configured" };
    const tls = config.port === 465;
    return await deliverSmtp(
      {
        connect: () =>
          tls
            ? Deno.connectTls({ hostname: config.host, port: config.port })
            : Deno.connect({ hostname: config.host, port: config.port }),
        security: tls ? "tls" : "starttls",
        host: config.host,
        ehloName: "smyle-volley.invalid",
        envelopeFrom: addressOf(config.from),
        headerFrom: config.from,
        auth: { user: config.user, pass: config.pass },
        timeoutMs: 20000,
      },
      email,
    );
  }
}
