// The transport interface of the email worker (S104). Implementations: InbucketTransport (local dev),
// SmtpTransport (production, fails closed until configured). Tests pass a fake.
//
// Rules for implementations:
// - Never put a recipient address, a token or message text in `error`. Use a short code such as
//   `smtp_rcpt_rejected`. The error is stored in email_outbox.last_error and is visible to admins.
// - `permanent: true` only when the recipient itself is refused (for example an invalid address).
//   Any other failure, including a failed login, is transient and retried with backoff.

// Address rule shared with enqueue_email (migration 20261214170000): no whitespace, '<', '>', quote, comma
// or semicolon, exactly one '@' is not enforced here (the same pattern as the SQL check), at most 254 chars.
// Anything that fails is refused before it can reach `RCPT TO:<...>` or a header.
const ADDRESS_PATTERN = /^[^\s<>",;]+@[^\s<>",;]+$/;

export function isSafeAddress(address: string): boolean {
  return address.length <= 254 && ADDRESS_PATTERN.test(address);
}

/** A header value (or any SMTP line) must not contain CR, LF or NUL. */
export function isHeaderSafe(value: string): boolean {
  return !/[\r\n\u0000]/.test(value);
}

export interface OutgoingEmail {
  to: string;
  subject: string;
  text: string;
  html: string;
}

export type SendOutcome =
  | { ok: true }
  | { ok: false; permanent: boolean; error: string };

export interface EmailTransport {
  readonly name: string;
  /** False when the transport lacks its configuration. The worker then sends nothing and claims nothing. */
  isConfigured(): boolean;
  send(email: OutgoingEmail): Promise<SendOutcome>;
}
