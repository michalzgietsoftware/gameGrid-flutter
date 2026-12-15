# S60 Invite edge function and custom SMTP

**Status:** Done | **Release:** v0.8.0 RBAC & invitations | **ID:** S60

**Depends on:** `2026-12-06_1350-invitations-schema.md`, `2026-12-06_1350a-email-outbox-queue.md`

## TLDR

NEXT PHASE (after parity). Backend change: this is the first release allowed to change the schema. Supersedes the polymorphic `resource_objects`/`user_roles` design in `docs/legacy/planning/v0.4.0-rbac-monetization-plan.md`; the owner chose `league_members`. Edge Function `invite-member` (JWT verified, caller must be owner/admin) that creates the invitation, builds the link `SITE_URL/invitations/<token>` and enqueues the email in the S104 outbox (`enqueue_email`, template `league_invitation`); the S104 worker sends it through its `EmailTransport` (Inbucket in dev, SMTP in production, provider NOT decided). Rate limited per league. Narrowed on 2026-12-09, see Backtrack.

## Goal

Delivery of invitation emails from a verified sender domain.

## Non-goals

- No UI; no digest/reminder emails.

## Legacy behaviour reference

See [`docs/legacy/behaviour-inventory.md`](../docs/legacy/behaviour-inventory.md) (search the ids below).

- `supabase/functions/transition-league-status` as the existing Edge Function pattern.

## Files to create / change

| Path | Action | Purpose |
|---|---|---|
| `supabase/functions/invite-member/index.ts` | create | function |
| `supabase/functions/email-worker/templates/league_invitation.ts` | create | EN + PL template, rendered by the S104 worker |

## Service API

None in this spec.

## Controller API

None in this spec.

## l10n keys

None new (reuse existing keys; no hardcoded strings).

## Acceptance criteria

- [x] Returns 403 for non owner/admin, 409 for duplicate pending invite, 200 with invitation id.
- [x] Secrets read from function env only.
- [x] Email contains the link; token never logged.
- [x] Function covered by a Deno test; the invitation row and the `enqueue_email` call happen in one transaction (RPC), so a failed insert sends nothing.
- [ ] With `EMAIL_TRANSPORT=inbucket` (default in local/CI) the whole invitation flow works with no external account; the message is visible in local Inbucket. NOT run in S60: the edge runtime is not started by `supabase start` (see the Backtrack).
- [x] `SmtpTransport` fails closed with a clear error while the SMTP secrets are `TODO`/unset (never silently drops mail). Owned by S104; unchanged here.

## Tests to write

- `supabase/functions/invite-member/index.test.ts`: Deno tests

## Backtrack

- 2026-12-09 (owner request, S104): email delivery moved to the S104 outbox. This spec now creates the invitation and calls `enqueue_email('league_invitation', ...)` with idempotency key `league_invitation:<invitation id>`; it no longer sends mail itself. `email_transport.ts`, `inbucket_transport.ts`, `smtp_transport.ts` and `docs/smtp-setup.md` are created by S104, and the `EMAIL_TRANSPORT` switch lives in the worker. The 200/403/409 responses and the rate limit per league stay here.

## Open questions

None blocking development. The production email provider and sender domain (SPF/DKIM/DMARC) are NOT decided (2026-12-06): tracked as the Backlog item "Transactional email provider and domain (SPF/DKIM/DMARC)". This spec stays Draft in v0.8.0; thanks to the `EmailTransport` interface and the Inbucket dev implementation the release work is not blocked. Supabase Auth custom SMTP (signup/reset emails) should use the same provider once chosen. Record: `docs/decisions/0009-transactional-email-provider-open.md`.

## Done when

- [ ] Acceptance criteria above all checked
- [ ] `flutter analyze` clean and `flutter test` green
- [ ] New strings present in both ARB files, `flutter gen-l10n` run, no hardcoded user-facing strings
- [ ] Relevant micro maps (`lib/**/AGENTS.md`) and `CLAUDE.md` updated if files/ownership changed
- [ ] Roadmap row status updated in `specification/roadmap.md`
- [ ] One PR for this spec only

- 2026-12-15 implementation (branch `feat/s60-invite-member`):
  - Files: new migration `supabase/migrations/20261215110000_create_league_invitation.sql` (the rate-limit store `league_invitation_attempts` and `create_league_invitation`; S59 unchanged), `supabase/functions/invite-member/index.ts` (entry point only), `invite.ts` (handler), `clients.ts` (Auth and RPC over fetch, no supabase-js), `index.test.ts` (20 Deno tests), `supabase/tests/create_league_invitation.test.sql` (44 pgTAP assertions). The spec named only `index.ts` and `index.test.ts`; the split lets the tests import the handler without starting the server, as the email-worker does.
  - The template is NOT created here: `supabase/functions/email-worker/templates/league_invitation.ts` already exists from S104. Only its link path changed (below).
  - Link path: S104 built `/invite/<token>`. Changed to `/invitations/<token>` (this spec, and the S62 route `/invitations/:token`) in the template, in its Deno test and in `agent_docs/auth-and-email.md`; the S104 spec's note on link paths is updated too. The template builds the link, so the function does not need `SITE_URL` and the payload carries the raw token (the template's `token` field).
  - RPC: `create_league_invitation(p_league_id, p_invited_by, p_email, p_role, p_token)` takes the RAW token and hashes it in SQL with the same expression as `accept_league_invitation` (sha256, lower-case hex). Deviation from the first design (the function hashes): the raw token must reach the outbox payload for the template, and the hash format then lives in one place. The function never hashes.
  - Results returned (not raised, so the attempt row commits): `created` (with `invitation_id`), `already_member`, `duplicate_pending`, `invalid_email`. Raised: `not_league_admin` (42501, the inviter is not owner or admin of the league; a missing inviter too), `role_not_grantable` (42501, role owner or unknown), `rate_limited` (42501), `invalid_token_input` (22023, a token the function did not generate).
  - Caller check is in the RPC (the service role has no `auth.uid()`): the function passes the user id it verified with Auth, and the RPC reads `league_members` for that user.
  - Rate limit: 20 attempts per league per hour, on attempts that pass the owner or admin check (so an outsider cannot lock a league's invitations). Refused (429) calls are not counted. Results that are returned are counted. The league row is locked `for update` for the whole call.
  - Expired pending invitation: revoked (`revoked_at` set) in the same transaction, before the duplicate check (S59 Backtrack). The expiry is seven days (not in the spec; the same as the S59 tests).
  - Atomicity: the invitation insert and `enqueue_email('league_invitation', invitee user or null, address, payload, 'league_invitation:<invitation id>')` run in one call; a failing enqueue leaves no invitation and no attempt (pgTAP with a forced failure in an outbox trigger).
  - Status mapping: 200 created; 400 invalid_body, invalid_league_id, invalid_role, invalid_email, role_not_grantable; 401 unauthorized; 403 not_league_admin; 405; 409 already_member, duplicate_pending; 429 rate_limited; 500 internal and not_configured. The RPC refusal is mapped by its fixed message, and any other RPC failure is reported by status only.
  - Caller verification: `GET /auth/v1/user` with the caller's token and the anon key (no local JWT check). `config.toml` has no `[functions.invite-member]` entry, so the gateway default applies.
  - Token in the outbox (follow-up, not fixed here): `complete_email` wipes `email_outbox.payload` when a row is `sent` or `dead` (migration `20261214170000`), but NOT while it is `failed`. So the raw invitation token stays in `payload` while the mail is pending or retrying (up to six attempts, about 14 hours of backoff). The worker needs the token to render the mail, so the fix is a design change (for example, the token kept out of the outbox, or encrypted), not a wipe. Record and decide before the first production invitation; the scope of S60 is not widened.
  - Not verified: the acceptance criterion for the local Inbucket flow. `supabase start` does not start the edge runtime in this CLI version (`supabase/functions/README.md`), so the end-to-end run was not done; the function was tested with a fake Auth and RPC.
  - Not in CI: the Deno tests run by hand (`deno test supabase/functions/invite-member/`); `.github/workflows/ci.yml` runs Deno only for `netlify/edge-functions/`, as for the S104 worker tests.
  - CORS: the function sends no CORS headers. The S61 UI calls it from the browser, so S61 must add the preflight and headers (or call it through a server path). Done in S61 (`supabase/functions/invite-member/cors.ts`).
  - Verification run on 2026-12-15: `supabase db reset` exit 0; `supabase test db` exit 0 (22 files, 1202 tests); `deno test supabase/functions/invite-member/` exit 0 (20 tests); `deno test supabase/functions/email-worker/` exit 0 (34 tests); `deno check` on the two new TypeScript files exit 0.
- 2026-12-15 (review, minor, open): the RPC copies `leagues.name` (cut to 200 characters) into the outbox payload, and the worker rejects control characters (`invalid:leagueName`). A league name with a newline or tab commits the invitation but the e-mail is never sent, and the pending row blocks a new invitation to that address for 7 days. Follow-up: strip control characters from the name in the RPC (with a fallback for an empty result) and add a pgTAP case, or constrain `leagues.name`.
