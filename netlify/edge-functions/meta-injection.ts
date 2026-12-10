// Netlify edge function for per-page link-preview meta (spec S68, decision 0001).
// Bots only: every other request goes to context.next() untouched. The anon key is the only
// credential read here; it is never logged. Every failure falls back to the app response.
import {
  buildMeta,
  canonicalPageUrl,
  genericMeta,
  injectMeta,
  isPreviewBot,
  isUuid,
  leagueMeta,
  type LeagueRow,
  type Locale,
  matchMeta,
  type MatchRow,
  type MetaTarget,
  type PageMeta,
  parseTarget,
  pickLocale,
} from "./lib/meta_builder.ts";

/** Path of the static VolleyRef logo (web/icons, copied to build/web/icons). */
export const LOGO_PATH = "/icons/Icon-512.png";
export const FETCH_TIMEOUT_MS = 2000;
export const CACHE_CONTROL = "public, max-age=300";
export const VARY = "User-Agent, Accept-Language";
const HEAD_END = /<\/head\s*>/i;

/** The part of the Netlify edge context this function uses. */
export interface EdgeContext {
  next(): Promise<Response>;
}

/** Injectable dependencies; the default export uses the real fetch and Deno.env. */
export interface HandlerDeps {
  fetch: (input: string, init: RequestInit) => Promise<Response>;
  env: (name: string) => string | undefined;
  timeoutMs: number;
}

export function defaultDeps(): HandlerDeps {
  return {
    fetch: (input, init) => fetch(input, init),
    env: (name) => {
      try {
        return Deno.env.get(name);
      } catch {
        return undefined;
      }
    },
    timeoutMs: FETCH_TIMEOUT_MS,
  };
}

const MATCH_SELECT = [
  "id",
  "status",
  "scheduled_at",
  "home_score",
  "away_score",
  "home_team:teams!home_team_id(name)",
  "away_team:teams!away_team_id(name)",
  "league:leagues(name,season_name)",
].join(",");

/** `<base>/rest/v1/<table>?<query>`. Callers pass a query built from a validated, encoded uuid. */
function restUrl(base: string, table: string, query: string): string {
  return `${base}/rest/v1/${table}?${query}`;
}

/** Fetches one row with the anon key, failing on timeout, non-2xx status or a non-array body. */
async function fetchRows(
  deps: HandlerDeps,
  url: string,
  anonKey: string,
): Promise<unknown[]> {
  const controller = new AbortController();
  let timer: ReturnType<typeof setTimeout> | undefined;
  const timeout = new Promise<never>((_, reject) => {
    timer = setTimeout(() => {
      controller.abort();
      reject(new Error("timeout"));
    }, deps.timeoutMs);
  });
  const work = (async () => {
    const response = await deps.fetch(url, {
      method: "GET",
      headers: {
        apikey: anonKey,
        Authorization: `Bearer ${anonKey}`,
        Accept: "application/json",
      },
      signal: controller.signal,
    });
    if (!response.ok) throw new Error("upstream status");
    const body: unknown = await response.json();
    if (!Array.isArray(body)) throw new Error("unexpected body");
    return body;
  })();
  try {
    return await Promise.race([work, timeout]);
  } finally {
    clearTimeout(timer);
  }
}

/**
 * Meta for one target. Unknown, private, owner-route and malformed-id targets get the generic meta
 * without a fetch (or with a fetch that returns no row for the anon key). Throws on any failure.
 */
export async function resolveMeta(
  target: MetaTarget,
  locale: Locale,
  deps: HandlerDeps,
): Promise<PageMeta> {
  if (target.kind === "league" || !isUuid(target.id)) {
    return genericMeta(locale);
  }
  const env = readEnv(deps);
  if (!env) throw new Error("not configured");
  const id = encodeURIComponent(target.id);
  if (target.kind === "match") {
    const url = restUrl(
      env.base,
      "matches",
      `id=eq.${id}&select=${encodeURIComponent(MATCH_SELECT)}`,
    );
    const rows = await fetchRows(deps, url, env.anonKey);
    return rows.length === 0
      ? genericMeta(locale)
      : matchMeta(rows[0] as MatchRow, locale);
  }
  const url = restUrl(
    env.base,
    "leagues",
    `id=eq.${id}&is_public=eq.true&select=${
      encodeURIComponent("name,season_name")
    }`,
  );
  const rows = await fetchRows(deps, url, env.anonKey);
  return rows.length === 0
    ? genericMeta(locale)
    : leagueMeta(rows[0] as LeagueRow, locale);
}

function readEnv(deps: HandlerDeps): { base: string; anonKey: string } | null {
  const rawUrl = deps.env("SUPABASE_URL")?.trim();
  const anonKey = deps.env("SUPABASE_ANON_KEY")?.trim();
  if (!rawUrl || !anonKey) return null;
  return { base: rawUrl.replace(/\/+$/, ""), anonKey };
}

/**
 * Builds the head tags for a bot request, or returns null when the request needs no meta (humans,
 * other paths). Throws when the data cannot be read; the caller then passes the request through.
 */
async function prepareMeta(
  request: Request,
  deps: HandlerDeps,
): Promise<string | null> {
  if (!isPreviewBot(request.headers.get("user-agent"))) return null;
  const url = new URL(request.url);
  const target = parseTarget(url.pathname);
  if (!target) return null;
  const locale = pickLocale(request.headers.get("accept-language"));
  const meta = await resolveMeta(target, locale, deps);
  return buildMeta({
    ...meta,
    url: canonicalPageUrl(url),
    image: `${url.origin}${LOGO_PATH}`,
    locale,
  });
}

/**
 * Copies the app response with the injected head. A response without a `</head>` (or a read error)
 * is returned with its original body, so the app is never replaced by a broken document.
 */
async function injectIntoResponse(
  upstream: Response,
  metaHtml: string,
): Promise<Response> {
  const type = upstream.headers.get("content-type") ?? "";
  if (!upstream.ok || !type.includes("text/html")) return upstream;
  let html: string;
  try {
    html = await upstream.text();
  } catch {
    return upstream;
  }
  const headers = new Headers(upstream.headers);
  // The body is decoded above, so the length and encoding of the upstream copy no longer apply.
  headers.delete("content-length");
  headers.delete("content-encoding");
  if (!HEAD_END.test(html)) {
    return new Response(html, { status: upstream.status, headers });
  }
  headers.delete("etag");
  headers.delete("last-modified");
  headers.set("content-type", "text/html; charset=utf-8");
  headers.set("cache-control", CACHE_CONTROL);
  headers.set("vary", VARY);
  return new Response(injectMeta(html, metaHtml), {
    status: upstream.status,
    statusText: upstream.statusText,
    headers,
  });
}

/**
 * The edge handler. Exported for tests; the default export below is the Netlify entry point.
 * Never throws on a data or parsing failure: such requests get the app response from context.next().
 */
export async function handleMetaRequest(
  request: Request,
  context: EdgeContext,
  deps: HandlerDeps = defaultDeps(),
): Promise<Response> {
  let metaHtml: string | null = null;
  try {
    metaHtml = await prepareMeta(request, deps);
  } catch {
    metaHtml = null;
  }
  if (metaHtml === null) return context.next();
  const upstream = await context.next();
  return injectIntoResponse(upstream, metaHtml);
}

export default function metaInjection(
  request: Request,
  context: EdgeContext,
): Promise<Response> {
  return handleMetaRequest(request, context);
}
