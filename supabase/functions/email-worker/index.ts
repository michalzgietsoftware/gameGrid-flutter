/**
 * Supabase Edge Function: email-worker (S104).
 *
 * Started every minute by pg_cron (`public.email_worker_tick()`) through pg_net, with the shared secret
 * in the `x-email-worker-secret` header. It claims a batch from `email_outbox`, renders the template in
 * the recipient's locale, sends it through the transport and reports the result.
 *
 * Environment (Edge Function secrets; local values in supabase/config.toml [edge_runtime.secrets]):
 *   EMAIL_WORKER_SECRET   shared secret; unset = refuse every call (503)
 *   SITE_URL              base URL for links in the emails
 *   EMAIL_TRANSPORT       `inbucket` (local dev) or `smtp` (default; fails closed until configured)
 *   SMTP_HOST, SMTP_PORT, SMTP_USER, SMTP_PASS, EMAIL_FROM   production SMTP (docs/smtp-setup.md)
 *   INBUCKET_SMTP_HOST, INBUCKET_SMTP_PORT   local Mailpit (defaults supabase_inbucket_gamegrid, 1025)
 *   SUPABASE_URL, SUPABASE_SERVICE_ROLE_KEY  provided by Supabase; used server side only
 *
 * JWT verification is off for this function (supabase/config.toml): the shared secret is the gate.
 */

import { InbucketTransport } from "./inbucket_transport.ts";
import { postgrestOutboxDb } from "./outbox_db.ts";
import { SmtpTransport, readSmtpConfig } from "./smtp_transport.ts";
import type { EmailTransport } from "./email_transport.ts";
import { handleWorkerRequest } from "./worker.ts";

const env = (key: string): string | undefined => Deno.env.get(key);

function selectTransport(): EmailTransport {
  if ((env("EMAIL_TRANSPORT") ?? "").trim() === "inbucket") {
    return new InbucketTransport({
      host: env("INBUCKET_SMTP_HOST") ?? "supabase_inbucket_gamegrid",
      port: Number(env("INBUCKET_SMTP_PORT") ?? "1025"),
      from: env("EMAIL_FROM") ?? "SMYLE-volley <dev@localhost>",
    });
  }
  // Default and every unknown value: SMTP, which refuses to send until its configuration is complete.
  return new SmtpTransport(readSmtpConfig(env));
}

Deno.serve((req) =>
  handleWorkerRequest(req, {
    secret: env("EMAIL_WORKER_SECRET"),
    siteUrl: env("SITE_URL"),
    transport: selectTransport(),
    db: postgrestOutboxDb({
      baseUrl: env("SUPABASE_URL") ?? "",
      serviceKey: env("SUPABASE_SERVICE_ROLE_KEY") ?? "",
    }),
    log: (entry) => console.log(JSON.stringify(entry)),
  })
);
