# S76 Supabase Auth configuration for the referee app clients

**Status:** Done | **Release:** v0.9.0 Referee integration | **ID:** S76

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

- [x] Redirect URLs for both apps are listed; no wildcard that matches foreign hosts.
- [x] The referee app scheme value is a `TODO` placeholder until the referee app picks it (documented).
- [x] Token lifetime and refresh rotation values are written down with the reason.

## Tests to write

- `(config review)`: `supabase start` accepts the config; manual sign-in from two redirect origins

## Open questions

- Referee app deep-link scheme and package ids: owner provides them when the referee-app thread starts (TODO).
- 2026-12-09 (S104, S106): app emails (assignment requests, result approvals) link to GameGrid web pages (`<SITE_URL>/referee-assignments`, `/teams`), not to Auth redirects, so no new redirect URL is needed. If VolleyRef wants to open assignment mails in the app, add its App Link path then (Backlog).

## Done when

- [x] Acceptance criteria above all checked
- [x] `flutter analyze` clean and `flutter test` green
- [x] New strings present in both ARB files, `flutter gen-l10n` run, no hardcoded user-facing strings
- [x] Relevant micro maps (`lib/**/AGENTS.md`) and `CLAUDE.md` updated if files/ownership changed
- [x] Roadmap row status updated in `specification/roadmap.md`
- [ ] One PR for this spec only

## Backtrack

1. **Scheme already decided (S86), no TODO.** `volleyref://auth-callback` is already in `supabase/config.toml` `[auth] additional_redirect_urls` and in `docs/auth-redirect-urls.md` (S86). The scheme is therefore a decided value, not a placeholder; the `TODO` rule of the acceptance criteria does not apply to it. The package id `io.github.aboshii.referee` is still an assumption (`hitl-todo.md`, S86) and is not an Auth value, so it is not written here.
2. **Config change is comments only.** `jwt_expiry = 3600`, `enable_refresh_token_rotation = true` and `refresh_token_reuse_interval = 10` were already the values the spec asks for; they stay unchanged and only get a comment with the S76 reason. `jwt_expiry` is not shortened to a "short" value: a shorter lifetime was weighed against the contract text of `docs/referee-integration-guide.md` section 1a (its "Deleted account" paragraph cites 3600 s); the owner may decide otherwise, which then needs a change to that section too (outside this spec's file list).
3. **Decision 0020 applied.** VolleyRef signs in directly with e-mail and password (decision 0020 supersedes 0010, which S66 cites for its identity line). `docs/auth-redirect-urls.md` now cites 0020 and the referee section states that `volleyref://auth-callback` is a reserved return target, not used by a flow yet.
4. **Extra doc edit in `docs/auth-redirect-urls.md`.** Added a rate-limit table and a short hosted checklist; the spec lists the file, so no new file was created.
5. **`docs/referee-app-contract.md`:** one link line added at the top, as the spec asks. No other change (S111 owns the contract update).
6. **Email templates** (in the spec TLDR, not in the file table): no config change. The links already use `{{ .ConfirmationURL }}`; the hosted check is a line in `docs/auth-redirect-urls.md` and the existing S53 item.
7. **Not run: `supabase start` accepts the config, and the manual sign-in from two redirect origins.** The local Supabase Docker stack is shared with another worktree, so it was not stopped or restarted. Only the TOML syntax was checked (`python3 -c "import tomllib ..."`). Owner check added to `hitl-todo.md` (S76 section).
8. **`[auth.oauth_server] enabled = false`** was already present in `supabase/config.toml` (decision 0020 requires it); no change.
