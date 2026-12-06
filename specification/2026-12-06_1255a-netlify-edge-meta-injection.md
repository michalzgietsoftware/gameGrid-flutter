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
| `netlify/edge-functions/meta_builder.ts` | create | pure functions: `isPreviewBot(userAgent)`, `isUuid(id)`, `escapeHtml(s)`, `buildMeta({title, description, url, image})`, `injectMeta(html, metaHtml)`, `matchMeta(row, locale)`, `leagueMeta(row, locale)` |
| `netlify/edge-functions/meta_builder.test.ts` | create | Deno tests for the pure functions |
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

- [ ] Only user agents matching the bot list (facebookexternalhit, Twitterbot, Slackbot, WhatsApp, TelegramBot, LinkedInBot, Discordbot, Googlebot, bingbot) receive injected meta; all others get the unmodified response.
- [ ] Every dynamic value (team names, league name, dates) passes through `escapeHtml` (`& < > " '`) before it enters an attribute or text node; a team named `"><script>alert(1)</script>` produces inert text (test).
- [ ] Only values matching the UUID format are used in the PostgREST query; anything else skips the fetch (no filter injection).
- [ ] Unknown or private entity (no row for the anon key) returns the generic meta and the same status as the app (never leaks existence).
- [ ] Fetch failure or timeout falls back to the untouched app response; the function never throws to the client.
- [ ] Title at most 70 chars and description at most 200 chars after escaping; locale from `Accept-Language` (en/pl).
- [ ] Only the anon key is used; no service-role key exists in the function environment.

## Tests to write

- `netlify/edge-functions/meta_builder.test.ts`: bot detection table, UUID check, escape of `<>&"'`, title/description truncation, injection into `<head>` replaces existing `<title>` and `og:*` tags, private/unknown entity yields generic meta, PL and EN texts

## Open questions

- Public path for leagues is `/public/leagues/:id` (S45); `/leagues/:id` is the owner route. The function serves meta for the public league only and generic meta for `/leagues/:id` (private by default). Confirm if previews of the owner route are wanted (default: no).

## Done when

- [ ] Acceptance criteria above all checked
- [ ] `flutter analyze` clean and `flutter test` green
- [ ] New strings present in both ARB files, `flutter gen-l10n` run, no hardcoded user-facing strings
- [ ] Relevant micro maps (`lib/**/AGENTS.md`) and `CLAUDE.md` updated if files/ownership changed
- [ ] Roadmap row status updated in `specification/roadmap.md`
- [ ] One PR for this spec only
