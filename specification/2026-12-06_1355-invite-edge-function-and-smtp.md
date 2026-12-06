# S60 Invite edge function and custom SMTP

**Status:** Draft | **Release:** v0.8.0 RBAC & invitations | **ID:** S60

**Depends on:** `2026-12-06_1350-invitations-schema.md`

## TLDR

NEXT PHASE (after parity). Backend change: this is the first release allowed to change the schema. Supersedes the polymorphic `resource_objects`/`user_roles` design in `docs/legacy/planning/v0.4.0-rbac-monetization-plan.md`; the owner chose `league_members`. Edge Function `invite-member` (JWT verified, caller must be owner/admin) that creates the invitation, builds the link `SITE_URL/invitations/<token>` and sends the email through an `EmailTransport` interface. Implementations: `InbucketTransport` (dev: Supabase local Inbucket, no provider needed) and `SmtpTransport` (production, provider NOT decided, see Backlog "Transactional email provider and domain"). Rate limited per league.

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
| `supabase/functions/invite-member/email_template.ts` | create | EN + PL template |
| `supabase/functions/invite-member/email_transport.ts` | create | `interface EmailTransport { send(msg: EmailMessage): Promise<void> }`, `selectTransport(env)` (`EMAIL_TRANSPORT=inbucket\|smtp`, default inbucket) |
| `supabase/functions/invite-member/inbucket_transport.ts` | create | dev implementation posting to local Inbucket SMTP (port 54324 web UI) |
| `supabase/functions/invite-member/smtp_transport.ts` | create | production implementation; inactive until the provider is chosen |
| `docs/smtp-setup.md` | create | SPF/DKIM/DMARC checklist; provider placeholders marked TODO |

## Service API

None in this spec.

## Controller API

None in this spec.

## l10n keys

None new (reuse existing keys; no hardcoded strings).

## Acceptance criteria

- [ ] Returns 403 for non owner/admin, 409 for duplicate pending invite, 200 with invitation id.
- [ ] Secrets read from function env only.
- [ ] Email contains the link; token never logged.
- [ ] Function covered by a Deno test with a stubbed mailer (`EmailTransport` fake).
- [ ] With `EMAIL_TRANSPORT=inbucket` (default in local/CI) the whole invitation flow works with no external account; the message is visible in local Inbucket.
- [ ] `SmtpTransport` fails closed with a clear error while the SMTP secrets are `TODO`/unset (never silently drops mail).

## Tests to write

- `supabase/functions/invite-member/index.test.ts`: Deno tests

## Open questions

None blocking development. The production email provider and sender domain (SPF/DKIM/DMARC) are NOT decided (2026-12-06): tracked as the Backlog item "Transactional email provider and domain (SPF/DKIM/DMARC)". This spec stays Draft in v0.8.0; thanks to the `EmailTransport` interface and the Inbucket dev implementation the release work is not blocked. Supabase Auth custom SMTP (signup/reset emails) should use the same provider once chosen. Record: `docs/decisions/0009-transactional-email-provider-open.md`.

## Done when

- [ ] Acceptance criteria above all checked
- [ ] `flutter analyze` clean and `flutter test` green
- [ ] New strings present in both ARB files, `flutter gen-l10n` run, no hardcoded user-facing strings
- [ ] Relevant micro maps (`lib/**/AGENTS.md`) and `CLAUDE.md` updated if files/ownership changed
- [ ] Roadmap row status updated in `specification/roadmap.md`
- [ ] One PR for this spec only
