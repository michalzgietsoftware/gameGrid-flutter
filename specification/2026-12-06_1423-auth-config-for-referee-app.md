# S76 Supabase Auth configuration for the referee app clients

**Status:** Draft | **Release:** v0.9.0 Referee integration | **ID:** S76

**Depends on:** `2026-12-06_1420-referee-result-submission.md`

## TLDR

Configuration spec for decision S66 (referee app signs in with Supabase Auth only): additional redirect URLs and the mobile deep-link scheme for the referee app, JWT expiry and refresh settings suitable for a mobile app, email templates that work for a second client, and rate limits. Documented in `docs/auth-redirect-urls.md` and applied in `supabase/config.toml` (local) and the hosted dashboard (checklist).

## Goal

The backend accepts and refreshes referee-app sessions without breaking the GameGrid web/mobile app.

## Non-goals

- No change to the referee app code or its Firebase backends (Backlog thread).
- No new auth providers.

## Legacy behaviour reference

See [`docs/legacy/behaviour-inventory.md`](../docs/legacy/behaviour-inventory.md) (search the ids below).

- SCR-AUTH-CALLBACK, `docs/legacy/api/mobile-auth.md` (obsolete), S15 (deep links).

## Files to create / change

| Path | Action | Purpose |
|---|---|---|
| `supabase/config.toml` | change | `additional_redirect_urls` for the referee app scheme (placeholder `TODO`), `jwt_expiry`, `enable_refresh_token_rotation` |
| `docs/auth-redirect-urls.md` | change | add the referee app section and hosted dashboard checklist |
| `docs/referee-app-contract.md` | change | link to the auth settings |

## Service API

None in this spec.

## Controller API

None in this spec.

## l10n keys

None new (reuse existing keys; no hardcoded strings).

## Acceptance criteria

- [ ] Redirect URLs for both apps are listed; no wildcard that matches foreign hosts.
- [ ] The referee app scheme value is a `TODO` placeholder until the referee app picks it (documented).
- [ ] Token lifetime and refresh rotation values are written down with the reason.

## Tests to write

- `(config review)`: `supabase start` accepts the config; manual sign-in from two redirect origins

## Open questions

- Referee app deep-link scheme and package ids: owner provides them when the referee-app thread starts (TODO).
- 2026-12-09 (S104, S106): app emails (assignment requests, result approvals) link to GameGrid web pages (`<SITE_URL>/referee-assignments`, `/teams`), not to Auth redirects, so no new redirect URL is needed. If VolleyRef wants to open assignment mails in the app, add its App Link path then (Backlog).

## Done when

- [ ] Acceptance criteria above all checked
- [ ] `flutter analyze` clean and `flutter test` green
- [ ] New strings present in both ARB files, `flutter gen-l10n` run, no hardcoded user-facing strings
- [ ] Relevant micro maps (`lib/**/AGENTS.md`) and `CLAUDE.md` updated if files/ownership changed
- [ ] Roadmap row status updated in `specification/roadmap.md`
- [ ] One PR for this spec only
