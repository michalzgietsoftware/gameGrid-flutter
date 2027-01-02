# Decision records

One short file per owner decision. Specs cite these records; a spec states the decision in its own Design notes. All decisions below date from 2026-12-06 unless the record says otherwise.

| # | Decision | Specs |
|---|---|---|
| 0001 | [Public pages hosting and SEO](0001-public-pages-hosting-and-seo.md) | S47, S67, S68 |
| 0002 | [Match results overwrite policy (Q-05)](0002-results-overwrite-policy.md) | S35, S70, S69 |
| 0003 | [Lifecycle UI and match detail pages ON everywhere](0003-feature-flags-default-on.md) | S08, S19, S50 |
| 0004 | [Public league page is in scope](0004-public-league-page-in-scope.md) | S45 |
| 0005 | [Login rules and unauthenticated redirects](0005-auth-login-and-redirects.md) | S11, S12, S13, S14, S15, S16 |
| 0006 | [Optional extras: what is in, deferred or backlog](0006-optional-extras-scope.md) | S24, S29, S37, S41, S73 |
| 0007 | [Q-06 / Q-07 closed by the squashed migrations](0007-security-gaps-closed-by-squashed-migrations.md) | S31, S38, S45, S49 |
| 0008 | [Role set](0008-roles.md) | S54, S56, S63 |
| 0009 | [Transactional email provider: NOT decided](0009-transactional-email-provider-open.md) | S60, Backlog |
| 0010 | [Referee app identity: complete switch to Supabase Auth](0010-referee-app-identity-complete-switch.md) | S66, S75, S76, Backlog thread |
| 0011 | [Release labels](0011-release-labels-migration-series.md) | roadmap, README |
| 0012 | [Hosting on Netlify; external values as TODO in .env](0012-hosting-netlify-and-env-secrets.md) | CI, S09, S53, S68 |
| 0013 | [No Claude code-review workflows in CI (2026-12-07)](0013-no-claude-code-review-workflows.md) | S09 |
| 0014 | [VolleyRef logo as launcher icon and favicon (2026-12-07)](0014-logo-as-launcher-icon-and-favicon.md) | S77 |
| 0015 | [Referee QR v2: universal link with a claim token (2026-12-08)](0015-referee-qr-v2-link-and-claim-token.md) | S86, S44, S66 |
| 0016 | [Greenfield production deploy: existing Netlify site, recreated database (2026-12-09)](0016-greenfield-production-deploy.md) | S53, S50, S89 |
| 0017 | [VolleyRef policy content update (2026-12-10)](0017-volleyref-policy-content-update.md) | S67 |
| 0018 | [Product name SMYLE-volley, temporary (2026-12-14)](0018-product-name-smyle.md) | S121 |
| 0019 | [Referee app identity: Firebase kept, linked to Supabase on the server (2026-12-15); superseded by 0020](0019-referee-firebase-supabase-identity-link.md) | S130, S129, S66, S76 |
| 0020 | [GameGrid is the SMYLE identity provider; supersedes 0010 and 0019 (2026-12-17)](0020-smyle-identity-provider.md) | S130, S129, S76, S66 |
| 0021 | [Test environment and the dev -> test -> master promotion flow; amends 0016 (2026-12-23)](0021-test-environment-and-promotion-flow.md) | S135 |
| 0022 | [Interim Supabase host until the custom subdomain; amends 0020 (2026-12-23)](0022-interim-supabase-host.md) | S134, S53, S135 |
| 0023 | [Account roles granted by the platform owner; amends S63 and 0008 (2026-12-28)](0023-account-roles-granted-by-the-platform-owner.md) | S137, S138, S139 |
| 0024 | [Platform admin role and admin panel; amends 0023 (2026-12-29)](0024-platform-admin-panel.md) | S143, S144 |
| 0025 | [No admin e-mail change, the audit log holds no personal values; amends 0024 (2026-12-30)](0025-no-admin-email-change.md) | S169 |
| 0026 | [Team management and player accounts; amends S90 D9 (2026-12-31)](0026-team-management-and-player-accounts.md) | S172 |
| 0027 | [App code regrouped by context; contexts and a glossary, no tactical DDD (2027-01-02)](0027-code-regrouped-by-context.md) | S188 |
