// InbucketTransport (S104): local development only. Sends to the Mailpit container that `supabase start`
// runs (still named supabase_inbucket_<project>), over plain SMTP inside the Docker network. The mail is
// shown in the local UI at http://127.0.0.1:54324. Never configure this transport on a hosted project.

import { deliverSmtp } from "./smtp_protocol.ts";
import type { EmailTransport, OutgoingEmail, SendOutcome } from "./email_transport.ts";

export interface InbucketOptions {
  host: string;
  port: number;
  from: string;
}

export class InbucketTransport implements EmailTransport {
  readonly name = "inbucket";

  constructor(private readonly options: InbucketOptions) {}

  isConfigured(): boolean {
    return this.options.host !== "" && this.options.from !== "";
  }

  send(email: OutgoingEmail): Promise<SendOutcome> {
    const { host, port, from } = this.options;
    return deliverSmtp(
      {
        connect: () => Deno.connect({ hostname: host, port }),
        security: "plain",
        host,
        ehloName: "localhost",
        envelopeFrom: addressOf(from),
        headerFrom: from,
        timeoutMs: 15000,
      },
      email,
    );
  }
}

/** The address inside `Name <address>`, or the value itself. */
export function addressOf(from: string): string {
  const match = /<([^>]+)>\s*$/.exec(from);
  return (match ? match[1] : from).trim();
}
