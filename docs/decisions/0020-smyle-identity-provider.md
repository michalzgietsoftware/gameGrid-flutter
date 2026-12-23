# 0020 GameGrid is the SMYLE identity provider

Amended by [0022](0022-interim-supabase-host.md) (2026-12-23): until the custom subdomain is active, the apps use the project URL `https://<ref>.supabase.co`; the subdomain is no longer a blocker.

**Date:** 2026-12-17 | **Decided by:** owner | **Specs:** S134, S130 (rescoped), S129, S76, S66; future specs listed below | **Supersedes:** [0010](0010-referee-app-identity-complete-switch.md) and [0019](0019-referee-firebase-supabase-identity-link.md) (Firebase kept and linked to Supabase)

## Context

The owner wants one SMYLE account across three products: SMYLE-volley (this repository), the VolleyRef referee app (`refereeApp`) and athleticRangers. athleticRangers has its own Supabase project with its own `auth.users`, foreign keys and RLS on `auth.uid()`, e-mail and Google sign-in. VolleyRef has no Supabase project; it needs a session of this project anyway for the referee RPCs. The owner chose this project as the hub, not a new dedicated project and not an external identity provider (Clerk, Auth0).

Shared JWTs are not an option: another Supabase project is not a supported third-party issuer, and accepting foreign JWTs would leave a product's `auth.users` empty and break its foreign keys and RLS.

## Decision

- **Hub.** The Supabase Auth of this project is the identity provider for every SMYLE product. A SMYLE account is a row of this project's `auth.users`.
- **Federation for products with their own Supabase project.** This project enables the Supabase OAuth 2.1 / OIDC server and registers each such product as an OAuth client. The product adds "Sign in with SMYLE" as a custom OIDC provider in its own Supabase Auth and keeps its local `auth.users`, foreign keys and RLS. athleticRangers keeps its own e-mail and Google sign-in as a fallback; its existing accounts are linked to SMYLE accounts, not migrated.
- **VolleyRef is a GameGrid client, not a relying party.** It signs in to this project directly with e-mail and password (refereeApp spec `2026-12-17_0946-league-account-sign-in.md`) and calls the referee RPCs with that session. No OAuth for VolleyRef.
- **Firebase is no identity.** The Firebase to Supabase identity link of 0019 / S130 is dropped: VolleyRef premium is keyed by the Google Play purchase token and nothing is stored per Firebase uid, so the link protects nothing. Firebase stays in VolleyRef only for live shares and their quota. A cross-product entitlement, if ever wanted, is a record in the hub written by a server-side purchase verification that receives a verified Supabase JWT (a later decision).
- **Issuer on a custom subdomain (owner, 2026-12-17).** The production project gets a Supabase custom domain on a SMYLE subdomain (for example `api.<domain>`; paid add-on of the Pro plan). The issuer is `https://<subdomain>/auth/v1` and `SUPABASE_URL` is `https://<subdomain>` in every app. Reason: the URL is built into the apps and into each relying party's OIDC configuration; on our own subdomain the hub can move (rule 8) with a DNS change instead of new app releases and reconfigured products, and users see a SMYLE host instead of `*.supabase.co`. It is not a security gain (same server, TLS and keys). It is a BLOCKER for the first production start and for the integrations (VolleyRef league sign-in in production, the first OAuth client); after that the issuer does not change. Owner item in `hitl-todo.md`. A custom site domain (Netlify, decision 0016) is a separate choice and changes only the consent page URL and the Site URL.
- **A SMYLE account does not organise leagues by default.** Any SMYLE account may sign in to SMYLE-volley, see what is public and join leagues it is invited to (league roles of decision 0008). Creating a league needs the system capability `league_organizer`, a self-declaration ("I organise leagues") in the SMYLE-volley profile, like the referee capability of S63. Accounts registered through SMYLE-volley's own sign-up get it at registration; accounts first created through another product start without it; accounts that exist when the capability ships keep the right to create leagues.

## Rules for the hub

1. **Accounts are never wiped.** No `supabase db reset` on production (decision 0016 was a one-time greenfield move); migrations never touch the `auth` schema (a trigger that reads `auth.users` inserts, like the profile trigger, is the limit). Backups: the Supabase Pro plan with its daily backups kept 7 days; point-in-time recovery is added when there are paying users (owner step: confirm or upgrade the plan).
2. **Relying parties never read league tables.** A relying party gets the OIDC claims and, later, a narrow account contract (an `accounts` schema with RPCs), never league, team or match data. League code never reads purchase or entitlement tables. VolleyRef is the exception by design, because it is a GameGrid client: it reads league data through the referee RPCs of `docs/referee-app-contract.md`.
3. **Tokens of OAuth clients are refused by GameGrid.** An access token issued by the OAuth server to a relying party carries a `client_id` claim. GameGrid RLS and RPCs refuse any JWT with a `client_id` claim; only the future account contract accepts them. pgTAP covers this on every table and RPC.
4. **Anonymous accounts are never federated.** Anonymous accounts of the claim without an account (S130) stay local to GameGrid; the consent page refuses an anonymous session, so no relying party ever receives one.
5. **Sign-up stays on.** SMYLE accounts are created in the hub, so the feature flag `registerAccount` stays on in production.
6. **Branding.** The Auth e-mails (confirmation, password reset), the `/auth/callback` page and the consent page are branded SMYLE, not SMYLE-volley or GameGrid.
7. **Account deletion.** A relying party learns that an account was deleted at the next sign-in, when the hub no longer issues a token (standard OIDC, no webhook). Each product cleans up its local account then. In GameGrid the existing delete trigger keeps anonymising league rows as today.
8. **Split-out path.** If the hub ever has to leave this project, users move with their uuids and password hashes to the new project, and relying parties change only their OIDC provider configuration.

## Reasoning

- One account across products without a new service to run, and without breaking the `auth.uid()` model of any project.
- This project already holds the accounts that matter (league owners, managers, referees); VolleyRef needs a session here anyway.
- Federation keeps each product's data, foreign keys and RLS local; the hub only proves who the user is.
- The OAuth 2.1 server is a public beta (no SLA, the API and claims may change). The risk is limited by keeping athleticRangers' own sign-in as a fallback and by enabling the server only when the athleticRangers integration starts.

## Consequences

- 0010 and 0019 are superseded. S66 keeps its contract content; its identity line now points here. S76 (Auth configuration for the referee app) still applies to VolleyRef's direct sign-in.
- S130 is rescoped: the Firebase link (`external_identities`, Edge Function `link-firebase-identity`) is dropped; the claim without an account (anonymous sign-in, activation, 7-day cleanup) and its anonymous-user audit stay. S129 no longer depends on a link. S111 is not affected.
- The OAuth server stays disabled (`[auth.oauth_server] enabled = false` in `supabase/config.toml`) until the athleticRangers integration starts. Rule 3 is not urgent while it is off, but every new RPC from now on is written with it in mind.
- Specs written when the athleticRangers integration starts:
  1. OAuth server enablement and client registration (`supabase/config.toml`, hosted dashboard as an owner step, redirect URIs per client, `docs/auth-redirect-urls.md`).
  2. Consent page `/oauth/consent` (route, auth guard with `?redirect=`, l10n EN + PL, Netlify and CSP, refusal of anonymous sessions, widget tests). The client API exists: `gotrue` 2.27.3 (locked through `supabase_flutter`) has `auth.oauth.getAuthorizationDetails`, `approveAuthorization`, `denyAuthorization`, `listGrants` and `revokeGrant` (checked 2026-12-17).
  3. `client_id` guard (helper, every RPC and policy, pgTAP).
  4. `accounts` schema and the narrow account contract (`profiles` moved or exposed through a view).
  5. SMYLE branding of the Auth e-mails and pages.
  6. S130 rescope (this record already states it; the spec text follows when S130 is next edited).
  7. Backup plan confirmation and the "migrations never touch `auth`" rule in `supabase/CLAUDE.md`.
- One spec is NOT tied to athleticRangers and can come earlier: the `league_organizer` capability (the capability table of S63, `leagues_insert` and every league-creating RPC check it, the profile switch, the grant at SMYLE-volley sign-up, existing accounts kept, pgTAP). Until it ships every account may create leagues, as today; the OAuth server is not enabled before it ships.
- VolleyRef's privacy policy and Play Data safety answers change when its league sign-in is switched on (refereeApp spec, owner release gate); athleticRangers' policy changes when "Sign in with SMYLE" ships.
