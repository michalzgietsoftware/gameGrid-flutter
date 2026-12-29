// CORS for admin-account (S144), a copy of the delete-account module (S134), the same rules as invite-member (S61). The web app calls the function from the
// browser, so every response, the 4xx and 5xx ones included, carries the CORS headers, and the preflight (OPTIONS)
// is answered with 204.
//
// The allowed origin is never `*`. The allow-list is the function env: SITE_URL (the app's own origin) plus
// the optional CORS_ALLOWED_ORIGINS (comma-separated, for a second origin). A foreign origin gets no
// Access-Control-Allow-Origin header, so the browser refuses to hand the response to that page. Requests
// without an Origin header (curl, server calls) are not affected by CORS and get the same responses.

export const ALLOWED_HEADERS = "authorization, apikey, content-type, x-client-info";
export const ALLOWED_METHODS = "POST, OPTIONS";

/** The allow-list from the function env. Empty or missing values are skipped; an origin is kept as written
 *  without a trailing slash. */
export function allowedOrigins(siteUrl: string | undefined, extra: string | undefined): string[] {
  const values = [siteUrl ?? "", ...(extra ?? "").split(",")];
  const origins: string[] = [];
  for (const value of values) {
    const origin = value.trim().replace(/\/+$/, "");
    if (origin !== "" && !origins.includes(origin)) origins.push(origin);
  }
  return origins;
}

/** The CORS headers for a request from [origin]. A listed origin gets Allow-Origin; `Vary: Origin` is always
 *  set, so a cache never mixes the answers of two origins. */
export function corsHeaders(origin: string | null, allowed: string[]): Headers {
  const headers = new Headers();
  headers.set("Vary", "Origin");
  if (origin !== null && allowed.includes(origin)) {
    headers.set("Access-Control-Allow-Origin", origin);
  }
  headers.set("Access-Control-Allow-Headers", ALLOWED_HEADERS);
  headers.set("Access-Control-Allow-Methods", ALLOWED_METHODS);
  return headers;
}

/** Copies [response] with the CORS headers added (the body and the status are kept). */
export function withCorsHeaders(response: Response, origin: string | null, allowed: string[]): Response {
  const headers = new Headers(response.headers);
  for (const [name, value] of corsHeaders(origin, allowed)) {
    headers.set(name, value);
  }
  return new Response(response.body, { status: response.status, statusText: response.statusText, headers });
}

/** Runs the request through [run] with CORS applied: OPTIONS is answered here (204, no body), every other
 *  response gets the CORS headers. [run] is not called for a preflight. */
export async function withCors(
  req: Request,
  allowed: string[],
  run: (req: Request) => Promise<Response>,
): Promise<Response> {
  const origin = req.headers.get("Origin");
  if (req.method === "OPTIONS") {
    return new Response(null, { status: 204, headers: corsHeaders(origin, allowed) });
  }
  return withCorsHeaders(await run(req), origin, allowed);
}
