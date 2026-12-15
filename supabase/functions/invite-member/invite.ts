// The invite-member request handler (S60). Pure apart from the injected dependencies, so the Deno tests run it
// without a network. Order: method, caller (bearer token verified by Supabase Auth), body, then the RPC.
//
// The raw token is generated here, handed to create_league_invitation (which stores only its sha256 and puts the
// raw token in the S104 outbox payload for the email template) and never returned, logged or echoed.
// Logs carry the outcome code only: never an address, a token, a link or an id.

export type LogEntry = Record<string, string | number | boolean>;

export interface CreateParams {
  leagueId: string;
  invitedBy: string;
  email: string;
  role: "admin" | "viewer";
  token: string;
}

/** `code` is the RPC's returned result (created, already_member, duplicate_pending, invalid_email) or the
 *  stable message of a raised refusal (not_league_admin, rate_limited, role_not_grantable, invalid_token_input). */
export interface CreateOutcome {
  code: string;
  invitationId?: string;
}

export interface InviteDeps {
  /** Returns the user id of a valid access token, or null when the token is missing, invalid or expired. */
  authenticate(accessToken: string): Promise<string | null>;
  /** Calls create_league_invitation. Throws on a transport failure (the message is never returned to the client). */
  createInvitation(params: CreateParams): Promise<CreateOutcome>;
  /** 32 random bytes, base64url (43 characters). */
  newToken(): string;
  log(entry: LogEntry): void;
}

const UUID = /^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$/i;

export function json(body: unknown, status: number): Response {
  return new Response(JSON.stringify(body), {
    status,
    headers: { "Content-Type": "application/json" },
  });
}

export async function handleInvite(req: Request, deps: InviteDeps): Promise<Response> {
  if (req.method !== "POST") {
    return json({ error: "method_not_allowed" }, 405);
  }

  const accessToken = bearerToken(req.headers.get("Authorization"));
  if (accessToken === null) {
    return refuse(deps, 401, "unauthorized");
  }
  const invitedBy = await deps.authenticate(accessToken);
  if (invitedBy === null) {
    return refuse(deps, 401, "unauthorized");
  }

  let body: unknown;
  try {
    body = await req.json();
  } catch {
    return refuse(deps, 400, "invalid_body");
  }
  if (typeof body !== "object" || body === null || Array.isArray(body)) {
    return refuse(deps, 400, "invalid_body");
  }
  const input = body as Record<string, unknown>;

  if (typeof input.league_id !== "string" || !UUID.test(input.league_id)) {
    return refuse(deps, 400, "invalid_league_id");
  }
  if (typeof input.email !== "string") {
    return refuse(deps, 400, "invalid_email");
  }
  if (input.role !== "admin" && input.role !== "viewer") {
    return refuse(deps, 400, "invalid_role");
  }

  let outcome: CreateOutcome;
  try {
    outcome = await deps.createInvitation({
      leagueId: input.league_id,
      invitedBy,
      email: input.email.trim(),
      role: input.role,
      token: deps.newToken(),
    });
  } catch {
    deps.log({ event: "invite_failed", reason: "transport" });
    return json({ error: "internal" }, 500);
  }

  switch (outcome.code) {
    case "created":
      if (!outcome.invitationId) {
        deps.log({ event: "invite_failed", reason: "no_invitation_id" });
        return json({ error: "internal" }, 500);
      }
      deps.log({ event: "invite_result", outcome: "created" });
      return json({ invitation_id: outcome.invitationId }, 200);
    case "not_league_admin":
      return refuse(deps, 403, "not_league_admin");
    case "rate_limited":
      return refuse(deps, 429, "rate_limited");
    case "already_member":
    case "duplicate_pending":
      return refuse(deps, 409, outcome.code);
    case "invalid_email":
    case "role_not_grantable":
      return refuse(deps, 400, outcome.code);
    default:
      deps.log({ event: "invite_failed", reason: "unexpected_code" });
      return json({ error: "internal" }, 500);
  }
}

function refuse(deps: InviteDeps, status: number, code: string): Response {
  deps.log({ event: "invite_result", outcome: code, status });
  return json({ error: code }, status);
}

function bearerToken(header: string | null): string | null {
  if (header === null) return null;
  const match = /^Bearer\s+(\S+)$/.exec(header.trim());
  return match ? match[1] : null;
}

/** base64url of 32 random bytes; the character set and length satisfy the token rule of the S104 template. */
export function newInviteToken(): string {
  const bytes = new Uint8Array(32);
  crypto.getRandomValues(bytes);
  let binary = "";
  for (const b of bytes) binary += String.fromCharCode(b);
  return btoa(binary).replace(/\+/g, "-").replace(/\//g, "_").replace(/=+$/, "");
}
