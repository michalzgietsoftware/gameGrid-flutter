// Minimal SMTP client for the email worker (S104): one message per connection, UTF-8 bodies sent as
// base64 multipart/alternative. Used by InbucketTransport (plain, local) and SmtpTransport (STARTTLS or TLS).
// Nothing here logs. Errors carry a code and whether the recipient was refused, never addresses or text.

import { isHeaderSafe, isSafeAddress, type OutgoingEmail, type SendOutcome } from "./email_transport.ts";

export class SmtpError extends Error {
  constructor(readonly code: string, readonly permanent: boolean) {
    super(code);
  }
}

const encoder = new TextEncoder();
const decoder = new TextDecoder();

export class SmtpSession {
  private pending = "";

  constructor(public conn: Deno.Conn) {}

  async writeLine(line: string): Promise<void> {
    await this.writeRaw(line + "\r\n");
  }

  async writeRaw(text: string): Promise<void> {
    const data = encoder.encode(text);
    let offset = 0;
    while (offset < data.length) {
      offset += await this.conn.write(data.subarray(offset));
    }
  }

  /** Reads one complete reply (all continuation lines) and returns its three-digit code. */
  async reply(): Promise<number> {
    for (;;) {
      const line = await this.readLine();
      const match = /^(\d{3})([ -])/.exec(line);
      if (!match) throw new SmtpError("smtp_bad_reply", false);
      if (match[2] === " ") return Number(match[1]);
    }
  }

  private async readLine(): Promise<string> {
    for (;;) {
      const idx = this.pending.indexOf("\r\n");
      if (idx >= 0) {
        const line = this.pending.slice(0, idx);
        this.pending = this.pending.slice(idx + 2);
        return line;
      }
      const chunk = new Uint8Array(4096);
      const n = await this.conn.read(chunk);
      if (n === null) throw new SmtpError("smtp_connection_closed", false);
      this.pending += decoder.decode(chunk.subarray(0, n), { stream: true });
    }
  }
}

export interface SmtpDelivery {
  /** Opens the TCP (or TLS) connection. Injected so the protocol can be run without a network. */
  connect: () => Promise<Deno.Conn>;
  /** `plain`: no TLS. `starttls`: upgrade a plain connection. `tls`: the connection is already TLS. */
  security: "plain" | "starttls" | "tls";
  host: string;
  ehloName: string;
  /** Envelope sender (the address part of EMAIL_FROM). */
  envelopeFrom: string;
  /** Header From value, already formatted (for example `SMYLE-volley <no-reply@example.org>`). */
  headerFrom: string;
  auth?: { user: string; pass: string };
  timeoutMs: number;
}

/** Sends one email. Never throws: every failure becomes a SendOutcome. */
export async function deliverSmtp(
  options: SmtpDelivery,
  email: OutgoingEmail,
): Promise<SendOutcome> {
  // Checked before any socket is opened. A bad recipient is the row's fault (permanent); a bad sender or
  // display name is configuration (transient, so the queue waits instead of killing rows).
  if (!isSafeAddress(email.to)) {
    return { ok: false, permanent: true, error: "invalid_recipient" };
  }
  if (!isSafeAddress(options.envelopeFrom) || !isHeaderSafe(options.headerFrom)) {
    return { ok: false, permanent: false, error: "smtp_config_unsafe" };
  }
  const holder: { conn?: Deno.Conn } = {};
  try {
    const work = runDialogue(options, email, holder);
    return await withTimeout(work, options.timeoutMs);
  } catch (error) {
    if (error instanceof SmtpError) {
      return { ok: false, permanent: error.permanent, error: error.code };
    }
    return { ok: false, permanent: false, error: "smtp_io_error" };
  } finally {
    try {
      holder.conn?.close();
    } catch {
      // already closed
    }
  }
}

async function runDialogue(
  options: SmtpDelivery,
  email: OutgoingEmail,
  holder: { conn?: Deno.Conn },
): Promise<SendOutcome> {
  const conn = await options.connect();
  holder.conn = conn;
  const session = new SmtpSession(conn);

  await expect(session, 220, "smtp_greeting");
  await session.writeLine(`EHLO ${options.ehloName}`);
  await expect(session, 250, "smtp_ehlo");

  if (options.security === "starttls") {
    await session.writeLine("STARTTLS");
    await expect(session, 220, "smtp_starttls");
    session.conn = await Deno.startTls(session.conn as Deno.TcpConn, { hostname: options.host });
    holder.conn = session.conn;
    await session.writeLine(`EHLO ${options.ehloName}`);
    await expect(session, 250, "smtp_ehlo");
  }

  if (options.auth) {
    const token = base64(`\0${options.auth.user}\0${options.auth.pass}`);
    await session.writeLine(`AUTH PLAIN ${token}`);
    // A failed login is a configuration fault: transient, so rows wait and are not killed.
    await expect(session, 235, "smtp_auth_failed");
  }

  await session.writeLine(`MAIL FROM:<${options.envelopeFrom}>`);
  await expect(session, 250, "smtp_mail_from");

  await session.writeLine(`RCPT TO:<${email.to}>`);
  const rcpt = await session.reply();
  if (rcpt >= 500) throw new SmtpError("smtp_rcpt_rejected", true);
  if (rcpt !== 250 && rcpt !== 251) throw new SmtpError("smtp_rcpt_deferred", false);

  await session.writeLine("DATA");
  await expect(session, 354, "smtp_data");

  const message = buildMessage(options, email);
  await session.writeRaw(dotStuff(message) + "\r\n.\r\n");
  await expect(session, 250, "smtp_data_rejected");

  await session.writeLine("QUIT").catch(() => undefined);
  return { ok: true };
}

async function expect(session: SmtpSession, code: number, errorCode: string): Promise<void> {
  const got = await session.reply();
  if (got !== code) throw new SmtpError(errorCode, false);
}

function withTimeout<T>(work: Promise<T>, ms: number): Promise<T> {
  let timer: ReturnType<typeof setTimeout> | undefined;
  const timeout = new Promise<never>((_, reject) => {
    timer = setTimeout(() => reject(new SmtpError("smtp_timeout", false)), ms);
  });
  return Promise.race([work, timeout]).finally(() => clearTimeout(timer));
}

/** RFC 5322 message with a UTF-8 subject (encoded word) and a base64 text and HTML part. */
export function buildMessage(
  options: Pick<SmtpDelivery, "headerFrom">,
  email: OutgoingEmail,
  now: Date = new Date(),
  boundary: string = `smyle-${crypto.randomUUID()}`,
): string {
  // Defence in depth: deliverSmtp checks first, so this only fires for a direct caller.
  if (!isHeaderSafe(options.headerFrom) || !isHeaderSafe(email.to) || !isHeaderSafe(email.subject)) {
    throw new Error("unsafe_header");
  }
  const headers = [
    `From: ${options.headerFrom}`,
    `To: ${email.to}`,
    `Subject: =?UTF-8?B?${base64(email.subject)}?=`,
    `Date: ${now.toUTCString()}`,
    `Message-ID: <${crypto.randomUUID()}@smyle-volley.invalid>`,
    "MIME-Version: 1.0",
    `Content-Type: multipart/alternative; boundary="${boundary}"`,
  ];
  const parts = [
    `--${boundary}`,
    'Content-Type: text/plain; charset="UTF-8"',
    "Content-Transfer-Encoding: base64",
    "",
    wrap(base64(email.text)),
    `--${boundary}`,
    'Content-Type: text/html; charset="UTF-8"',
    "Content-Transfer-Encoding: base64",
    "",
    wrap(base64(email.html)),
    `--${boundary}--`,
    "",
  ];
  return headers.join("\r\n") + "\r\n\r\n" + parts.join("\r\n");
}

/** Lines starting with a dot get a second dot (RFC 5321 section 4.5.2). */
export function dotStuff(message: string): string {
  return message
    .split("\r\n")
    .map((line) => (line.startsWith(".") ? "." + line : line))
    .join("\r\n");
}

function base64(text: string): string {
  const bytes = encoder.encode(text);
  let binary = "";
  for (const b of bytes) binary += String.fromCharCode(b);
  return btoa(binary);
}

function wrap(b64: string): string {
  return b64.match(/.{1,76}/g)?.join("\r\n") ?? "";
}
