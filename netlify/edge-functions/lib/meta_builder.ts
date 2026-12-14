// Pure helpers for the link-preview meta (spec S68, decision 0001). This module imports nothing
// runtime-specific, so it runs under `deno test` and in the Netlify edge runtime alike.
// Texts are English and Polish only; they mirror the ARB keys `matchTitle`, `matchLeagueLink`,
// `leagueTitle` and `appTitle` where those exist (the edge runtime cannot read the ARB files).

export type Locale = "en" | "pl";

/** Plain text (not escaped) of the `<title>` and the description. */
export interface PageMeta {
  title: string;
  description: string;
}

/** Row of `matches` as returned by the PostgREST select in meta-injection.ts. */
export interface MatchRow {
  status?: string | null;
  scheduled_at?: string | null;
  home_score?: number | null;
  away_score?: number | null;
  home_team?: { name?: string | null } | null;
  away_team?: { name?: string | null } | null;
  league?: { name?: string | null; season_name?: string | null } | null;
}

/** Row of `leagues` as returned by the PostgREST select in meta-injection.ts. */
export interface LeagueRow {
  name?: string | null;
  season_name?: string | null;
}

export type MetaTargetKind = "match" | "publicLeague" | "league";

export interface MetaTarget {
  kind: MetaTargetKind;
  /** The decoded id from the path; not yet validated as a uuid. */
  id: string;
}

export const TITLE_MAX = 70;
export const DESCRIPTION_MAX = 200;
export const SITE_NAME = "GameGrid-volley";

/** Substrings (matched case-insensitively) of the user agents that receive the meta. */
const BOT_TOKENS = [
  "facebookexternalhit",
  "Twitterbot",
  "Slackbot",
  "WhatsApp",
  "TelegramBot",
  "LinkedInBot",
  "Discordbot",
  "Googlebot",
  "bingbot",
];

const UUID_PATTERN =
  /^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$/i;

const ESCAPES: Record<string, string> = {
  "&": "&amp;",
  "<": "&lt;",
  ">": "&gt;",
  '"': "&quot;",
  "'": "&#39;",
};

const ELLIPSIS = "…";

/** True when the user agent is one of the link-preview and search bots of the S68 list. */
export function isPreviewBot(userAgent: string | null | undefined): boolean {
  if (!userAgent) return false;
  const lower = userAgent.toLowerCase();
  return BOT_TOKENS.some((token) => lower.includes(token.toLowerCase()));
}

/** True for the canonical lower or upper case uuid text form only (no whitespace, no suffix). */
export function isUuid(id: string): boolean {
  return UUID_PATTERN.test(id);
}

/** Escapes the five HTML-significant characters for an attribute value or a text node. */
export function escapeHtml(text: string): string {
  return text.replace(/[&<>"']/g, (ch) => ESCAPES[ch]);
}

/**
 * Shortens plain text so that its escaped form has at most `max` characters. Whitespace and control
 * characters are collapsed first. The cut is made between code points of the plain text, so an
 * entity is never split; the result ends with an ellipsis (one character) when it was cut.
 */
export function limitText(text: string, max: number): string {
  const clean = text
    .replace(/\p{Cc}+/gu, " ")
    .replace(/\s+/g, " ")
    .trim();
  if (escapeHtml(clean).length <= max) return clean;
  const budget = max - ELLIPSIS.length;
  let out = "";
  let used = 0;
  for (const ch of clean) {
    const size = escapeHtml(ch).length;
    if (used + size > budget) break;
    out += ch;
    used += size;
  }
  return out.trimEnd() + ELLIPSIS;
}

/** The request URL without its query and fragment: `https://host/path`. */
export function canonicalPageUrl(url: URL): string {
  return `${url.origin}${url.pathname}`;
}

/**
 * Picks `pl` or `en` from an Accept-Language header, honouring q-values. Anything else (or a
 * missing header) gives `en`.
 */
export function pickLocale(acceptLanguage: string | null | undefined): Locale {
  if (!acceptLanguage) return "en";
  const ranked = acceptLanguage
    .split(",")
    .map((part, index) => {
      const [tag, ...params] = part.trim().split(";");
      const qParam = params.find((p) => p.trim().startsWith("q="));
      const q = qParam ? Number(qParam.trim().slice(2)) : 1;
      return {
        primary: tag.trim().split("-")[0].toLowerCase(),
        q: Number.isNaN(q) ? 0 : q,
        index,
      };
    })
    .filter((entry) => entry.q > 0)
    .sort((a, b) => b.q - a.q || a.index - b.index);
  for (const entry of ranked) {
    if (entry.primary === "pl") return "pl";
    if (entry.primary === "en") return "en";
  }
  return "en";
}

/**
 * Maps a request pathname to the entity it shows. Returns null for every other path. The id is
 * percent-decoded; a malformed escape yields an id that fails `isUuid`.
 */
export function parseTarget(pathname: string): MetaTarget | null {
  const match = /^\/(matches|public\/leagues|leagues)\/([^/]+)\/?$/.exec(
    pathname,
  );
  if (!match) return null;
  const kind: MetaTargetKind = match[1] === "matches"
    ? "match"
    : match[1] === "public/leagues"
    ? "publicLeague"
    : "league";
  let id: string;
  try {
    id = decodeURIComponent(match[2]);
  } catch {
    id = "";
  }
  return { kind, id };
}

/**
 * Replaces the `<title>`, `<meta name="description">`, `og:*` and `twitter:*` tags inside `<head>`
 * with `metaHtml`. Other head content and the body are not touched. Without a `</head>` the input is
 * returned unchanged, so the caller can detect that nothing was injected.
 */
export function injectMeta(html: string, metaHtml: string): string {
  const headEnd = /<\/head\s*>/i.exec(html);
  if (!headEnd) return html;
  let head = html.slice(0, headEnd.index);
  const rest = html.slice(headEnd.index);
  head = head
    .replace(/<title\b[^>]*>[\s\S]*?<\/title\s*>/gi, "")
    .replace(
      /<meta\s(?:[^>]*?\s)?(?:name|property)\s*=\s*(["'])(?:description|og:[^"']*|twitter:[^"']*)\1[^>]*>/gi,
      "",
    );
  return `${head}  ${metaHtml}\n${rest}`;
}

export interface MetaInput extends PageMeta {
  /** Absolute page URL (og:url). */
  url: string;
  /** Absolute image URL (og:image, twitter:image). */
  image: string;
  locale: Locale;
}

/** The head tags for one page. Title and description are limited and escaped here. */
export function buildMeta(input: MetaInput): string {
  const title = escapeHtml(limitText(input.title, TITLE_MAX));
  const description = escapeHtml(limitText(input.description, DESCRIPTION_MAX));
  const url = escapeHtml(input.url);
  const image = escapeHtml(input.image);
  const ogLocale = input.locale === "pl" ? "pl_PL" : "en_US";
  return [
    `<title>${title}</title>`,
    `<meta name="description" content="${description}">`,
    `<meta property="og:type" content="website">`,
    `<meta property="og:site_name" content="${escapeHtml(SITE_NAME)}">`,
    `<meta property="og:locale" content="${ogLocale}">`,
    `<meta property="og:title" content="${title}">`,
    `<meta property="og:description" content="${description}">`,
    `<meta property="og:url" content="${url}">`,
    `<meta property="og:image" content="${image}">`,
    `<meta name="twitter:card" content="summary">`,
    `<meta name="twitter:title" content="${title}">`,
    `<meta name="twitter:description" content="${description}">`,
    `<meta name="twitter:image" content="${image}">`,
  ].join("\n  ");
}

const TEXTS = {
  en: {
    generic: {
      title: SITE_NAME,
      description:
        "League administration for amateur volleyball: schedules, results and standings.",
    },
    matchTitle: (home: string, away: string) => `Match: ${home} vs ${away}`,
    matchResult: (home: number, away: number) => `Result ${home}:${away}`,
    matchScheduled: "Scheduled",
    leagueTitle: (name: string) => `League: ${name}`,
    leagueDescription: (season: string) =>
      `${season}. Standings and match schedule of a public league.`,
  },
  pl: {
    generic: {
      title: SITE_NAME,
      description:
        "Zarządzanie amatorskimi ligami siatkówki: terminarz, wyniki i tabela.",
    },
    matchTitle: (home: string, away: string) => `Mecz: ${home} - ${away}`,
    matchResult: (home: number, away: number) => `Wynik ${home}:${away}`,
    matchScheduled: "Zaplanowany",
    leagueTitle: (name: string) => `Liga: ${name}`,
    leagueDescription: (season: string) =>
      `${season}. Tabela i terminarz meczów publicznej ligi.`,
  },
} as const;

/** Generic meta: used for the owner route, unknown or private entities and malformed ids. */
export function genericMeta(locale: Locale): PageMeta {
  return { ...TEXTS[locale].generic };
}

function nonEmpty(value: string | null | undefined): string | null {
  const text = value?.trim();
  return text ? text : null;
}

function isoDate(value: string | null | undefined): string | null {
  if (!value) return null;
  const time = Date.parse(value);
  return Number.isNaN(time) ? null : new Date(time).toISOString().slice(0, 10);
}

/** Meta of a match page. Falls back to the generic meta when a name is missing. */
export function matchMeta(row: MatchRow, locale: Locale): PageMeta {
  const home = nonEmpty(row.home_team?.name);
  const away = nonEmpty(row.away_team?.name);
  const league = nonEmpty(row.league?.name);
  const season = nonEmpty(row.league?.season_name);
  if (!home || !away || !league || !season) return genericMeta(locale);
  const t = TEXTS[locale];
  const finished = row.status === "FINISHED" &&
    Number.isInteger(row.home_score) && Number.isInteger(row.away_score);
  const state = finished
    ? t.matchResult(row.home_score as number, row.away_score as number)
    : t.matchScheduled;
  const parts = [`${league} - ${season}`, isoDate(row.scheduled_at), state];
  return {
    title: t.matchTitle(home, away),
    description: parts.filter((part): part is string => part !== null).join(
      ". ",
    ),
  };
}

/** Meta of a public league page. Falls back to the generic meta when the name is missing. */
export function leagueMeta(row: LeagueRow, locale: Locale): PageMeta {
  const name = nonEmpty(row.name);
  const season = nonEmpty(row.season_name);
  if (!name || !season) return genericMeta(locale);
  const t = TEXTS[locale];
  return {
    title: t.leagueTitle(name),
    description: t.leagueDescription(season),
  };
}
