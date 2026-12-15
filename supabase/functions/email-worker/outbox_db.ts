// The worker's view of email_outbox (S104): two RPCs over PostgREST, called with the service role key
// (server side only). The database functions do all the state changes; this file only moves values.

export interface ClaimedEmail {
  id: string;
  template: string;
  locale: string;
  to: string;
  payload: unknown;
  attempts: number;
}

export type CompleteStatus = "sent" | "failed" | "dead" | "ignored";

export interface OutboxDb {
  claim(limit: number): Promise<ClaimedEmail[]>;
  complete(id: string, ok: boolean, error: string | null, permanent: boolean): Promise<CompleteStatus>;
}

export interface PostgrestOptions {
  /** SUPABASE_URL of the project (no trailing slash needed). */
  baseUrl: string;
  /** SUPABASE_SERVICE_ROLE_KEY, read by the function from its environment. Never sent to a client. */
  serviceKey: string;
  fetchImpl?: typeof fetch;
}

export function postgrestOutboxDb(options: PostgrestOptions): OutboxDb {
  const fetchImpl = options.fetchImpl ?? fetch;
  const root = options.baseUrl.replace(/\/+$/, "");

  async function rpc(name: string, body: Record<string, unknown>): Promise<unknown> {
    const response = await fetchImpl(`${root}/rest/v1/rpc/${name}`, {
      method: "POST",
      headers: {
        apikey: options.serviceKey,
        Authorization: `Bearer ${options.serviceKey}`,
        "Content-Type": "application/json",
      },
      body: JSON.stringify(body),
    });
    if (!response.ok) {
      // Status only: the body could echo payload data.
      throw new Error(`rpc_${name}_failed_${response.status}`);
    }
    return await response.json();
  }

  return {
    async claim(limit) {
      const rows = (await rpc("claim_email_batch", { p_limit: limit })) as Array<
        Record<string, unknown>
      >;
      return rows.map((row) => ({
        id: String(row.email_id),
        template: String(row.email_template),
        locale: String(row.email_locale),
        to: String(row.email_to),
        payload: row.email_payload,
        attempts: Number(row.email_attempts),
      }));
    },
    async complete(id, ok, error, permanent) {
      const status = await rpc("complete_email", {
        p_id: id,
        p_ok: ok,
        p_error: error,
        p_permanent: permanent,
      });
      return status as CompleteStatus;
    },
  };
}
