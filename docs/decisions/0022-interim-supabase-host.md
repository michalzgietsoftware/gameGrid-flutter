# 0022 Interim Supabase host until the custom subdomain

**Date:** 2026-12-23 | **Decided by:** owner | **Specs:** S134, S53, S135; refereeApp `2026-12-17_0946-league-account-sign-in.md` | **Amends:** [0020](0020-smyle-identity-provider.md) (issuer on a custom subdomain)

## Context

Decision 0020 made the Supabase custom subdomain a BLOCKER for the first production start and for the VolleyRef league sign-in in production, because `SUPABASE_URL` is built into the apps. The SMYLE domain is not bought yet. The production project of S53 already runs on its project URL, and the test project of decision 0021 is connected and deploys.

## Decision

- **Until the custom subdomain is active, every app uses the project URL `https://<ref>.supabase.co`** of its environment. It is not a blocker any more.
- **VolleyRef builds by environment:**

  | VolleyRef build | `SUPABASE_URL` / anon key | `SITE_URL` (account pages) | `ENV_NAME` |
  |---|---|---|---|
  | test | the test project (decision 0021) | the test site (`TEST_SITE_URL`) | `integration` |
  | production | the S53 project, `https://<ref>.supabase.co` | `https://gamegrid-volley.netlify.app` | `prod` |

- **The league sign-in stays behind the VolleyRef feature flag `league_account_enabled`**, switched per environment. The URL itself is a build value; it never comes from remote config (a remote value could point the sign-in at a foreign host).
- **No OAuth client** (for example athleticRangers) is registered before the custom subdomain: for a relying party the issuer URL is part of its configuration.
- When the subdomain comes, the rest of decision 0020 applies unchanged: issuer `https://<subdomain>/auth/v1`, new app builds and the web values use it.

## Reasoning

- The subdomain brings no security gain (0020: same server, TLS and keys); it only spares a host change later. VolleyRef signs in with e-mail and password, so a later host change costs one app release, not a reconfiguration of other products.
- Test builds on the test project keep test accounts and test data out of production.

## Consequences

- The switch to the subdomain is an owner step: the web values (GitHub secrets, Netlify variables, the CSP `connect-src` host in `netlify.toml`) change without a release; VolleyRef needs a new build. The session saved by `supabase_flutter` is tied to the host, so VolleyRef users are expected to sign in once more after that build. Whether the project URL keeps answering next to the custom domain, so that older builds keep working, is checked in the Supabase documentation before the switch.
- `hitl-todo.md`: the custom domain item and the S53 project item are no longer blockers.
- `docs/referee-integration-guide.md` section 1a (Host) describes both builds.
