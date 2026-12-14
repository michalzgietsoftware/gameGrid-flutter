import {
  assert,
  assertEquals,
  assertFalse,
  assertStringIncludes,
} from "jsr:@std/assert@1.0.19";
import {
  buildMeta,
  canonicalPageUrl,
  DESCRIPTION_MAX,
  escapeHtml,
  genericMeta,
  injectMeta,
  isPreviewBot,
  isUuid,
  leagueMeta,
  limitText,
  matchMeta,
  parseTarget,
  pickLocale,
  TITLE_MAX,
} from "./meta_builder.ts";
import { handleMetaRequest, type HandlerDeps } from "../meta-injection.ts";

const MATCH_ID = "3f2b8c1e-9a4d-4c7b-8e21-5d6f7a8b9c0d";
const LEAGUE_ID = "0b1c2d3e-4f50-4617-8899-aabbccddeeff";
const ANON = "anon-test-key";
const BASE = "https://project.supabase.co";

// Shape of `flutter build web` output (base href already replaced by the build).
const BUILD_INDEX = `<!DOCTYPE html>
<html>
<head>
  <base href="/">

  <meta charset="UTF-8">
  <meta content="IE=Edge" http-equiv="X-UA-Compatible">
  <meta name="description" content="A new Flutter project.">
  <meta name="theme-color" content="#0B5FC9">

  <!-- iOS meta tags & icons -->
  <meta name="mobile-web-app-capable" content="yes">
  <link rel="apple-touch-icon" href="icons/Icon-192.png">

  <title>game_grid</title>
  <link rel="manifest" href="manifest.json">
</head>
<body>
  <script src="flutter_bootstrap.js" async></script>
</body>
</html>
`;

Deno.test("isPreviewBot matches the listed bots, case-insensitively", () => {
  const yes = [
    "facebookexternalhit/1.1",
    "Mozilla/5.0 (compatible; Twitterbot/1.0)",
    "Slackbot-LinkExpanding 1.0 (+https://api.slack.com/robots)",
    "WhatsApp/2.23.20.0",
    "TelegramBot (like TwitterBot)",
    "LinkedInBot/1.0",
    "Discordbot/2.0",
    "Mozilla/5.0 (compatible; Googlebot/2.1)",
    "Mozilla/5.0 (compatible; bingbot/2.0)",
    "whatsapp/2.0",
  ];
  for (const ua of yes) assert(isPreviewBot(ua), `expected bot: ${ua}`);
  const no = [
    "Mozilla/5.0 (iPhone; CPU iPhone OS 17_0) AppleWebKit/605.1.15 Version/17.0 Safari/604.1",
    "Mozilla/5.0 (Windows NT 10.0; Win64; x64) Chrome/120.0 Safari/537.36",
    "Yahoo! Slurp",
    "curl/8.5.0",
    "",
  ];
  for (const ua of no) assertFalse(isPreviewBot(ua), `expected human: ${ua}`);
  assertFalse(isPreviewBot(null));
  assertFalse(isPreviewBot(undefined));
});

Deno.test("isUuid accepts only the canonical uuid text form", () => {
  assert(isUuid(MATCH_ID));
  assert(isUuid(MATCH_ID.toUpperCase()));
  assert(isUuid("00000000-0000-0000-0000-000000000000"));
  for (
    const bad of [
      "",
      "not-a-uuid",
      `${MATCH_ID}\n`,
      ` ${MATCH_ID}`,
      `${MATCH_ID}&select=*`,
      `${MATCH_ID}/..`,
      "3f2b8c1e9a4d4c7b8e215d6f7a8b9c0d",
      "eq.3f2b8c1e-9a4d-4c7b-8e21-5d6f7a8b9c0d",
    ]
  ) {
    assertFalse(isUuid(bad), `expected invalid: ${JSON.stringify(bad)}`);
  }
});

Deno.test("escapeHtml escapes & < > \" ' and leaves other text alone", () => {
  assertEquals(escapeHtml(`&<>"'`), "&amp;&lt;&gt;&quot;&#39;");
  assertEquals(escapeHtml("Ola & Łukasz"), "Ola &amp; Łukasz");
  assertEquals(escapeHtml("&amp;"), "&amp;amp;");
});

Deno.test("limitText keeps short text and cuts long text so the escaped form fits", () => {
  assertEquals(limitText("  Team\n  A ", 70), "Team A");
  const long = "x".repeat(300);
  const cut = limitText(long, 70);
  assert(escapeHtml(cut).length <= 70);
  assert(cut.endsWith("…"));
  // Entity-heavy text: every "&" and quote expands, the cut must never leave a partial entity.
  const entities = "&\"'<>".repeat(60);
  for (const max of [70, 71, 13, 2]) {
    const out = escapeHtml(limitText(entities, max));
    assert(out.length <= max, `length ${out.length} > ${max}`);
    assertFalse(
      /&(?!(amp|lt|gt|quot|#39);)/.test(out),
      `partial entity in ${out}`,
    );
  }
  // Astral characters are cut as whole code points.
  const emoji = limitText("🏐".repeat(50), 20);
  assert(!emoji.includes("�"));
  assert(escapeHtml(emoji).length <= 20);
});

Deno.test("parseTarget maps the three public paths and rejects others", () => {
  assertEquals(parseTarget(`/matches/${MATCH_ID}`), {
    kind: "match",
    id: MATCH_ID,
  });
  assertEquals(parseTarget(`/matches/${MATCH_ID}/`), {
    kind: "match",
    id: MATCH_ID,
  });
  assertEquals(parseTarget(`/public/leagues/${LEAGUE_ID}`), {
    kind: "publicLeague",
    id: LEAGUE_ID,
  });
  assertEquals(parseTarget(`/leagues/${LEAGUE_ID}`), {
    kind: "league",
    id: LEAGUE_ID,
  });
  assertEquals(parseTarget("/matches/%E0%A4%A"), { kind: "match", id: "" });
  assertEquals(parseTarget("/"), null);
  assertEquals(parseTarget("/dashboard"), null);
  assertEquals(parseTarget("/matches"), null);
  assertEquals(parseTarget(`/matches/${MATCH_ID}/extra`), null);
  assertEquals(parseTarget("/referee/abc"), null);
});

Deno.test("pickLocale reads Accept-Language with q-values, default en", () => {
  assertEquals(pickLocale("pl-PL,pl;q=0.9,en;q=0.8"), "pl");
  assertEquals(pickLocale("de-DE,en;q=0.8"), "en");
  assertEquals(pickLocale("de-DE,pl;q=0.5,en;q=0.7"), "en");
  assertEquals(pickLocale("de-DE,pl;q=0.5"), "pl");
  assertEquals(pickLocale("pl;q=0,en"), "en");
  assertEquals(pickLocale("fr"), "en");
  assertEquals(pickLocale(""), "en");
  assertEquals(pickLocale(null), "en");
});

Deno.test("canonicalPageUrl strips query and fragment", () => {
  const url = new URL(`https://app.example/matches/${MATCH_ID}?tab=x#top`);
  assertEquals(
    canonicalPageUrl(url),
    `https://app.example/matches/${MATCH_ID}`,
  );
});

Deno.test("buildMeta limits title to 70 and description to 200 after escaping", () => {
  const meta = buildMeta({
    title: "<".repeat(200),
    description: "&".repeat(400),
    url: "https://x.example/matches/1",
    image: "https://x.example/icons/Icon-512.png",
    locale: "en",
  });
  const title = /<title>([^<]*)<\/title>/.exec(meta)?.[1] ?? "";
  const description =
    /<meta name="description" content="([^"]*)">/.exec(meta)?.[1] ?? "";
  assert(title.length <= TITLE_MAX, `title ${title.length}`);
  assert(
    description.length <= DESCRIPTION_MAX,
    `description ${description.length}`,
  );
  assertFalse(/&(?!(amp|lt|gt|quot|#39);)/.test(title + description));
});

Deno.test("injectMeta replaces existing title, description, og and twitter tags", () => {
  const meta = buildMeta({
    title: "Mecz: A - B",
    description: "Liga - Sezon. Zaplanowany",
    url: "https://x.example/matches/1",
    image: "https://x.example/icons/Icon-512.png",
    locale: "pl",
  });
  const html = injectMeta(BUILD_INDEX, meta);
  assertEquals(html.match(/<title>/g)?.length, 1);
  assertFalse(html.includes("game_grid</title>"));
  assertFalse(html.includes("A new Flutter project."));
  assertStringIncludes(
    html,
    '<meta property="og:title" content="Mecz: A - B">',
  );
  assertStringIncludes(html, '<meta name="twitter:card" content="summary">');
  assertStringIncludes(html, '<meta property="og:locale" content="pl_PL">');
  // Untouched head content and the body stay as they were.
  assertStringIncludes(html, '<meta name="theme-color" content="#0B5FC9">');
  assertStringIncludes(html, '<link rel="manifest" href="manifest.json">');
  assertStringIncludes(
    html,
    '<script src="flutter_bootstrap.js" async></script>',
  );
  assertEquals(html.match(/og:title/g)?.length, 1);
});

Deno.test("injectMeta inserts the tags when the head has none and keeps other meta", () => {
  const bare =
    `<html><head><meta name="viewport" content="width=device-width"></head><body>x</body></html>`;
  const html = injectMeta(
    bare,
    buildMeta({
      title: "T",
      description: "D",
      url: "https://x.example/",
      image: "https://x.example/i.png",
      locale: "en",
    }),
  );
  assertStringIncludes(
    html,
    '<meta name="viewport" content="width=device-width">',
  );
  assertStringIncludes(html, "<title>T</title>");
  assertStringIncludes(
    html,
    '<meta property="og:image" content="https://x.example/i.png">',
  );
  assert(html.indexOf("<title>T</title>") < html.indexOf("</head>"));
  assertStringIncludes(html, "</head><body>x</body></html>");
  // A viewport tag whose content mentions "name=description" is not treated as a description tag.
  const tricky =
    `<html><head><meta name="viewport" content="name=description"></head></html>`;
  assertStringIncludes(
    injectMeta(tricky, "<title>T</title>"),
    'content="name=description"',
  );
});

Deno.test("injectMeta returns the input unchanged without a head end", () => {
  const body = "<html><body>no head</body></html>";
  assertEquals(injectMeta(body, "<title>T</title>"), body);
});

Deno.test("a malicious team name is inert text in the meta", () => {
  const evil = `"><script>alert(1)</script>`;
  const meta = matchMeta({
    status: "SCHEDULED",
    scheduled_at: "2026-12-09T10:00:00Z",
    home_team: { name: evil },
    away_team: { name: "Beta" },
    league: { name: "Liga", season_name: "2026" },
  }, "en");
  const html = buildMeta({
    ...meta,
    url: "https://x.example/m",
    image: "https://x.example/i.png",
    locale: "en",
  });
  assertFalse(html.includes("<script"));
  assertFalse(html.includes('"><'));
  assertStringIncludes(html, "&quot;&gt;&lt;script&gt;alert(1)&lt;/script&gt;");
  const injected = injectMeta(BUILD_INDEX, html);
  assertFalse(injected.includes("<script>alert"));
  assertEquals(injected.match(/<script/g)?.length, 1); // only the Flutter bootstrap script
});

Deno.test("match meta: EN and PL texts, result and scheduled states", () => {
  const row = {
    status: "FINISHED",
    scheduled_at: "2026-12-09T10:00:00Z",
    home_score: 3,
    away_score: 1,
    home_team: { name: "Alfa" },
    away_team: { name: "Beta" },
    league: { name: "Liga Jesienna", season_name: "2026/27" },
  };
  assertEquals(matchMeta(row, "en"), {
    title: "Match: Alfa vs Beta",
    description: "Liga Jesienna - 2026/27. 2026-12-09. Result 3:1",
  });
  assertEquals(matchMeta(row, "pl"), {
    title: "Mecz: Alfa - Beta",
    description: "Liga Jesienna - 2026/27. 2026-12-09. Wynik 3:1",
  });
  const scheduled = {
    ...row,
    status: "SCHEDULED",
    home_score: null,
    away_score: null,
  };
  assertEquals(
    matchMeta(scheduled, "en").description,
    "Liga Jesienna - 2026/27. 2026-12-09. Scheduled",
  );
  assertEquals(
    matchMeta(scheduled, "pl").description,
    "Liga Jesienna - 2026/27. 2026-12-09. Zaplanowany",
  );
  // A missing team name falls back to the generic meta.
  assertEquals(matchMeta({ ...row, away_team: null }, "pl"), genericMeta("pl"));
});

Deno.test("league meta and generic meta, EN and PL", () => {
  assertEquals(leagueMeta({ name: "Liga A", season_name: "2026" }, "en"), {
    title: "League: Liga A",
    description: "2026. Standings and match schedule of a public league.",
  });
  assertEquals(leagueMeta({ name: "Liga A", season_name: "2026" }, "pl"), {
    title: "Liga: Liga A",
    description: "2026. Tabela i terminarz meczów publicznej ligi.",
  });
  assertEquals(genericMeta("en").title, "GameGrid-volley");
  assertStringIncludes(genericMeta("pl").description, "Zarządzanie");
  assertEquals(leagueMeta({}, "en"), genericMeta("en"));
});

// ---- Handler tests: stubbed fetch and a fake context.

interface Call {
  url: string;
  init: RequestInit;
}

function stubDeps(
  respond: (url: string, init: RequestInit) => Promise<Response> | Response,
  overrides: Partial<HandlerDeps> = {},
): { deps: HandlerDeps; calls: Call[] } {
  const calls: Call[] = [];
  const env: Record<string, string> = {
    SUPABASE_URL: BASE,
    SUPABASE_ANON_KEY: ANON,
  };
  const deps: HandlerDeps = {
    fetch: (url, init) => {
      calls.push({ url, init });
      return Promise.resolve(respond(url, init));
    },
    env: (name) => env[name],
    timeoutMs: 2000,
    ...overrides,
  };
  return { deps, calls };
}

function fakeContext(body = BUILD_INDEX, status = 200) {
  const state = { nextCalls: 0 };
  return {
    state,
    context: {
      next: () => {
        state.nextCalls++;
        return Promise.resolve(
          new Response(body, {
            status,
            headers: {
              "content-type": "text/html; charset=utf-8",
              "cache-control": "no-cache",
              "content-length": String(body.length),
              etag: '"app-v1"',
            },
          }),
        );
      },
    },
  };
}

function jsonResponse(body: unknown): Response {
  return new Response(JSON.stringify(body), {
    status: 200,
    headers: { "content-type": "application/json" },
  });
}

function request(path: string, ua: string | null, lang?: string): Request {
  const headers = new Headers();
  if (ua !== null) headers.set("user-agent", ua);
  if (lang) headers.set("accept-language", lang);
  return new Request(`https://gamegrid.example${path}`, { headers });
}

const BOT_UA = "WhatsApp/2.23.20.0";
const HUMAN_UA = "Mozilla/5.0 (Windows NT 10.0) Chrome/120.0 Safari/537.36";
const MATCH_ROW = {
  id: MATCH_ID,
  status: "FINISHED",
  scheduled_at: "2026-12-09T10:00:00Z",
  home_score: 3,
  away_score: 2,
  home_team: { name: "Alfa" },
  away_team: { name: "Beta" },
  league: { name: "Liga", season_name: "2026" },
};

// Regression: the code builds text with template literals and only calls String.replace with a ""
// replacement, so `$&`, `$'` and `$1` (special in replacement patterns) must stay literal.
const DOLLAR_NAMES = { team: "$&", away: "$'", league: "$1", season: "$`$&" };

Deno.test("matchMeta and buildMeta keep $&, $' and $1 literal", () => {
  const meta = matchMeta(
    {
      ...MATCH_ROW,
      home_team: { name: DOLLAR_NAMES.team },
      away_team: { name: DOLLAR_NAMES.away },
      league: { name: DOLLAR_NAMES.league, season_name: DOLLAR_NAMES.season },
    },
    "en",
  );
  assertEquals(meta.title, `Match: $& vs $'`);
  assertStringIncludes(meta.description, "$1 - $`$&");
  const html = injectMeta(
    "<html><head><title>x</title></head><body></body></html>",
    buildMeta({
      ...meta,
      url: "https://gamegrid.example/matches/x",
      image: "https://gamegrid.example/icons/Icon-512.png",
      locale: "en",
    }),
  );
  assertStringIncludes(html, "<title>Match: $&amp; vs $&#39;</title>");
  assertStringIncludes(html, "$1 - $`$&amp;");
});

Deno.test("handler: $&, $' and $1 in team and league names reach the page literally", async () => {
  const row = {
    ...MATCH_ROW,
    home_team: { name: DOLLAR_NAMES.team },
    away_team: { name: DOLLAR_NAMES.away },
    league: { name: DOLLAR_NAMES.league, season_name: DOLLAR_NAMES.season },
  };
  const { deps } = stubDeps(() => jsonResponse([row]));
  const { context } = fakeContext();
  const res = await handleMetaRequest(
    request(`/matches/${MATCH_ID}`, BOT_UA),
    context,
    deps,
  );
  const html = await res.text();
  assertStringIncludes(html, "<title>Match: $&amp; vs $&#39;</title>");
  assertStringIncludes(html, "$1");
});

Deno.test("handler: bot gets injected meta with cache and vary headers", async () => {
  const { deps, calls } = stubDeps(() => jsonResponse([MATCH_ROW]));
  const { context, state } = fakeContext();
  const res = await handleMetaRequest(
    request(`/matches/${MATCH_ID}?x=1`, BOT_UA, "pl-PL,pl;q=0.9"),
    context,
    deps,
  );
  assertEquals(res.status, 200);
  assertEquals(state.nextCalls, 1);
  const html = await res.text();
  assertStringIncludes(html, "<title>Mecz: Alfa - Beta</title>");
  assertStringIncludes(
    html,
    `<meta property="og:url" content="https://gamegrid.example/matches/${MATCH_ID}">`,
  );
  assertStringIncludes(
    html,
    '<meta property="og:image" content="https://gamegrid.example/icons/Icon-512.png">',
  );
  assertStringIncludes(html, "Wynik 3:2");
  assertEquals(res.headers.get("cache-control"), "public, max-age=300");
  assertStringIncludes(res.headers.get("vary") ?? "", "User-Agent");
  assertEquals(res.headers.get("content-type"), "text/html; charset=utf-8");
  assertEquals(res.headers.get("etag"), null);
  assertEquals(res.headers.get("content-length"), null);
  assertEquals(calls.length, 1);
});

Deno.test("handler: human passes through untouched without a fetch", async () => {
  const { deps, calls } = stubDeps(() => jsonResponse([MATCH_ROW]));
  const { context, state } = fakeContext();
  const res = await handleMetaRequest(
    request(`/matches/${MATCH_ID}`, HUMAN_UA),
    context,
    deps,
  );
  assertEquals(state.nextCalls, 1);
  assertEquals(calls.length, 0);
  assertEquals(res.headers.get("cache-control"), "no-cache");
  assertEquals(await res.text(), BUILD_INDEX);
});

Deno.test("handler: non-UUID id gives generic meta and no fetch", async () => {
  const { deps, calls } = stubDeps(() => jsonResponse([MATCH_ROW]));
  const { context } = fakeContext();
  const res = await handleMetaRequest(
    request("/matches/abc%26select%3D*", BOT_UA),
    context,
    deps,
  );
  assertEquals(calls.length, 0);
  assertStringIncludes(await res.text(), "<title>GameGrid-volley</title>");
});

Deno.test("handler: unknown and private entities give the same generic response", async () => {
  const answer = async (path: string, rows: unknown[]) => {
    const { deps, calls } = stubDeps(() => jsonResponse(rows));
    const { context } = fakeContext();
    const res = await handleMetaRequest(
      request(path, BOT_UA, "en"),
      context,
      deps,
    );
    return { status: res.status, body: await res.text(), calls };
  };
  const unknown = await answer(`/matches/${MATCH_ID}`, []);
  const privateLeague = await answer(`/matches/${MATCH_ID}`, []);
  const privateLeaguePage = await answer(`/public/leagues/${LEAGUE_ID}`, []);
  assertEquals(unknown.status, 200);
  assertEquals(unknown.body, privateLeague.body);
  assertStringIncludes(unknown.body, "<title>GameGrid-volley</title>");
  assertStringIncludes(privateLeaguePage.body, "<title>GameGrid-volley</title>");
  assertStringIncludes(
    unknown.calls[0].url,
    `${BASE}/rest/v1/matches?id=eq.${MATCH_ID}&`,
  );
});

Deno.test("handler: fetch rejection falls back to the app response", async () => {
  const { deps } = stubDeps(() =>
    Promise.reject(new TypeError("network down"))
  );
  const { context, state } = fakeContext();
  const res = await handleMetaRequest(
    request(`/matches/${MATCH_ID}`, BOT_UA),
    context,
    deps,
  );
  assertEquals(state.nextCalls, 1);
  assertEquals(res.headers.get("cache-control"), "no-cache");
  assertEquals(await res.text(), BUILD_INDEX);
});

Deno.test("handler: upstream error status falls back to the app response", async () => {
  const { deps } = stubDeps(() => new Response("boom", { status: 500 }));
  const { context } = fakeContext();
  const res = await handleMetaRequest(
    request(`/matches/${MATCH_ID}`, BOT_UA),
    context,
    deps,
  );
  assertEquals(await res.text(), BUILD_INDEX);
});

Deno.test("handler: timeout falls back to the app response", async () => {
  // The stub ignores the abort signal, so only the race in the handler can end the request.
  const { deps } = stubDeps(() => new Promise<Response>(() => {}), {
    timeoutMs: 20,
  });
  const { context, state } = fakeContext();
  const started = Date.now();
  const res = await handleMetaRequest(
    request(`/matches/${MATCH_ID}`, BOT_UA),
    context,
    deps,
  );
  assert(Date.now() - started < 1000);
  assertEquals(state.nextCalls, 1);
  assertEquals(await res.text(), BUILD_INDEX);
});

Deno.test("handler: public league gets league meta and filters on is_public", async () => {
  const { deps, calls } = stubDeps(() =>
    jsonResponse([{ name: "Liga A", season_name: "2026" }])
  );
  const { context } = fakeContext();
  const res = await handleMetaRequest(
    request(`/public/leagues/${LEAGUE_ID}`, BOT_UA, "en"),
    context,
    deps,
  );
  assertStringIncludes(await res.text(), "<title>League: Liga A</title>");
  assertStringIncludes(calls[0].url, "is_public=eq.true");
});

Deno.test("handler: owner route /leagues/:id gets generic meta and no fetch", async () => {
  const { deps, calls } = stubDeps(() =>
    jsonResponse([{ name: "Secret", season_name: "x" }])
  );
  const { context } = fakeContext();
  const res = await handleMetaRequest(
    request(`/leagues/${LEAGUE_ID}`, BOT_UA, "pl"),
    context,
    deps,
  );
  assertEquals(calls.length, 0);
  const html = await res.text();
  assertStringIncludes(html, "<title>GameGrid-volley</title>");
  assertFalse(html.includes("Secret"));
});

Deno.test("handler: missing anon key config passes through", async () => {
  const { deps, calls } = stubDeps(() => jsonResponse([MATCH_ROW]), {
    env: () => undefined,
  });
  const { context } = fakeContext();
  const res = await handleMetaRequest(
    request(`/matches/${MATCH_ID}`, BOT_UA),
    context,
    deps,
  );
  assertEquals(calls.length, 0);
  assertEquals(await res.text(), BUILD_INDEX);
});

Deno.test("handler: the anon key is the only credential sent", async () => {
  const { deps, calls } = stubDeps(() => jsonResponse([MATCH_ROW]));
  const { context } = fakeContext();
  await (await handleMetaRequest(
    request(`/matches/${MATCH_ID}`, BOT_UA),
    context,
    deps,
  )).text();
  const headers = calls[0].init.headers as Record<string, string>;
  assertEquals(headers.apikey, ANON);
  assertEquals(headers.Authorization, `Bearer ${ANON}`);
});

Deno.test("handler: non-HTML upstream response is returned untouched", async () => {
  const { deps } = stubDeps(() => jsonResponse([MATCH_ROW]));
  const context = {
    next: () =>
      Promise.resolve(
        new Response("{}", { headers: { "content-type": "application/json" } }),
      ),
  };
  const res = await handleMetaRequest(
    request(`/matches/${MATCH_ID}`, BOT_UA),
    context,
    deps,
  );
  assertEquals(await res.text(), "{}");
});

Deno.test("handler: a path outside the three routes is passed through", async () => {
  const { deps, calls } = stubDeps(() => jsonResponse([MATCH_ROW]));
  const { context, state } = fakeContext();
  await handleMetaRequest(request("/dashboard", BOT_UA), context, deps);
  assertEquals(state.nextCalls, 1);
  assertEquals(calls.length, 0);
});
