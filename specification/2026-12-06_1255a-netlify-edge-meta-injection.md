# S68 Netlify edge function: per-page meta for link previews

**Status:** Draft | **Release:** v0.7.0 Parity hardening (e2e, polish, cutover) | **ID:** S68

**Depends on:** `2026-12-06_1230-public-match-page.md`, `2026-12-06_1240-public-league-page.md`, `2026-12-06_1250-public-hosting-and-seo-decision.md`

## TLDR

Per decision S47 (option C), a Netlify Edge Function intercepts requests to `/matches/*`, `/public/leagues/*` and `/leagues/*`, and for link-preview and search bots only fetches the entity from Supabase (anon key, PostgREST) and returns the Flutter `index.html` with a per-page `<title>`, description and Open Graph / Twitter tags. Humans (any non-bot user agent) are passed through untouched. A pure function builds and escapes the meta so it is unit-tested without a network.

## Goal

Good WhatsApp/Slack/Facebook previews for shared match and league links with one UI codebase and a tiny server component.

## Non-goals

- Previews for bots ONLY: no server-side rendering of page content, no change for human visitors, no SEO promise for full content.
- No auth: private entities are invisible to the anon key and get the generic meta.
- No image generation (the preview image is the static VolleyRef logo from S73).

## Legacy behaviour reference

See [`docs/legacy/behaviour-inventory.md`](../docs/legacy/behaviour-inventory.md) (search the ids below).

- SCR-MATCH, README (old site was SSR on Netlify); decision S47.

## Files to create / change

| Path | Action | Purpose |
|---|---|---|
| `netlify/edge-functions/meta-injection.ts` | create | handler: bot check, UUID check, fetch (timeout 2 s), call pure functions, `Cache-Control: public, max-age=300`, `Vary: User-Agent`; ANY failure falls back to `context.next()` |
| `netlify/edge-functions/lib/meta_builder.ts` | create | pure functions: `isPreviewBot(userAgent)`, `isUuid(id)`, `escapeHtml(s)`, `buildMeta({title, description, url, image})`, `injectMeta(html, metaHtml)`, `matchMeta(row, locale)`, `leagueMeta(row, locale)` |
| `netlify/edge-functions/lib/meta_builder.test.ts` | create | Deno tests for the pure functions |
| `netlify.toml` | change | enable the commented `[[edge_functions]]` blocks for the three paths |
| `.github/workflows/ci.yml` | change | add a step `denoland/setup-deno` + `deno test netlify/edge-functions/` (guarded by file existence) |
| `agent_docs/ci-cd.md` | change | env vars `SUPABASE_URL`, `SUPABASE_ANON_KEY` for the edge runtime (Netlify site env, TODO) |

## Service API

None in this spec.

## Controller API

None in this spec.

## l10n keys

None new (reuse existing keys; no hardcoded strings).

## Design notes

Edge functions on Netlify run on Deno, so tests use `deno test` and the pure module imports nothing runtime-specific. Request flow: bot -> edge -> Supabase REST (`/rest/v1/matches?id=eq.<uuid>&select=...`, `/rest/v1/leagues?...&is_public=eq.true`) -> HTML with meta. Human -> `context.next()`. Decision record: `docs/decisions/0001-public-pages-hosting-and-seo.md`.

## Acceptance criteria

- [x] Only user agents matching the bot list (facebookexternalhit, Twitterbot, Slackbot, WhatsApp, TelegramBot, LinkedInBot, Discordbot, Googlebot, bingbot) receive injected meta; all others get the unmodified response. (tests: bot table, handler human pass-through)
- [x] Every dynamic value (team names, league name, dates) passes through `escapeHtml` (`& < > " '`) before it enters an attribute or text node; a team named `"><script>alert(1)</script>` produces inert text (test).
- [x] Only values matching the UUID format are used in the PostgREST query; anything else skips the fetch (no filter injection). (tests: UUID table, handler non-UUID id)
- [x] Unknown or private entity (no row for the anon key) returns the generic meta and the same status as the app (never leaks existence). (test: unknown and private responses identical, status 200)
- [x] Fetch failure or timeout falls back to the untouched app response; the function never throws to the client. (tests: fetch rejection, status 500, timeout; a rejecting `context.next()` is not caught, see Backtrack)
- [x] Title at most 70 chars and description at most 200 chars after escaping; locale from `Accept-Language` (en/pl). (tests: truncation, entity-heavy text, PL and EN texts, Accept-Language table)
- [x] Only the anon key is used; no service-role key exists in the function environment. (code: only `SUPABASE_ANON_KEY` is read, test asserts the header; the Netlify site variables are an owner TODO in `hitl-todo.md`)

## Tests to write

- `netlify/edge-functions/lib/meta_builder.test.ts`: bot detection table, UUID check, escape of `<>&"'`, title/description truncation, injection into `<head>` replaces existing `<title>` and `og:*` tags, private/unknown entity yields generic meta, PL and EN texts, `$&`, `$'` and `$1` in names stay literal (pure and handler level)

## Open questions

- Public path for leagues is `/public/leagues/:id` (S45); `/leagues/:id` is the owner route. The function serves meta for the public league only and generic meta for `/leagues/:id` (private by default). Confirm if previews of the owner route are wanted (default: no).

## Done when

- [ ] Acceptance criteria above all checked
- [ ] `flutter analyze` clean and `flutter test` green
- [ ] New strings present in both ARB files, `flutter gen-l10n` run, no hardcoded user-facing strings
- [ ] Relevant micro maps (`lib/**/AGENTS.md`) and `CLAUDE.md` updated if files/ownership changed
- [ ] Roadmap row status updated in `specification/roadmap.md`
- [ ] One PR for this spec only

## Backtrack

1. `netlify.toml`: the `[build] edge_functions = "netlify/edge-functions"` line was enabled together with the `[[edge_functions]]` blocks (the directory setting was commented too; Netlify needs it for the declared functions).
2. `lib/meta_builder.test.ts` holds the handler-level tests as well (the file table names exactly three files). The file is about 600 lines, above the ~400 soft limit; splitting it into `meta-injection.test.ts` would add a fourth file.
3. `lib/meta_builder.ts` exports more than the listed functions: `isUuid`, `limitText`, `canonicalPageUrl`, `pickLocale`, `parseTarget`, `genericMeta`, `MetaInput`. `buildMeta` takes `{title, description, url, image, locale}` (locale drives `og:locale`). `injectMeta` returns the input unchanged when there is no `</head>`, so the handler can pass the app response through. `matchMeta` and `leagueMeta` return `{title, description}` (plain text, escaped by `buildMeta`) and fall back to the generic meta when a name is missing.
4. `/matches/<non-uuid>` and `/public/leagues/<non-uuid>` get the generic meta without any fetch (bots still receive an injected head, not the untouched response). The spec left this open; it keeps the behaviour identical to an unknown entity.
5. `Vary` is `User-Agent, Accept-Language` (the spec says `User-Agent`): the locale changes the injected body, so a cache must key on it too.
6. Injected responses drop `ETag`, `Last-Modified`, `Content-Length` and `Content-Encoding` of the app response (the body is rewritten and decoded).
7. Preview image: `/icons/Icon-512.png` (`web/icons/`, the S73 logo, 512 px) instead of `assets/images/volleyref_logo.png` (192 px). Both exist; the 512 px icon is the better size for link previews. Absolute URL from the request origin.
8. Data queries: matches use PostgREST embeds for team names and the league (`home_team:teams!home_team_id(name)` and so on); public leagues add `is_public=eq.true` explicitly on top of the RLS policy.
9. Meta texts (EN and PL) are in `lib/meta_builder.ts`, not in the ARB files: the edge runtime cannot read `lib/l10n`. They mirror the existing keys `appTitle`, `matchTitle`, `matchLeagueLink` and `leagueTitle` where those exist; the descriptions and status words are new strings for this function only.
10. `date` in the meta is the UTC calendar date (`YYYY-MM-DD`), since the edge runtime has no league time zone.
11. Errors: the fetch is raced against a 2 s timer and aborted with `AbortController`; any failure (including a parse or injection error) returns the app response. A rejection of `context.next()` itself is not caught, because there is no other response to return.
12. CI: `denoland/setup-deno` is pinned to the exact tag `v2.0.5` and `deno-version: '2.9.8'` (both older than two weeks), not a major tag as in `agent_docs/ci-cd.md`. The steps are added to the existing `test` job, guarded by `hashFiles`.
13. Status stays `Draft` (roadmap row unchanged): the Netlify-side behaviour (edge function runtime, env variables, header merge) cannot be verified locally and is an owner TODO.
14. File layout: `meta_builder.ts` and `meta_builder.test.ts` moved from `netlify/edge-functions/` to `netlify/edge-functions/lib/` (names unchanged, the file table above now shows the new paths). Reason: Netlify's edge bundler treats every top-level `.ts` file in the `edge_functions` directory as an edge function, and a helper without a default export could fail or be flagged at bundle time. Only `meta-injection.ts` stays at the top level. `lib/` has no `index.ts` and no default export. The imports are `./lib/meta_builder.ts` (handler) and `../meta-injection.ts` (handler tests). This bundler behaviour follows Netlify's documented convention and is to be confirmed on the first deploy: the deploy log must list exactly one edge function, `meta-injection` (`hitl-todo.md`). The `deno test netlify/edge-functions/` run and the `hashFiles('netlify/edge-functions/*.ts')` guard are unchanged (the guard still matches `meta-injection.ts`). Also added: a regression test for `$&`, `$'` and `$1` in team and league names (the code does not use them as replacement patterns; the test keeps it that way).
