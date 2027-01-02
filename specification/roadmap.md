# Roadmap: GameGrid Flutter migration

Current version: **v0.0.0** (scaffold: app shell, l10n pipeline, Supabase config; no features).

> **Release labels:** the `v0.X.0` numbering in this roadmap is for the NEW project only. What we are doing now is the migration series (v0.1.0 - v0.7.0); v0.8.0 and v0.9.0 are the next phase. These numbers are unrelated to the referee app's own versions (decision `docs/decisions/0011-release-labels-migration-series.md`).

> **Goal:** replace the Astro/React frontend of GameGrid with a Flutter app (mobile + web, `supabase_flutter`) hosted on Netlify. **The Supabase backend is kept** (squashed migrations, RLS, functions, cron) until v0.8.0, except the small approved backend specs marked "backend" (S70, S71, S72). The hosted database is recreated from these migrations at the first production deploy (decision `docs/decisions/0016-greenfield-production-deploy.md`, 2026-12-09). The legacy mobile-API-key endpoint (`externalLogin`, `X-API-Key`, rate limit) is NOT ported.

> **Contract:** `docs/legacy/behaviour-inventory.md` is the behaviour contract for v0.1.0 - v0.7.0. RBAC (v0.8.0) and referee integration (v0.9.0) are the next phase and not part of the migration.

> **Conventions:** every spec is `Draft` until the owner approves it; one spec = one PR; see `specification/README.md`. Dependency order and parallel work: `specification/dependency-graph.md`. Decisions: `docs/decisions/README.md`.

## Release plan

```
v0.1.0  <- Installable, localised, routable app skeleton with the service/fake/test pattern, Supabase client, branding and CI.  (12 specs)
v0.1.1  <- Foundation follow-ups: VolleyRef launcher icon and favicon, real app wiring, the test gaps closed, a dev component gallery with a local run task and the referee app look (palette, bundled Roboto, component format).  (4 specs)
v0.1.2  <- Version footer: every page shows the app version from the git tag of the built commit and the environment under test.  (1 spec)
v0.2.0  <- Authentication and profile at parity with the old app, using supabase_flutter natively (no mobile API key).  (8 specs)
v0.3.0  <- League management at parity: dashboard by status, create, detail shell, lifecycle rules, archive/delete, plus a demo-data task for UI review.  (7 specs)
v0.4.0  <- Teams and schedule at parity, plus a configurable schedule window (dates and weekdays).  (10 specs)
v0.5.0  <- Results and standings at parity (audit log, lifecycle edge cases, revision-based refresh).  (10 specs)
v0.6.0  <- Public (anonymous) pages: match page with owner QR, static policy pages, and the new public league page.  (9 specs)
v0.7.0  <- Prove parity, polish, edge meta injection, hand the match QR to the referee app, and do the first production deploy (Flutter on the existing Netlify site, hosted database recreated from the migrations).  (10 specs)
v0.7.1  <- Branding and sharing: the name GameGrid-volley with a stable top bar, policy pages in the look of the app, copy-link for leagues and matches, QR download and print, team logos from any HTTPS host.  (5 specs)
v0.7.2  <- UI polish after the first use of v0.7.1: a one-row league share toolbar with a QR dialog, and a top bar brand without hover effect.  (2 specs)
v0.8.0  <- NEXT PHASE: role-based access (league_members), transactional email outbox, invitations by email, role management UI, one-time results, version handling.  (12 specs)
v0.8.1  <- NEXT PHASE: team core needed by v0.9.0: remote config, manager-owned teams with limit, rosters and staff, My teams editor, team search and league links, GameGrid privacy policy, plus UI polish and league start conditions from the first production review, and the test environment with the dev -> test -> master flow.  (12 specs)
v0.9.0  <- NEXT PHASE: referee role, assignments confirmed by the referee, favourite referees, results from VolleyRef approved in GameGrid, statistician role from team staff, statistics intake with an access list; contract with the referee app (Supabase Auth only).  (14 specs)
v0.9.1  <- After the first use of v0.9.0 on the test site: players with a staff role also show in the Staff list; account roles (organizer, team owner, referee) granted only by the platform owner, creation gated in the database, and a dashboard built from sections unlocked by role, with a notifications section; team invitations to a league: cancel removes the entry, decline marks it red until the schedule or the start; league invitations in the app.  (7 specs)
v0.9.2  <- Admin panel: a platform admin role granted in the database, an admin page with tabs to search the registered accounts, grant and revoke their account roles, send a password reset link and change a name or an e-mail, with an admin audit log; UI polish after the first review (gold primary actions, section headings, fresh assets).  (3 specs)
v0.9.3  <- Polish after the owner test of v0.9.2: assets under a per-deploy path (no stale icon font), result and form entry fixes, the league owner's own team linked at once, a calmer league page (one Share button, compact header, team rows), visual consistency and the match page and profile layout; admin panel review fixes (no admin e-mail change, audit log without personal data) and the v0.9.1 review fixes (backend docs, guard tests, per-source notification errors).  (9 specs)
v0.10.0 <- NEXT PHASE: team visibility rules and public team page, claim links (also to register), player photos, the integration of the VolleyRef referee app with the web app, SMYLE account web flows and the claim without an account; one-day tournaments (groups and knockout, group draw, bracket view), league playoffs (also generated automatically at the end of the season) and match rules sent to VolleyRef (best of 3, timeouts, substitutions), group draw in the database with a public draw log and redraw by the league owner, and walkovers.  (25 specs)
v0.10.1 <- Code structure: the app code regrouped by context (competitions, teams, officiating, statistics, accounts, shared, app) with a glossary and an import check; no user-visible change; before v0.11.0.  (1 spec so far)
v0.11.0 <- NEXT PHASE: team management: notes about players written by managers and staff, player accounts (18+) with visibility set by the team, team sync and event teams for VolleyRef, statistics reports as PDF, a paid-feature flag that is off at deploy.  (16 specs)
v1.0.0  <- migration complete + next phase shipped (Backlog items decide the rest)
```

171 specs are scheduled in releases; 1 deferred to the Backlog (S29); S46 is superseded by S67.

## Owner decisions (all decided 2026-12-06)

| Decision | Spec | Outcome | Record |
|---|---|---|---|
| Public pages hosting/SEO | S47 | Flutter Web + Netlify edge meta injection (C) + static policy pages (D) | [0001](../docs/decisions/0001-public-pages-hosting-and-seo.md) |
| Results overwrite (Q-05) | S35, S69, S70 | Option b: parity + flag + audit log now; one-time entry + owner-only correction in v0.8.0 | [0002](../docs/decisions/0002-results-overwrite-policy.md) |
| Lifecycle UI and match detail pages | S08 | ON everywhere | [0003](../docs/decisions/0003-feature-flags-default-on.md) |
| Public league page | S45 | In scope | [0004](../docs/decisions/0004-public-league-page-in-scope.md) |
| Login min length; redirect to `/login` | S11, S12 | No min length on login; `/login?redirect=<safe path>` | [0005](../docs/decisions/0005-auth-login-and-redirects.md) |
| Optional extras | S24, S29, S37, S41 | S24 to v0.8.0; S29 Backlog; S37 in scope; S41 realtime Backlog | [0006](../docs/decisions/0006-optional-extras-scope.md) |
| Old RPC/view security gaps (Q-06, Q-07) | S31, S38, S45, S49 | Closed by the squashed migrations; pgTAP in `supabase/tests/` | [0007](../docs/decisions/0007-security-gaps-closed-by-squashed-migrations.md) |
| Role set | S54, S56, S63, S137 | owner / admin / viewer, plus `referee` scoped to a match; account roles `organizer`, `team_owner`, `referee` granted by the platform owner (2026-12-28) | [0008](../docs/decisions/0008-roles.md), [0023](../docs/decisions/0023-account-roles-granted-by-the-platform-owner.md) |
| Email provider | S60 | NOT decided: Backlog; transport interface + Inbucket dev impl | [0009](../docs/decisions/0009-transactional-email-provider-open.md) |
| Referee app identity | S66, S75, S76 | Complete switch to Supabase Auth; referee-app side is a Backlog thread | [0010](../docs/decisions/0010-referee-app-identity-complete-switch.md) |
| Release labels | all | v0.X.0 is for the new project only | [0011](../docs/decisions/0011-release-labels-migration-series.md) |
| Hosting and secrets | CI | Netlify; external values as `TODO` in `.env` | [0012](../docs/decisions/0012-hosting-netlify-and-env-secrets.md) |

Still open: the email provider and sender domain (Backlog), the referee-app migration thread (Backlog), and "Owner to confirm: any further backlog threads".

---

## v0.1.0 Foundation

**Theme:** Installable, localised, routable app skeleton with the service/fake/test pattern, Supabase client and CI. No user-visible features.

| ID | Spec | File | Status | Notes |
|---|---|---|---|---|
| S01 | App shell, theme and responsive layout scaffold | `2026-12-06_0900-app-shell-theme-layout.md` | Done | deps: - |
| S73 | App branding and default team logo from the VolleyRef asset | `2026-12-06_0900a-app-branding-and-default-team-logo.md` | Done | deps: S01; NEW: reuses VolleyRef logo |
| S02 | Localisation EN + PL, locale controller, ARB sync test | `2026-12-06_0905-l10n-en-pl-and-locale-controller.md` | Done | deps: S01 |
| S03 | Supabase client bootstrap and environment config | `2026-12-06_0910-supabase-bootstrap-and-app-config.md` | Done | deps: - |
| S72 | System users bootstrap and dev-only seed | `2026-12-06_0910a-system-users-bootstrap-and-dev-seed.md` | Done | deps: -; NEW: backend, squash open question |
| S04 | Result<T> and AppError types | `2026-12-06_0915-result-and-app-error-types.md` | Done | deps: - |
| S05 | Service/fake pattern, dependency injection and widget-test harness | `2026-12-06_0920-service-fake-pattern-and-test-harness.md` | Done | deps: S03, S04 |
| S06 | go_router skeleton and route table | `2026-12-06_0925-router-skeleton-and-route-table.md` | Done | deps: S01 |
| S07 | Feedback components: snackbar service, loading, error, empty state, confirm dialog | `2026-12-06_0930-feedback-components.md` | Done | deps: S01, S02, S04 |
| S08 | Feature flags (compile-time) and environment name | `2026-12-06_0935-feature-flags-and-env-name.md` | Done | deps: S03; Decided 2026-12-06: flags ON everywhere |
| S09 | CI: analyze, test, ARB check, web build | `2026-12-06_0940-ci-analyze-test-web-build.md` | Done | deps: S02 |

**Exit criteria:**

- [ ] `flutter analyze` and `flutter test` green in CI on every PR.
- [ ] App starts on web and one mobile target, shows placeholder routes for the whole legacy route table, EN/PL switchable.
- [ ] ARB sync test, `Result`/`AppError`, fake pattern and `pumpApp` helper exist and are documented in `agent_docs/`.
- [ ] Flags decision applied (S08: lifecycle and detail pages ON everywhere); branding assets in place (S73); system users bootstrap and dev seed in place (S72).

---

## v0.1.1 Foundation follow-ups

**Theme:** Closes the v0.1.0 gaps: the VolleyRef logo becomes the launcher icon and web favicon, and the app that starts is the app that is tested.

| ID | Spec | File | Status | Notes |
|---|---|---|---|---|
| S77 | Launcher icon and web favicon from the VolleyRef logo | `2026-12-07_0900-launcher-icon-and-favicon.md` | Done | deps: S73; NEW: v0.1.1, owner decision 2026-12-07 |
| S78 | Foundation follow-ups: wiring, test gaps and avatar semantics | `2026-12-07_0910-foundation-follow-ups.md` | Done | deps: S02, S05, S73; NEW: v0.1.1, owner decision 2026-12-07 |
| S79 | Dev component gallery and `mise run run-local` | `2026-12-07_0920-dev-gallery-and-local-run-task.md` | Done | deps: S07, S06, S73, S78; NEW: v0.1.1, owner request 2026-12-07 |
| S80 | Adopt the referee app design (palette, backdrop, component format) | `2026-12-07_1000-referee-design-system-port.md` | Done | deps: S01, S07, S79; NEW: v0.1.1, owner request 2026-12-07 |

**Exit criteria:**

- [x] Installed app and browser tab show the VolleyRef mark, not the Flutter logo (S77).
- [x] `main.dart` builds the real dependencies and locale; locale binding and config-error routing are tested (S78).
- [x] `/dev/gallery` (local env only) and `mise run run-local` work against the local Supabase stack (S79).
- [x] Palette, component format and bundled Roboto match the referee app v0.6.0 look in light and dark; the painted backdrop is in place (S80). Light mode in Chrome not toggled, covered by tests only (see S80 Backtrack).

---

## v0.1.2 Version footer

**Theme:** Every page shows which build is under test: the app version taken from the git tag of the built commit, and the environment name. The version is computed by `scripts/version.sh` and passed as a build define, never typed by hand.

| ID | Spec | File | Status | Notes |
|---|---|---|---|---|
| S81 | Version footer from the git tag | `2026-12-07_1100-version-footer-from-git-tag.md` | Done | deps: S03, S01, S78; NEW: v0.1.2, owner request 2026-12-07 |

**Exit criteria:**

- [x] `scripts/version.sh` prints the tag of the built commit (`v0.1.2` on the tagged commit), `-N-g<sha>`, `-dirty` and `unknown` cases tested in a temp repo (S81).
- [x] `VersionFooter` on every `AppScaffold` page, both themes and languages, no overflow at 320 dp (S81).
- [x] `run_dev.sh` / `run_local.sh` and the CI builds pass `APP_VERSION` and fetch tags; `release.yml` ignores `-dev` tags (S81).
- [x] Tag `v0.1.2` on the completing commit and the footer shows it in a release web build (Chrome check, owner).

---

## v0.2.0 Auth & Profile

**Theme:** Authentication and profile at parity with the old app, using supabase_flutter natively (no mobile API key).

| ID | Spec | File | Status | Notes |
|---|---|---|---|---|
| S10 | AuthService and SessionController | `2026-12-06_0945-auth-service-and-session-controller.md` | Done | deps: S72, S05, S03 |
| S11 | Route guard and auth redirects | `2026-12-06_0950-route-guard-and-redirects.md` | Done | deps: S06, S10; Decided 2026-12-06: `/login?redirect=` with open-redirect guard |
| S12 | Login screen | `2026-12-06_0955-login-screen.md` | Done | deps: S07, S10, S11; Decided 2026-12-06: no min length on login |
| S13 | Register screen | `2026-12-06_1000-register-screen.md` | Done | deps: S12 |
| S14 | Reset password request screen | `2026-12-06_1005-reset-password-request-screen.md` | Done | deps: S12 |
| S15 | Update password screen and auth callback / deep links | `2026-12-06_1010-update-password-screen-and-auth-deeplinks.md` | Done | deps: S10, S11, S14 |
| S16 | Profile screen and change password | `2026-12-06_1015-profile-screen-and-change-password.md` | Done | deps: S10, S12 |
| S17 | Landing page, top bar and user menu | `2026-12-06_1020-landing-and-top-bar-user-menu.md` | Done | deps: S11, S16 |

**Exit criteria:**

- [x] A legacy account signs in; register -> verify email -> sign in works; reset and change password work end to end on web and mobile deep links.
- [x] Route guard behaves per table in S11; signed-out users cannot open `/dashboard`.
- [x] Auth redirect URLs documented (`docs/auth-redirect-urls.md`).

---

## v0.3.0 Leagues

**Theme:** League management at parity: dashboard by status, create, detail shell, lifecycle rules, archive/delete.

| ID | Spec | File | Status | Notes |
|---|---|---|---|---|
| S18 | League model and LeagueService | `2026-12-06_1025-league-model-and-service.md` | Done | deps: S05, S10 |
| S19 | Dashboard: league list grouped by status | `2026-12-06_1030-dashboard-league-list-by-status.md` | Done | deps: S18, S07, S08, S11 |
| S20 | Create league form | `2026-12-06_1035-create-league-form.md` | Done | deps: S19 |
| S21 | League detail shell and tabs | `2026-12-06_1040-league-detail-shell-and-tabs.md` | Done | deps: S18, S07, S19 |
| S22 | League lifecycle rules (pure Dart) | `2026-12-06_1045-league-lifecycle-rules-domain.md` | Done | deps: S18, S08 |
| S23 | Archive and delete league actions | `2026-12-06_1050-archive-and-delete-league.md` | Done | deps: S19, S22, S07 |
| S82 | Demo data mise task for UI review | `2026-12-07_1200-demo-data-mise-task.md` | Done | deps: S79, S72, S19; NEW: v0.3.0, owner request 2026-12-07 |

**Exit criteria:**

- [x] Owner can create, list (grouped), open, archive and delete leagues per lifecycle rules; other users' leagues are never listed (verified manually by the owner against local Supabase, 2026-12-07).
- [x] League status shown matches DB status after schedule generation / results: moved to v0.5.0 (owner decision 2026-12-07), it cannot be checked before schedules and results exist.

---

## v0.4.0 Teams & Schedule

**Theme:** Teams and schedule at parity.

| ID | Spec | File | Status | Notes |
|---|---|---|---|---|
| S25 | Team model and TeamService | `2026-12-06_1100-team-model-and-service.md` | Done | deps: S18 |
| S26 | Teams tab: list and frozen states | `2026-12-06_1105-team-list-tab.md` | Done | deps: S25, S21, S22 |
| S27 | Team create / edit dialogs | `2026-12-06_1110-team-create-edit-dialogs.md` | Done | deps: S26; replaces the no-op `onAdd` / `onEdit` seam of `TeamsTab` (S26) |
| S28 | Delete team action (hard delete, owner decision 2026-12-08) | `2026-12-06_1115-team-delete-anonymize.md` | Done | deps: S26, S07; replaces the no-op `onDelete` seam of `TeamsTab` (S26); Owner decision 2026-12-08: teams are hard-deleted (SQL DELETE), only while the league is PLANNED (`LeagueRules.canModifyTeams`); a team with matches cannot be deleted (matches FK, 23503). The 2026-12-07 decision on anonymised teams is void (no anonymised teams exist). |
| S30 | Schedule generator (pure Dart port) | `2026-12-06_1125-schedule-generator-domain.md` | Done | deps: S04 |
| S31 | Schedule generation service and controller | `2026-12-06_1130-schedule-generation-service-and-controller.md` | Done | deps: S30, S25, S18 |
| S32 | Generate-schedule button and locked states | `2026-12-06_1135-generate-schedule-button-and-locked-states.md` | Done | deps: S31, S26, S22 |
| S33 | Match model, MatchService (read) and Schedule tab list | `2026-12-06_1140-match-model-and-schedule-list.md` | Done | deps: S25, S21, S07 |
| S83 | Schedule window: configurable dates and weekdays (pure Dart) | `2026-12-08_0900-schedule-window-dates-domain.md` | Done | deps: S30; NEW: owner request 2026-12-08 |
| S84 | Schedule options dialog and service wiring | `2026-12-08_0910-schedule-options-dialog.md` | Done | deps: S83, S31, S32; NEW: owner request 2026-12-08 |

**Exit criteria:**

- [x] Add/edit/delete teams with frozen states; generate a double round robin: 4 teams -> 12 matches, 6 -> 30; schedule list with filters. Verified manually by the owner, 2026-12-08.
- [x] Generated pairings identical to the old algorithm for the same ordered team ids (test vectors).
- [x] Q-07 closed by the squashed migrations (pgTAP `supabase/tests/schedule_generation.test.sql`); S29 logo upload deferred to the Backlog.
- [x] Schedule window (S83, S84): the owner can choose start day, optional end day, playing weekdays and first-match time; a window that cannot hold all matches is rejected in the dialog with the minimum playing days needed.

---

## v0.5.0 Results & Standings

**Theme:** Results and standings at parity.

| ID | Spec | File | Status | Notes |
|---|---|---|---|---|
| S34 | Volleyball score validation (pure Dart port) | `2026-12-06_1145-volleyball-score-validation-domain.md` | Done | deps: S04 |
| S71 | Lifecycle trigger edge cases (squash open questions) | `2026-12-06_1146-lifecycle-trigger-edge-cases.md` | Done | deps: -; NEW: backend, squash open questions |
| S70 | Match result audit log (trigger) | `2026-12-06_1147-match-result-audit-log.md` | Done | deps: -; NEW: backend, audit of result changes |
| S35 | Match result submission service | `2026-12-06_1150-match-result-service.md` | Done | deps: S33, S34, S70, S71; Decided 2026-12-06 (Q-05 step 1): overwrite flag + audit log (S70) |
| S36 | Set-by-set result dialog | `2026-12-06_1155-set-by-set-result-dialog.md` | Done | deps: S35, S33 |
| S37 | Simple (score-only) result entry (optional) | `2026-12-06_1200-simple-result-entry.md` | Done | deps: S35, S36; In scope (decision 2026-12-06) |
| S38 | Standings calculation and sort (pure Dart) | `2026-12-06_1205-standings-domain-calc-and-sort.md` | Done | deps: S34 |
| S39 | Standings controller and data source | `2026-12-06_1210-standings-controller-and-data-source.md` | Done | deps: S38, S33, S25 |
| S40 | Standings tab table UI | `2026-12-06_1215-standings-table-ui.md` | Done | deps: S39, S21, S07 |
| S41 | Standings refresh after results (revision-based) | `2026-12-06_1220-standings-refresh-after-results.md` | Done | deps: S40, S36; Revision-based refresh only; realtime in Backlog |

**Exit criteria:**

- [x] Set-by-set result entry rejects exactly what the old validator/trigger rejected; saving updates standings and (via trigger) league status.
- [ ] Standings numbers and order equal the old SQL view for the same data (S49 parity test). Deferred: S49 is in a later release; owner confirmed standings by manual check.
- [x] Q-05 step 1 applied (overwrite flag + audit log S70); S71 lifecycle edge cases fixed; S41 refresh is revision-based only.
- [x] League status shown in the app matches the DB status after schedule generation and results (verified manually against local Supabase; moved from v0.3.0).

---

## v0.6.0 Public pages

**Theme:** Public (anonymous) pages: match page with owner QR, static policy pages, and the new public league page.

| ID | Spec | File | Status | Notes |
|---|---|---|---|---|
| S42 | Public match detail service and anonymous access | `2026-12-06_1225-public-match-service-and-anon-access.md` | Done | deps: S33, S11 |
| S43 | Public match page | `2026-12-06_1230-public-match-page.md` | Done | deps: S42, S06 |
| S44 | Match QR code (owner only) | `2026-12-06_1235-match-qr-code.md` | Done | deps: S43 |
| S45 | Public league page: standings and schedule (NEW) | `2026-12-06_1240-public-league-page.md` | Done | deps: S40, S42; In scope (decision 2026-12-06); NEW |
| S46 | VolleyRef privacy policy pages (EN / PL) | `2026-12-06_1245-volleyref-policy-pages.md` | Superseded | deps: S06; Superseded by S67 (decision S47 option D) |
| S67 | Static policy pages (HTML) for VolleyRef | `2026-12-06_1245a-static-policy-pages.md` | Done | deps: S06; NEW (from S47) |
| S47 | Public pages hosting and SEO: decision record | `2026-12-06_1250-public-hosting-and-seo-decision.md` | Done | deps: S06; Decision record (option C + D), 2026-12-06 |
| S87 | League visibility: indicator and toggle | `2026-12-08_1100-league-visibility-toggle.md` | Done | deps: S45; NEW: owner feedback 2026-12-08 |
| S88 | Two QR codes on the match page: spectator and referee | `2026-12-08_1110-two-match-qr-codes.md` | Done | deps: S44; NEW: owner feedback 2026-12-08 |

**Exit criteria:**

- [x] Anonymous sees public matches, gets 404 for private ones; QR only for the owner; QR payload byte-identical to legacy.
- [x] `/policies/volleyref` and `/pl` live as static HTML at identical URLs (S67).
- [x] Public league page live (S45); S47 decision (option C + D) recorded.

---

## v0.7.0 Parity hardening (e2e, polish, cutover)

**Theme:** Prove parity, polish, and do the first production deploy (Netlify, edge meta injection). The Flutter build replaces the unused Astro site on `https://gamegrid-volley.netlify.app` and the unused hosted database is recreated from `supabase/migrations/`; only `prod` and `local` exist (decision 0016, 2026-12-09).

| ID | Spec | File | Status | Notes |
|---|---|---|---|---|
| S48 | End-to-end smoke tests on the web build | `2026-12-06_1255-e2e-smoke-web.md` | Draft | deps: S36, S40, S43 |
| S68 | Netlify edge function: per-page meta for link previews | `2026-12-06_1255a-netlify-edge-meta-injection.md` | Draft | deps: S43, S45, S47; NEW (from S47) |
| S49 | RLS and visibility integration tests against a real Supabase | `2026-12-06_1300-rls-visibility-integration-tests.md` | Done | deps: S42, S31, S39 |
| S50 | Parity checklist and data verification | `2026-12-06_1305-parity-checklist-and-data-verification.md` | Draft | deps: S48, S49 |
| S51 | Responsive layout and accessibility polish | `2026-12-06_1310-responsive-accessibility-polish.md` | Draft | deps: S40, S36, S27 |
| S52 | Error handling, offline and session-expiry behaviour | `2026-12-06_1315-error-handling-offline-session-expiry.md` | Draft | deps: S10, S07 |
| S53 | Cutover: deployment, DNS, auth redirect URLs, rollback | `2026-12-06_1320-cutover-deploy-and-rollback.md` | Draft | deps: S67, S68, S50, S47, S15; 2026-12-09: greenfield first deploy, no DNS switch or Astro rollback (decision 0016, Backtrack 9) |
| S85 | Referee app QR handoff and local run task | `2026-12-08_1000-referee-app-qr-handoff.md` | Draft | deps: S44, S86; NEW: owner request 2026-12-08 (cross-project with refereeApp); narrowed to local-run tooling, contract owned by S86 |
| S86 | GameGrid to VolleyRef link: referee QR, assignment, live score and status | `2026-12-08_0950-referee-app-link-contract.md` | Approved | deps: S43, S44; NEW: owner request 2026-12-08 (cross-project with refereeApp); extends S66, pulls minimal S63/S65 forward |
| S89 | Production hardening delta migration (legacy to squashed baseline) | `2026-12-09_1200-production-hardening-delta-migration.md` | Approved | deps: S53, S49; NEW 2026-12-09 (verifier finding on S53): production runs the legacy schema, the baseline carries decision 0007; one forward migration before the S86 files, baseline not edited; 2026-12-09: production purpose dropped (hosted DB recreated from zero, decision 0016), file stays as a harmless idempotent migration |

**Exit criteria:**

- [ ] E2E smoke green (first `e2e.yml` run on GitHub) and the production smoke passed (runbook step 13); RLS integration tests green; every inventory id covered in `docs/parity-checklist.md`.
- [ ] ~~Runbook rehearsed on staging; DNS switched; rollback available for 30 days; Supabase migration history repaired (S89 delta applied).~~ Replaced 2026-12-09 (decision 0016) by: hosted database recreated from `supabase/migrations/` after the owner's written confirmation, with an empty `public` diff and the schema-qualified cron command (runbook steps 1 to 3); Flutter build live on `https://gamegrid-volley.netlify.app` with the Astro Git link and builds removed (runbook steps 7, 10, 11); policy URLs verified; edge function (S68) live.
- [ ] Zero open `Q-*` items without an owner decision.

---

## v0.7.1 Branding and sharing

**Theme:** Owner requests of 2026-12-10, after the first production deploy: one product name (`GameGrid-volley`) and a top bar that does not jump, the VolleyRef policy pages in the look of the app, and sharing: copy the public link of a league and of a match, download and print QR codes. Closes the Backlog row "QR download/print, shareable public links". Starts after the production smoke test (v0.7.0 sign-off) and before v0.8.0.

| ID | Spec | File | Status | Notes |
|---|---|---|---|---|
| S113 | App name GameGrid-volley and a top bar without the page title | `2026-12-10_0900-brand-name-and-top-bar-without-section.md` | Done | deps: S17, S51; NEW: owner request 2026-12-10 |
| S114 | Policy pages in the look of the app | `2026-12-10_0905-policy-pages-app-look.md` | Done | deps: S67, S73, S113; NEW: owner request 2026-12-10; text unchanged (decision 0017) |
| S115 | Copy the public link of a league and of a match | `2026-12-10_0910-copy-public-links.md` | Done | deps: S45, S87, S88; NEW: owner request 2026-12-10 |
| S116 | Download and print the QR codes | `2026-12-10_0915-qr-download-and-print.md` | Done | deps: S88, S115; NEW: owner request 2026-12-10; web only, no new packages (owner 2026-12-10) |
| S117 | Team logo from any HTTPS host (web) | `2026-12-14_0900-team-logo-cross-origin.md` | Done | deps: S73, S26, S27; NEW: owner bug report 2026-12-14 (CORS blocks the XHR image fetch, the default logo shows); fix is `webHtmlElementStrategy.fallback`, no new package |

**Exit criteria:**

- [ ] The top bar shows only the brand, the actions and the account control; the name `GameGrid-volley` is used in the app, the web manifest, the tab title and link previews.
- [ ] The policy pages share the app colours, type and header; the legal text is byte-identical.
- [ ] The owner copies the link of a public league and of a match, opens it in a private window, downloads and prints a QR code that scans, and sees a team logo set by a URL of a host without CORS.

---

## v0.7.2 UI polish

**Theme:** Owner requests of 2026-12-14 after the first use of v0.7.1: the league share block is too tall (one row of four actions and a QR dialog instead), and the top bar brand must not show a hover or press effect. Starts right after v0.7.1 and before v0.8.0.

| ID | Spec | File | Status | Notes |
|---|---|---|---|---|
| S118 | League share toolbar and QR dialog | `2026-12-14_1000-league-share-toolbar-qr-dialog.md` | Done | deps: S115, S116; NEW: owner request 2026-12-14; button labels become "Download QR" and "Print QR" |
| S119 | Top bar brand without a hover or press effect | `2026-12-14_1005-top-bar-brand-no-hover-effect.md` | Done | deps: S113; NEW: owner request 2026-12-14; keyboard focus ring kept |
| S121 | Rename the product to SMYLE-volley (user-visible) | `2026-12-14_1110-rename-product-to-smyle.md` | Done | deps: S113, S114, S116; NEW: owner request 2026-12-14, decision 0018 (GAMEGRID is a US trademark); identifiers, package and docs stay |

**Exit criteria:**

- [ ] The owner league page shows Copy link, Display QR, Download QR and Print QR in one row; Display QR opens a dialog with the code and Download QR and Print QR.
- [ ] The top bar brand shows no overlay on hover or press; keyboard focus still shows.

---

## v0.8.0 RBAC & invitations

**Theme:** NEXT PHASE: role-based access (owner/admin/viewer in league_members), invitations by email (transport interface, provider TBD), role management UI, one-time results, version handling. First release allowed to change the schema.

| ID | Spec | File | Status | Notes |
|---|---|---|---|---|
| S24 | League version (optimistic concurrency) handling | `2026-12-06_1055-league-version-concurrency.md` | Done | deps: S18, S23; Moved from v0.3.0 (decision 2026-12-06): co-editors |
| S54 | league_members table, enum and backfill | `2026-12-06_1325-league-members-schema.md` | Done | deps: S53 |
| S55 | Role helper SQL functions | `2026-12-06_1330-role-helper-functions.md` | Done | deps: S54 |
| S56 | RLS policies rewrite on league_members | `2026-12-06_1335-rls-policies-rewrite.md` | Done | deps: S55 |
| S69 | One-time result entry and owner-only correction | `2026-12-06_1335a-one-time-result-entry-and-owner-correction.md` | Done | deps: S56, S35, S70; NEW (from S35 decision) |
| S57 | pgTAP tests for RLS and role helpers | `2026-12-06_1340-pgtap-rls-tests.md` | Done | deps: S56 |
| S58 | Flutter model and service for league members | `2026-12-06_1345-league-members-flutter-service.md` | Done | deps: S56, S18 |
| S122 | League member management RPCs | `2026-12-06_1356-league-member-management-rpcs.md` | Done | deps: S56, S58; NEW 2026-12-14 (owner decision: shortened path): owner-only add by e-mail of an existing user, change role, remove, leave, list |
| S123 | Members tab (existing users, without invitations) | `2026-12-06_1358-members-tab-without-invitations.md` | Done | deps: S122, S58, shell and tabs; NEW 2026-12-14 |
| S124 | Guard finished matches against delete and team changes | `2026-12-14_1130-finished-match-delete-and-team-guard.md` | Done | deps: S69; NEW 2026-12-14 (finding of the S69 review) |
| S125 | Email outbox payload retention (30 days) | `2026-12-15_1000-email-outbox-payload-retention.md` | Done | deps: S104, S60; NEW 2026-12-15 (owner decision after the S60 review) |
| S126 | League name without control characters | `2026-12-15_1010-league-name-no-control-characters.md` | Done | deps: S60; NEW 2026-12-15 (owner decision after the S60 review) |
| S127 | Deno tests for Supabase functions in CI | `2026-12-15_1020-deno-tests-in-ci.md` | Done | deps: S60, S104; NEW 2026-12-15 (owner decision) |
| S128 | Live check of the invitation flow | `2026-12-15_1030-invitation-live-check.md` | Done | deps: S60; NEW 2026-12-15 (owner decision; local script plus owner-only production procedure) |
| S59 | league_invitations table and policies | `2026-12-06_1350-invitations-schema.md` | Done | deps: S56 |
| S60 | Invite edge function and custom SMTP | `2026-12-06_1355-invite-edge-function-and-smtp.md` | Done | deps: S59, S104; narrowed 2026-12-09: enqueues into the S104 outbox, transport moved to S104; provider in Backlog |
| S61 | Members tab and role management UI | `2026-12-06_1400-role-management-ui.md` | Done | deps: S123, S60, S58, S21; narrowed 2026-12-14: only the invitation parts (invite by e-mail, pending list, revoke) on top of the S123 tab |
| S62 | Invitation acceptance flow | `2026-12-06_1405-invitation-accept-flow.md` | Done | deps: S60, S59, S11 |
| S104 | Transactional email: outbox queue and worker | `2026-12-06_1350a-email-outbox-queue.md` | Done | deps: S53; NEW 2026-12-09 (owner request F): outbox table + pg_cron/Edge Function worker, retries, idempotency, rate limits, EN/PL templates; S60, S65, S94, S106 depend on it |
| S120 | Revoke TRUNCATE from the API roles | `2026-12-14_1100-revoke-truncate-from-api-roles.md` | Done | deps: S57; NEW 2026-12-14 (finding of S57): anon and authenticated hold TRUNCATE, which bypasses RLS |

**Exit criteria:**

- [ ] pgTAP matrix green in CI (Q-06/Q-07 already closed by the squashed migrations); one-time result entry with owner-only correction (S69); version handling (S24).
- [ ] Owner invites an admin by email; invitee accepts via link and sees the league; viewer cannot mutate.
- [ ] Every app email goes through the S104 outbox: no loss when the transport fails (retries, dead after 5), no duplicates (idempotency keys), EN/PL templates, visible in local Inbucket.
- [ ] Existing single-owner leagues behave exactly as before (backfill verified).

---

## v0.8.1 Teams core

**Theme:** NEXT PHASE (owner request 2026-12-09, release placement amended the same day): everything v0.9.0 needs from the team feature, so v0.9.0 never waits on v0.10.0. Remote config (`app_config`), manager-owned team profiles with the database-enforced limit (default 3), rosters and staff with volleyball roles, the My teams page and editor, team search for league admins and league links (manager confirmation, or direct when the team has no manager), and the GameGrid privacy policy (roster personal data is stored from this release on). Design record S90. S94 and S98 need S56/S58 (v0.8.0); S91, S92, S93, S96, S97 and S101 can start right after the cutover (S53), in parallel with v0.8.0.

| ID | Spec | File | Status | Notes |
|---|---|---|---|---|
| S90 | Teams and their managers: design record | `2026-12-09_1300-teams-and-managers-design-record.md` | Draft | deps: -; NEW: owner request 2026-12-09; options, GDPR engineering analysis; all 10 questions decided by the owner 2026-12-09 (D1-D10) |
| S91 | Remote config values in an app_config table | `2026-12-09_1305-app-config-remote-values.md` | Done | deps: S53, S90; NEW: backend; no RBAC needed; moved from v0.10.0 (2026-12-09) |
| S92 | Team profiles and team managers: schema, limit and RLS | `2026-12-09_1310-team-profiles-and-managers-schema.md` | Done | deps: S91; NEW: backend; no RBAC needed; moved from v0.10.0 (2026-12-09) |
| S93 | Team roster and staff: schema, constraints and RLS | `2026-12-09_1315-team-roster-schema.md` | Done | deps: S92; NEW: backend; personal data (S90 section 8) |
| S94 | Team search RPC and league link requests | `2026-12-09_1320-team-search-and-league-links.md` | Done | deps: S56, S104, S92; NEW: backend; pg_trgm; adds `teams.team_profile_id`; request email through S104 |
| S96 | Flutter models and services for team profiles and roster | `2026-12-09_1330-team-profile-services.md` | Done | deps: S93, S91; NEW |
| S97 | My teams page and team editor (description, roster, staff) | `2026-12-09_1335-my-teams-and-team-editor-ui.md` | Done | deps: S96; NEW |
| S98 | League side: add team with search, and link requests | `2026-12-09_1340-league-team-search-and-link-requests-ui.md` | Done | deps: S94, S97, S58; NEW |
| S132 | A league starts only when its start conditions are met | `2026-12-16_1000-league-start-conditions.md` | Done | deps: S71, S22; NEW 2026-12-16 (production bug: a league without teams was started by its start date; min 4 teams and a schedule, start date editable while PLANNED) |
| S101 | GameGrid privacy policy pages and consent texts | `2026-12-09_1355-gamegrid-privacy-policy-and-consent-texts.md` | Draft | deps: S67, S90; NEW; legal text from the owner (hitl) |
| S131 | Tab bars without a background and a fixed profile rail | `2026-12-16_0900-tabs-and-profile-rail-ui.md` | Done | deps: S16; NEW 2026-12-16 (owner UI review of v0.8.0 on production) |
| S133 | League members (admin, viewer) can open the league page | `2026-12-16_1100-admin-league-access.md` | Done | deps: S123, S58; NEW 2026-12-16 (bug: `getMine` filtered by `user_id`, so an admin got not found and no role; fix is client side, RLS already allows it) |
| S135 | Test environment: branch test, separate Netlify site and database, promotion flow | `2026-12-23_0900-test-environment-and-promotion-flow.md` | Done | deps: S53; NEW 2026-12-23 (owner, decision 0021): `dev` -> `test` -> `master`, test site and project, previews on test, demo data on test |

**Exit criteria:**

- [ ] A manager creates teams up to `max_teams_per_manager` (database-enforced; changing the value in `app_config` takes effect without a release) and maintains description, players and staff; roster rules are database constraints (pgTAP).
- [ ] A league admin finds any team (private ones too) after 3 typed characters and links it with a manager's confirmation, or directly when the team has no manager; unlinked entries, standings, schedule, QR and referee RPCs behave exactly as before.
- [ ] GameGrid privacy policy published (S101, legal text from the owner) before this release ships.

---

## v0.9.0 Referee integration

**Theme:** NEXT PHASE: referees (system role by self-declaration, assignment scoped to a match) assigned by owners/admins with favourites, confirming their assignments; results from VolleyRef accepted only from the confirmed referee and approved in GameGrid; statistician role derived from team staff entries (v0.8.1) and statistics accepted only from statisticians of the two teams, readable only by the team's statisticians, the team owner and users they authorise; email notices through S104; contract with the referee app, which will use Supabase Auth only (complete switch). Owner requirements 2026-12-09 (A, C, D, E, F); referee availability (B) is Backlog.

| ID | Spec | File | Status | Notes |
|---|---|---|---|---|
| S63 | Referee role, assignment confirmation states and RLS | `2026-12-06_1410-match-referee-assignment-schema.md` | Done | deps: S56; rescoped 2026-12-09 (table shipped early in S86): referee role, pending/confirmed/declined/expired/revoked |
| S105 | Favourite referees per league and referee search | `2026-12-06_1410a-favourite-referees-and-picker.md` | Done | deps: S63; NEW 2026-12-09 (requirement A) |
| S64 | Assign referee to match (UI) | `2026-12-06_1415-referee-assignment-ui.md` | Done | deps: S63, S105, S58, S33; updated 2026-12-09: favourites first, greyed avatar until confirmed, profile referee switch |
| S106 | Referee assignment notifications and "My refereeing" page | `2026-12-06_1415a-referee-assignment-notifications.md` | Done | deps: S63, S104, S64; NEW 2026-12-09 (requirement E) |
| S65 | Referee result proposal and approval in GameGrid | `2026-12-06_1420-referee-result-submission.md` | Done | deps: S63, S34, S35, S69, S104; rescoped 2026-12-09 (requirement D): submission is a proposal, owner/admin approves |
| S107 | Result approval UI for referee proposals | `2026-12-06_1420a-referee-result-approval-ui.md` | Done | deps: S65, S36; NEW 2026-12-09 (requirement D) |
| S75 | RPC my_assigned_matches for the referee app | `2026-12-06_1422-my-assigned-matches-rpc.md` | Done | deps: S63, S65; NEW (split from S66); 2026-12-09: pending assignments with status |
| S76 | Supabase Auth configuration for the referee app clients | `2026-12-06_1423-auth-config-for-referee-app.md` | Done | deps: S65; NEW (from S66 decision) |
| S66 | Referee app integration contract and identity decision | `2026-12-06_1425-referee-app-integration-contract.md` | Done | deps: S65, S44, S75, S76; Decision record: complete switch to Supabase Auth (2026-12-06) |
| S108 | Statistician role from a team staff declaration: schema and RPCs | `2026-12-09_1410-statistician-role-schema.md` | Done | deps: S93, S94, S63; NEW 2026-12-09 (requirement C); S93 and S94 are in v0.8.1 |
| S109 | Statistician link UI: declare, invite and accept | `2026-12-09_1415-statistician-link-ui.md` | Done | deps: S108, S97; NEW 2026-12-09 (requirement C); S97 is in v0.8.1 |
| S110 | VolleyRef match access check and statistics from statisticians | `2026-12-09_1420-match-statistics-and-volleyref-access.md` | Done | deps: S108, S65; NEW 2026-12-09 (requirement C); statistics access list `team_statistics_grants` (owner decision 2026-12-09) |
| S111 | VolleyRef contract update for assignments, approval and statistics | `2026-12-09_1425-referee-app-contract-v3.md` | Done | deps: S66, S63, S75, S110; NEW 2026-12-09: the only spec that edits `docs/referee-app-contract.md` for v0.9.0 |
| S112 | Statistics access list UI | `2026-12-09_1430-statistics-access-grants-ui.md` | Done | deps: S110, S109; NEW 2026-12-09 (owner decision: statistics readable only by users authorised by the statistician or team owner) |

**Exit criteria:**

- [ ] Owner/admin assigns a referee (favourites first); the referee confirms or declines (email + in-app); pending shows a greyed avatar; only a confirmed referee can start, push or submit.
- [x] A VolleyRef result from the confirmed referee waits for approval in GameGrid; standings change only after approval; anyone else's submission is refused and stores nothing.
- [x] Referee role only from the profile declaration; a QR claim without it is refused with `referee_role_required` and never creates the role.
- [ ] Statistician role exists only while a linked statistician staff entry exists; statistics are accepted only from statisticians of the two teams and readable only by the team's statisticians, its owner and users on the access list; `my_match_access` gates the VolleyRef tabs. No statistics display in GameGrid.
- [x] Contract document and golden QR test in place; identity decision recorded (complete switch to Supabase Auth, S66); `my_assigned_matches` (S75) and auth configuration (S76) done. The referee-app side is a Backlog thread.

Exit check 2026-12-23 (S66 close; `flutter test` 2946 passed, `supabase test db` 2220 passed): boxes 2, 3 and 5 are proven by pgTAP and Dart tests (standings follow from the match becoming finished only on approval; S76 is documentation, its hosted values are owner steps in `hitl-todo.md`). Boxes 1 and 4 stay open until a manual check: real e-mail delivery of the assignment notices and the in-app notice in the running app (the outbox rows and the greyed avatar widget are tested); `my_match_access` gating of the VolleyRef tabs needs the referee app (the RPC is tested).

---

## v0.9.1 Team editor polish and account roles

**Theme:** Owner request of 2026-12-28 after the first use of v0.9.0 on the test site: a person who plays and also holds a staff role (for example the statistician) shows only under Players in the team editor; the manager expects them under Staff too. Only S137, S140 and S142 change the schema (migrations 20261228100000 to 20261228130000); S136, S138, S139 and S141 are frontend only. Also in v0.9.1: owner request of 2026-12-28 (decision 0023): a team manager who never runs a league should land on their teams, not on an empty league list. Account roles `organizer`, `team_owner` and `referee` say what an account may start; only the platform owner grants them, in the database. The dashboard shows the sections the roles or the user's data unlock, and the buttons follow the roles. Replaces the self-declared referee role of S63.

| ID | Spec | File | Status | Notes |
|---|---|---|---|---|
| S136 | Staff list includes players with a staff role | `2026-12-28_1000-staff-list-includes-players-with-staff-roles.md` | Done | deps: S97, S109; NEW: owner request 2026-12-28; changes the S97 rule `staff = no player role`; same entry in both lists |
| S137 | Account roles: schema, creation gates and backfill | `2026-12-28_1010-account-roles-schema-and-gates.md` | Done | deps: S63, S92, S108; NEW: backend, decision 0023; amends S63; edits `docs/referee-app-contract.md` (VolleyRef build follows) |
| S138 | Account roles in the app: service, state and buttons | `2026-12-28_1020-account-roles-in-the-app.md` | Done | deps: S137, S64, S97; NEW: decision 0023; profile referee switch becomes read-only |
| S139 | Role-based dashboard | `2026-12-28_1030-role-based-dashboard.md` | Done | deps: S138, S19, S106, S97; NEW: decision 0023; sections My teams, My leagues, My refereeing, Statistics |
| S140 | Team invitation to a league: cancel removes the entry, decline marks it | `2026-12-28_1040-cancel-team-invitation-removes-entry.md` | Done | deps: S94, S98, S132; NEW: owner decisions 2026-12-28 (option A for cancel; decline red with renew, left out of the schedule and start conditions, removed at schedule or start); backend + UI |
| S141 | Dashboard notifications section and full-width request cards | `2026-12-28_1050-dashboard-notifications-section.md` | Done | deps: S139, S98, S106; NEW: owner request 2026-12-28; league requests and referee assignments |
| S142 | League invitations in the app | `2026-12-28_1100-league-invitations-in-the-app.md` | Done | deps: S141, S59, S62; NEW: owner request 2026-12-28; `my_league_invitations`, `respond_league_invitation`, decline |

**Exit criteria:**

- [ ] In My teams > team, a person with the roles player and statistician shows under Players and under Staff; the Staff entry shows only the staff roles, and editing or deleting it acts on the same entry.
- [ ] An account without roles cannot create a league or a team (database refusal, pgTAP) and sees no create buttons; after the owner grants `team_owner` with `admin_set_account_role` it can create a team.
- [ ] A team-owner-only account lands on a dashboard with only My teams; an invited league admin without `organizer` sees the league under My leagues.
- [ ] The referee role cannot be self-declared any more; the VolleyRef contract says so and VolleyRef shows "ask the administrator".
- [ ] Existing league owners and team owners keep creating after the backfill.
- [ ] Cancelling a team invitation removes the entry; a declined invitation shows red with "Renew invitation", is left out of the schedule and the start conditions and is removed when the schedule is generated or the league starts.
- [ ] The dashboard shows pending league requests, referee assignments and league invitations in a Notifications section with full-width cards, answerable there.

---

## v0.9.2 Admin panel

**Theme:** Owner request of 2026-12-29 (decision 0024): the platform owner manages accounts in the app instead of the SQL editor. A new account role `platform_admin`, granted only in the database (for now only the owner), opens an admin panel with tabs: Users (search the registered accounts, grant and revoke `organizer`, `team_owner` and `referee`, send a password reset link, change a name or an e-mail) and Activity (the admin audit log). The database checks the role in every admin RPC; the e-mail change and the reset link run in an Edge Function that checks the role before it uses the service-role key.

| ID | Spec | File | Status | Notes |
|---|---|---|---|---|
| S143 | Admin role, admin panel, user search and account roles | `2026-12-29_1000-admin-role-panel-and-user-roles.md` | Done | deps: S137, S138; NEW: owner request 2026-12-29, decision 0024; `platform_admin`, `admin_audit_log`, admin RPCs, `/admin` |
| S144 | Admin account actions: password reset link, name and e-mail change | `2026-12-29_1010-admin-account-actions.md` | Done | deps: S143, S134; NEW: decision 0024; Edge Function `admin-account`, `admin_update_full_name`; the admin never sets a password |
| S162 | UI polish after the v0.9.2 review: gold primary actions, section headings, admin panel, fresh assets | `2026-12-29_1500-ui-polish-after-admin-panel-review.md` | Done | deps: S143, S144; NEW: owner review 2026-12-29; `FilledButton` gold, dashboard heading actions, `/assets/*` revalidated |

**Exit criteria:**

- [ ] Only an account with `platform_admin` (granted in the SQL editor) sees the Admin panel; every admin RPC refuses other accounts (pgTAP).
- [ ] The owner finds an account by e-mail or name and grants or revokes `organizer`, `team_owner` and `referee`; `platform_admin` cannot be granted from the app.
- [ ] The owner sends a password reset link, changes a name and an e-mail; the user signs in with the new address.
- [ ] Every admin action is in the Activity tab; clients cannot write the audit log.

---

## v0.9.3 Polish after the v0.9.2 test

**Theme:** Owner test of v0.9.2 on the test site (2026-12-29), with priority on function and on not overwhelming the user. Approved by the owner on 2026-12-30 ("realizuj tam zadanie implementacji v0.9.3"); open questions take their stated defaults. Stale assets after a deploy, three input bugs, the owner's own team waiting for the owner's own acceptance, and a heavy league page. Added on 2026-12-30 by the owner: the admin panel review fixes (S169: no admin e-mail change for anyone, the audit log keeps only the field name) and the v0.9.1 review fixes (S170 backend docs, S171 guard tests, per-source notification errors and cleanups).

| ID | Spec | File | Status | Notes |
|---|---|---|---|---|
| S163 | Versioned web assets per deploy | `2026-12-30_0900-versioned-web-assets.md` | Done | deps: S162; NEW: `assetBase` `b/<sha>/`, Netlify rewrite, CI only |
| S164 | Result and form entry fixes | `2026-12-30_0905-result-and-form-entry-fixes.md` | Done | deps: S162; invalid set not counted, team dialog focus and Enter, create-league errors clear |
| S165 | Own team linked at once | `2026-12-30_0910-own-team-linked-at-once.md` | Done | deps: S162; NEW migration `request_team_link`, pgTAP |
| S166 | League page declutter | `2026-12-30_0915-league-page-declutter.md` | Done | deps: S162; one Share button, compact header, one readiness box, team rows with a menu |
| S167 | Visual consistency: admin selection, chips, avatars, primary buttons | `2026-12-30_0920-visual-consistency.md` | Done | deps: S162; tonal default in the theme (S162 review leftover) |
| S168 | Match page and profile layout | `2026-12-30_0925-match-page-and-profile-layout.md` | Done | deps: S166, S167 |
| S169 | Admin panel review fixes: no e-mail change, audit log without personal data | `2026-12-30_0930-admin-panel-review-fixes.md` | Done | deps: S144, S167; NEW migration (log without values, scrub, `is_system_user`), Edge Function `admin-account` reset only, decision 0025 |
| S170 | v0.9.1 review: backend docs gaps | `2026-12-30_0935-account-roles-review-backend-docs.md` | Done | deps: S140; docs only |
| S171 | v0.9.1 review: guard tests, per-source notification errors, cleanups | `2026-12-30_0940-account-roles-review-app-fixes.md` | Done | deps: S142, S168 |

**Exit criteria:**

- [ ] After a deploy that changes the icon font, a browser that visited before shows the new icons without a hard reload.
- [ ] The result preview never counts an invalid set; Add team saves from the keyboard.
- [ ] The league owner adds their own team and it is linked at once, after one confirmation.
- [ ] A public league page shows one Share button and reaches the tabs within about 220 dp; the team list has one row per team.
- [ ] The S51 overflow sweep and the e2e suite pass.

---

## v0.10.0 Teams & managers

**Theme:** NEXT PHASE (owner request 2026-12-09): the public and claim parts of the team feature built on v0.8.1: effective team visibility (forced public while in an ongoing public league, one-time notice), public team page, claim links for league entries (also to register, with the team assigned on email confirmation) and player photos. Design record S90. Also in v0.10.0 (owner request 2026-12-29, design record S145): one-day tournaments that start with groups or with a knockout bracket, a random group draw with seeded teams, a bracket view generated from the number of teams, fixed rules for uneven cases (for example 15 teams in 4 groups: 4, 4, 4, 3), and a playoff that turns a league into a knockout stage after its regular season. S146-S149 and S153 are pure Dart or presentation and can start now (S145 approved 2026-12-29); S150 needs S56.

| ID | Spec | File | Status | Notes |
|---|---|---|---|---|
| S95 | Team visibility, seen state and the public team projection | `2026-12-09_1325-team-visibility-and-public-projection.md` | Draft | deps: S93, S94; NEW: backend |
| S99 | Claim link for a league entry: schema and RPCs | `2026-12-09_1345-team-claim-link-schema.md` | Draft | deps: S94; NEW: backend; S86 claim pattern, no email needed |
| S100 | Claim link UI: share from the league, accept as manager | `2026-12-09_1350-team-claim-link-ui.md` | Draft | deps: S99, S98, S11; NEW |
| S102 | Public team page and the visibility notice | `2026-12-09_1400-public-team-page-and-visibility-notice.md` | Draft | deps: S95, S97, S45, S101; NEW; release only after the lawyer items |
| S103 | Player photos: private bucket, consent gate and signed URLs | `2026-12-09_1405-player-photos-storage.md` | Draft | deps: S102; NEW; first Storage use; release only after the lawyer items |
| S129 | Referee app integration (VolleyRef with the web app) | `2026-12-15_1040-referee-app-integration-release.md` | Draft | deps: S86, S85, S130; NEW 2026-12-15 (owner request): scanner and RPC client in the referee repo, real-device check, guide kept in sync |
| S130 | Claim without an account: anonymous referee and activation | `2026-12-15_1035-claim-without-account-anonymous-referee.md` | Draft | deps: S86, S76; NEW 2026-12-15 (owner), rescoped 2026-12-17 by decision 0020 (Firebase link dropped): anonymous sign-in, e-mail activation, 7-day cleanup, anonymous-user audit; open: S63 `referee_role_required` for anonymous claims |
| S134 | SMYLE account web flows for VolleyRef: client hint and account deletion | `2026-12-17_1000-smyle-account-web-flows.md` | Done | deps: S13, S14, S15, S67; NEW 2026-12-17 (owner, decision 0020): `client=volleyref` on register/reset/callback, `/account/delete` with Edge Function, VolleyRef policy update; contract v1 in `docs/referee-integration-guide.md` section 1a |
| S145 | Tournaments (groups and knockout, one day) and league playoffs: design record | `2026-12-29_1100-tournaments-design-record.md` | Approved | deps: S30, S38, S132; NEW: owner request 2026-12-29; Q1-Q6 decided 2026-12-29 (best of 3 with rules for VolleyRef, playoff after FINISHED and automatic, FIVB cross-group method, one-time draw in the database, walkover, halves rule); Q7 decided 2026-12-29 (redraw by the league owner, public draw log); T1-T17 and S145-S161 approved by the owner 2026-12-29 |
| S146 | Tournament group sizes and draw options | `2026-12-29_1105-tournament-groups-domain.md` | Approved | deps: S145; NEW: pure Dart; the draw itself is in the database (S151) |
| S147 | Group ranking, tie-breaks and qualification | `2026-12-29_1110-group-ranking-and-qualification-domain.md` | Approved | deps: S38, S145, S146; NEW: pure Dart; head-to-head and small points for tournaments and playoffs only |
| S148 | Knockout bracket builder | `2026-12-29_1115-knockout-bracket-domain.md` | Approved | deps: S145, S147; NEW: pure Dart; byes, seeding, same-group avoidance |
| S149 | One-day tournament timetable | `2026-12-29_1120-one-day-timetable-domain.md` | Approved | deps: S30, S145, S148; NEW: pure Dart; courts and slots |
| S150 | Tournament schema and RLS | `2026-12-29_1125-tournament-schema-and-rls.md` | Approved | deps: S56, S132, S145; NEW: backend; additive |
| S158 | Match rules: schema, validation and the VolleyRef contract | `2026-12-29_1127-match-rules-schema-and-contract.md` | Approved | deps: S69, S65, S86, S111, S150; NEW: owner decision 2026-12-29 (S145 Q1); contract agreed with the refereeApp session 2026-12-29; additive inside QR v2 |
| S160 | Walkover result | `2026-12-29_1132-walkover-result.md` | Approved | deps: S69, S158, S151; NEW: owner decision 2026-12-29 (S145 Q4); full win, sets 25:0 |
| S151 | Tournament RPCs, knockout advancement, lifecycle and result locks | `2026-12-29_1130-tournament-rpcs-and-advancement.md` | Approved | deps: S71, S69, S65, S124, S150; NEW: backend; changes the FINISHED rule and `generate_league_schedule` |
| S152 | Tournament service, models and fakes | `2026-12-29_1135-tournament-service-and-models.md` | Approved | deps: S146, S147, S148, S149, S151; NEW |
| S159 | Match rules in the app: model, scoring, result entry and settings form | `2026-12-29_1137-match-rules-in-the-app.md` | Approved | deps: S38, S158, S152; NEW; may split at implementation |
| S153 | Bracket view component | `2026-12-29_1140-bracket-view-component.md` | Approved | deps: S73, S79, S148; NEW; 2 to 64 places, dev gallery samples |
| S154 | Create a tournament and draw the groups | `2026-12-29_1145-create-tournament-and-draw-ui.md` | Approved | deps: S20, S152, S159; NEW |
| S155 | Tournament pages: groups, bracket and knockout generation | `2026-12-29_1150-tournament-groups-and-bracket-pages.md` | Approved | deps: S39, S45, S160, S153, S154; NEW; admin and public; may split at implementation |
| S157 | Playoff auto-generation in the database (SQL ranking with Dart parity) | `2026-12-29_1152-playoff-auto-generation-in-db.md` | Approved | deps: S104, S141, S147, S148, S151; NEW: owner decision 2026-12-29 (S145 Q5) |
| S161 | Redraw by the league owner and the public draw log | `2026-12-29_1157-draw-reset-and-public-draw-log.md` | Approved | deps: S151, S155; NEW: owner decision 2026-12-29 (S145 Q7, amended: league owner, not the platform admin) |
| S156 | League playoff: a league moves into a knockout stage | `2026-12-29_1155-league-playoff-stage.md` | Approved | deps: S83, S155, S157; NEW: owner request 2026-12-29; also for FINISHED leagues, Table and Playoff tabs on one link |

**Exit criteria:**

- [ ] A league admin hands an entry to its manager with a claim link; a person without an account registers from it and owns the team after confirming the email (any device).
- [ ] A team in an ongoing public league is public; when that league ends, is archived or goes private, or the team leaves, the owner's stored default applies unless another ongoing public league still forces it; each manager sees the notice once per change.
- [ ] The public team page shows only the S95 projection: number and position without consent, no gender, nothing personal for minors (checkbox or age below `minor_age_threshold`).
- [ ] The GDPR items of `hitl-todo.md` confirmed by the owner before S102/S103 ship.
- [ ] A referee scans the match QR in VolleyRef, scores the match live and submits the result; the web app shows it (S129).
- [ ] An owner creates a groups tournament for 15 teams in 4 groups (4, 4, 4, 3), runs the draw in the database with seeded teams (teams frozen, draw shown publicly), plays the group stage, settles a tie by hand, and the bracket of 8 (no group pair in round 1, group pairs in opposite halves) runs to the final; the tournament then shows FINISHED (S146-S155).
- [ ] The league owner draws again with a public reason; both draws, the cancellation and the redraw count stay readable in the public draw history; league admins cannot redraw (S161).
- [ ] A walkover ends a match as a full win with 25:0 sets, is marked "w.o." and advances the winner in the bracket (S160).
- [ ] A knockout-only tournament of 5 teams shows a bracket of 8 with 3 byes, generated from the team count (S148, S153).
- [ ] A league with an automatic playoff goes from its last regular match straight into the playoff bracket without showing FINISHED; a FINISHED league can add a playoff and reopens; Table and Playoff tabs on the same link, also public (S156, S157).
- [ ] A best-of-3 match claimed in VolleyRef receives its rules (sets to win, timeout length, substitutions) and its 2:1 result is accepted; best of 5 stays the default (S158, S159).

---

## v0.10.1 Code structure

**Theme:** owner decision 2027-01-02 ([0027](../docs/decisions/0027-code-regrouped-by-context.md)): before v0.11.0 the app code is regrouped by context, with a glossary and an import check in CI. Contexts and a common language from domain-driven design, no tactical patterns. Moves only, one context per pull request, in a quiet window after v0.10.0 is merged. No change for the user or the database. Design record S188; the slices (proposed S189 to S195) get their rows when their files are written.

| ID | Spec | File | Status | Notes |
|---|---|---|---|---|
| S188 | App code regrouped by context: design record | `2027-01-02_0900-code-regrouped-by-context.md` | Draft | deps: none (after v0.10.0, before the first v0.11.0 slice); NEW: owner decision 2027-01-02, decision 0027 |

**Exit criteria (draft, final with the slices):**

- [ ] `lib/` holds one folder per context plus `shared/` and `app/`; the type folders `controllers/`, `services/`, `models/`, `pages/`, `domain/` are gone; `test/` mirrors it.
- [ ] `scripts/check_context_imports.sh` passes in CI: no context imports another context's controllers, pages or Supabase implementations.
- [ ] `docs/glossary.md` and `docs/context-map.md` exist; the root `CLAUDE.md`, the micro maps and `agent_docs/architecture.md` describe the new layout; `scripts/audit_claude_md.sh` passes.
- [ ] `flutter analyze`, `flutter test`, the DB integration tests and the e2e tests pass without a change to a test body.

---

## v0.11.0 Team management

**Theme:** NEXT PHASE (owner request 2026-12-31, decision [0026](../docs/decisions/0026-team-management-and-player-accounts.md)): from the feedback of a VolleyRef user. Managers and linked staff write dated notes about players (remarks, to train, strengths, weaknesses); adult players get an account linked to their roster entry and see what the team chose to show (team default and override per player); the team syncs to VolleyRef; referees download the teams of their event, removed from the device after it ends; the statistics PDF of VolleyRef is stored on the team's account after the statistician confirms. 18+, no chat, health data forbidden (S172 section 8.2, mandatory for every spec of the release). Paid by design, flag off at deploy. Design record S172. **Blocker for S179, S180, S183 and S186:** the implementing or orchestrating agent contacts the VolleyRef session before any code and records its answer in the spec (S172 section 7.7).

| ID | Spec | File | Status | Notes |
|---|---|---|---|---|
| S172 | Team management (player notes, player accounts, VolleyRef sync): design record | `2026-12-31_0900-team-management-design-record.md` | Draft | deps: S90, S91, S93, S97, S101, S103, S108, S110, S139, S150; NEW: owner request 2026-12-31, decision 0026 (amends S90 D9); slices S173 to S187; prerequisite: code regrouped by context (own spec); VolleyRef analysis in section 7.4 |
| S173 | Team member links: accounts for players and coaching staff | `2026-12-31_0905-team-member-links.md` | Draft | deps: S172, S108, S93; NEW: backend; opens the S108 link to players and coaches, access levels, roster projection for members |
| S174 | Team plan: paid feature flag, entitlement and seats | `2026-12-31_0910-team-plan-flag-and-seats.md` | Draft | deps: S172, S91, S108; NEW: backend; flag off at deploy, entitlement with seats, seat check on linking |
| S175 | Player notes: schema, visibility, availability and RPCs | `2026-12-31_0915-player-notes-schema.md` | Draft | deps: S172, S173, S174; NEW: backend; notes, visibility, availability (M3), export, purge 3 months after a plan ended |
| S176 | Player notes in the team panel: notebook, visibility and availability | `2026-12-31_0920-player-notes-ui.md` | Draft | deps: S172, S175, S97; NEW; notebook, team defaults, hint against health data (M1), plan banner |
| S177 | Team member invitations: invite a player or coach, accept as an adult | `2026-12-31_0925-team-member-invitations-ui.md` | Draft | deps: S172, S173, S109, S176; NEW; extends S109 to players and coaches, adult statement, seats; ships after S182 |
| S178 | Player and staff view: dashboard section, own card and notebook | `2026-12-31_0930-player-and-staff-team-view.md` | Draft | deps: S172, S176, S177, S139, S141; NEW; dashboard section, own card, staff notebook, notification; ships after S182 |
| S179 | VolleyRef contract: team sync and event teams for referees | `2026-12-31_0935-volleyref-team-sync-and-event-teams.md` | Draft | deps: S172, S173, S174, S150, S111; NEW: backend; my_synced_teams, my_event_teams, contract document; free part |
| S180 | Statistics reports: bucket, metadata and access rules | `2026-12-31_0940-statistics-reports-storage.md` | Draft | deps: S172, S103, S110, S173, S174, S175; NEW: backend; second Storage bucket, two-step upload, players-read setting |
| S181 | Statistics reports on the team page | `2026-12-31_0945-statistics-reports-ui.md` | Draft | deps: S172, S180, S178; NEW; list, signed link, delete, setting |
| S182 | Policies, terms and consent texts for team management | `2026-12-31_0950-team-management-policies.md` | Draft | deps: S172, S101; NEW: content; health data ban and removal (M2), 18+, lawyer items; before S177 and S178 ship |
| S183 | Match squad: schema and RPCs for the league admin and the team | `2026-12-31_0955-match-squad-schema.md` | Draft | deps: S172, S173, S179; NEW: backend; up to 14 (FIVB), league admin or team manager, squads in the VolleyRef answers; free part |
| S184 | Match squad UI: match screen and team panel | `2026-12-31_1000-match-squad-ui.md` | Draft | deps: S172, S183, S97; NEW; one dialog on the match page and in the team panel |
| S185 | Minor rule by checkbox only | `2026-12-31_1005-minor-by-checkbox-only.md` | Draft | deps: S172, S93; NEW: backend and small UI; amends S90 D5; backfill so nobody stops being a minor |
| S186 | Friendly matches: schema, invitation and access | `2026-12-31_1010-friendly-matches-schema.md` | Draft | deps: S172, S183, S174, S158, S150, S94; NEW: backend; hidden competition of format friendly (owner confirms the model), invitation by link request |
| S187 | Friendly matches UI: create, invite, accept and squad | `2026-12-31_1015-friendly-matches-ui.md` | Draft | deps: S172, S186, S184; NEW; team panel section, create dialog, private match page |

**Exit criteria:**

- [ ] A manager or a linked staff member writes a note about a player; the hint against health data is shown at the field (S172 M1).
- [ ] A linked adult player sees only the own published notes of the categories the team shows to that player; pgTAP proves it for anon, a stranger, player, staff and manager.
- [ ] A minor entry cannot be linked to an account.
- [ ] With `team_management_requires_plan` false every team uses the feature; with it true a team without an entitlement gets `plan_required` on writes and still reads its data.
- [ ] VolleyRef shows the user's teams after sign-in, and a referee's event teams disappear from the device after the event (VolleyRef repository).
- [ ] The statistician confirms and the statistics PDF appears on the team's page for the readers of the statistics.
- [ ] The policies and terms forbid health data and describe the removal procedure (S172 M2).
- [ ] Every spec that changes the VolleyRef contract has a filled `## VolleyRef coordination` section, and the VolleyRef-side specs of S172 section 7.4 exist in the VolleyRef repository.
- [ ] A league admin on the match page and a team manager in the team panel set a squad of up to 14 players until the match starts; VolleyRef receives it (S183, S184).
- [ ] The minor mark is the checkbox only; nobody stopped being a minor by the change (S185).
- [ ] A team manager arranges a friendly, the invited team accepts, both set a squad and record statistics; the friendly appears in no league list (S186, S187).

---

## Backlog (unassigned)

Source: `docs/legacy/planning/roadmapTo1.0.md`, findings in the behaviour inventory, and the owner decisions of 2026-12-06. No spec yet unless noted.

| Item | Origin | Notes |
|---|---|---|
| **Owner to confirm: any further backlog threads** | owner message cut off after "SMTP," on 2026-12-06 | Ask the owner for the rest of the list. |
| Tag-based production web deploy | owner 2026-12-09 (S53 G2.2, decision 0016) | The first production deploy keeps `build-web.yml` deploying on every `master` push. The next app version moves the production deploy to release tags `vX.Y.Z` (and manual dispatch), because the footer version comes from `git describe` (`scripts/version.sh`, S81) and should name a release. Needs a spec; no workflow change yet. |
| Custom domain | owner 2026-12-09 (decision 0016) | Not before v1; development stays on `https://gamegrid-volley.netlify.app`. Decide the domain before any referee QR code is printed (QR codes and App Links carry the host; S86 risk). |
| Transactional email provider and domain (SPF/DKIM/DMARC) | decision 0009, S60 | NOT decided. The S104 outbox (v0.8.0) holds the `EmailTransport` interface and the dev implementation (local Inbucket), so the release is not blocked. Production needs: provider choice, sender domain, DNS records, secrets (`TODO` in `.env`), Supabase Auth custom SMTP. |
| Realtime standings | S41 (realtime part removed) | Needs `matches` in the `supabase_realtime` publication, RLS-aware filters, a Flutter channel service behind a flag. Revision-based refresh already ships in S41. |
| Referee availability schedules (default always available; narrow by hours of the day, weekdays or dates) | owner requirement B, 2026-12-09 | Not in v0.9.0. Would filter or rank the S105 picker. |
| Team logo upload to Storage | S29 (see Deferred specs below) | Needs bucket migration + picker dependency. Until then: URL field + default avatar (S73). |
| Standings view returns NULL (not 0) points/wins for teams without points | squash open question | Client coalesces (S38 computes in Dart); a view fix is a small migration if another client needs it. |
| **Referee app moves identity to Supabase Auth (GameGrid)** (CROSS-PROJECT thread) | decision 0010 | **Not started, needs its own brainstorming.** Section below. |
| Tournament formats: double elimination, Swiss, ladder, multi-day tournaments, consolation brackets | old roadmap v0.5.0 | Groups + knockout (one day), knockout and league playoffs are specified in v0.10.0 (S145-S156); the rest stays here. |
| Edit league name/season after creation | old roadmap v0.?.0 | Small spec once RBAC is in. |
| Manual add and remove of matches | old roadmap v0.?.0 | Result correction itself is S69 (v0.8.0). |
| Team roster (players with name and number) | old roadmap | Specified in v0.10.0 (S93, S97). |
| Dark mode toggle (system mode already follows OS) | old roadmap | S01 gives the themes; add a setting. |
| Additional languages beyond EN/PL | old roadmap v0.9.0 i18n | EN + PL ship from v0.1.0. |
| Monetisation: subscription tiers, league limits, Stripe | `docs/legacy/planning/v0.4.0-rbac-monetization-plan.md` | Superseded parts: polymorphic RBAC. Tiers/limits idea still open. |
| Public team pages (slug, social links, gallery) | same plan | BASIC+ tier idea. Basic public team page in v0.10.0 (S102); slug, social links and gallery stay here. |
| Player profiles, player accounts, player self-consent link | S90 D9, S172 | Player accounts for adults are planned in v0.11.0 (decision 0026, 2026-12-31, amends D9). The player self-consent link for public display stays **not planned**. |
| Per-user team limit overrides | S90 section 4 | Together with the monetisation tiers idea. |
| Name sync from a team profile to linked league entries | S90 section 1 | v1 copies the name at link time. |
| Public league landing page: league info, next and last matches, table, bracket and the draw log | owner request 2026-12-29 | Builds on S45 (public league page) and S161 (`draw_log`). Needs a spec. |
| Link-preview meta for public team pages | S102 non-goal | Extends S68. |
| Co-manager invitations for a team | S92 non-goal | `team_manager_role` `manager` exists. |
| Archived leagues view and restore | inventory SCR-DASHBOARD | Archive is currently one-way in UI. |
| DB-side lifecycle enforcement for team writes | S22 open question | Folded into S56 unless dropped. |
| Unique team name per league (DB constraint) | Q-08, squash open question | Uniqueness is enforced only in the app (S27 check); a DB unique index needs a data check on production first. |
| One round per week scheduling / smarter dates | Q-04 | Parity first (S30). |
| Head-to-head and point-ratio tie-breakers | RULE-SORT | Current rule: points, set ratio, name. Tournaments and playoffs get them in S147; leagues keep RULE-SORT. |
| Ownership transfer | S61 non-goal |  |
| Monitoring/crash reporting (old project: none; Sentry mentioned in TODO) | README | Add Crashlytics/Sentry decision. |
| Live scoring from the referee app | old roadmap v1.0.0 | Builds on v0.9.0 contract. |

### Deferred specs (kept for later)

| ID | Spec | File | Status | Notes |
|---|---|---|---|---|
| S29 | Team logo upload to Supabase Storage (optional, NEW) | `2026-12-06_1120-team-logo-upload-storage.md` | Deferred | deps: S27; Deferred to Backlog (decision 2026-12-06); branding and default avatar in S73 |

### Cross-project thread: Referee app moves identity to Supabase Auth (GameGrid)

Status: **Superseded 2026-12-17 by decision 0020** (this project is the SMYLE identity provider; the referee app signs in to it directly with e-mail and password, contract v1 in `docs/referee-integration-guide.md` section 1a, web side S134; Firebase stays in the referee app only for live shares and is no identity, so the bridge options below are not pursued). Original note: owner decision 2026-12-06: complete switch, referee app uses ONLY GameGrid/Supabase Auth; Firebase Auth dropped for users. Work happens in the referee app repo and is not part of this project's releases; this repo provides S66/S75/S76.

**Inventory (read-only inspection of the referee app, facts):**

| Area | Where | Dependency on Firebase identity |
|---|---|---|
| Sign-in | `lib/services/firebase_share_gateway.dart` (`ensureSignedIn`), `lib/providers/share_provider.dart` | Firebase Auth is used ANONYMOUSLY only (`signInAnonymously`): there are no user accounts in the referee app today, only an anonymous uid created on first share. |
| Callable auth | `functions/src/index.ts` (`callerAuth`), `createShare.ts`, `stopShare.ts`, `getShareQuota.ts` | These callables throw `unauthenticated` without `request.auth.uid` and store `ownerUid`; `stopShare` checks `share.ownerUid === auth.uid`. `verifyPurchase` does NOT require auth. |
| Firestore rules | `firestore.rules` | `shares/{id}` update and `chunks` writes require `request.auth.uid == ownerUid`. Security rules validate only Firebase Auth tokens: a Supabase JWT cannot be used there. |
| Quota counters | `functions/src/share/quota.ts` (`quotaIdentity`) | Server-only `quota/{identityHash}_{window}` docs; key is SHA-256 of the root Play purchase token for paying users, else of `uid:<firebase uid>` (soft free-tier limit: reinstall resets it). Changing the uid space resets free-tier counters unless mapped. |
| Premium / receipts | `lib/services/receipt_verifier.dart`, `functions/src/verify.ts`, `subscription_device_id_manager.dart` | Bound to the Google Play purchase token and a device id + salt, not to a uid. A real account would add the option to bind entitlements to the user (new work, not a migration). |
| Remote Config | `lib/` (`firebase_remote_config`), `functions/src/share/remote_flags.ts` | Template-wide flags read by app and functions; no uid dependency (stays on Firebase unless moved). |
| Account deletion | none found | No account concept, so no deletion flow; share data expires after at most 3 h and is purged every 15 minutes. A Supabase-account app needs deletion (store policy) and a policy-page update (S67). |
| Web viewer | `web_viewer/` | Reads shares anonymously by UUID with the public Firebase config; unaffected by user identity. |

**Migration options (to be brainstormed):**

| Option | Idea | Risks |
|---|---|---|
| 1. Custom-token bridge | A Supabase edge function verifies the Supabase JWT and mints a Firebase custom token (uid = Supabase user id); the app calls `signInWithCustomToken`. Rules and callables stay unchanged. | Firebase Auth remains underneath (users never see it); a powerful service-account secret (token creator) must live in Supabase; two token lifetimes and refresh flows; existing anonymous uids and free-tier counters are orphaned; deletion must clear both systems. |
| 2. Verify Supabase JWT in functions, drop Firestore client writes | Callables become HTTPS functions verifying the Supabase JWT (JWKS); live-share writes (today direct Firestore writes guarded by rules) go through functions. | Large rewrite of the share write path and rules tests (`test_rules`), higher latency and function cost for frequent live updates, quota/rate design to redo. |
| 3. Move the share/quota backend to Supabase | Tables + RLS + edge functions (and Realtime for the viewer); `verifyPurchase` re-hosted as an edge function with the Play API credentials; Remote Config replaced. | Biggest scope: web viewer, purchase verification, TTL purge and App Check equivalents all move; two backends during transition; data not migrated (shares are ephemeral, which helps). |
| 4. Research item | Firebase Identity Platform federation with an external OIDC/JWT issuer (Supabase JWKS). | Unverified feasibility; needs research before it is a real option. |

Open for the brainstorming: whether premium entitlements should bind to the account, how anonymous users are handled, and whether anonymous sharing remains possible without sign-in.
