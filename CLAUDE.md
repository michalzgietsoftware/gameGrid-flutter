# CLAUDE.md

GameGrid: league admin app for amateur volleyball leagues. Admins create leagues and teams, generate a round-robin schedule, enter results, see standings; the public sees match pages (QR code) without signing in. Planned: role-based access (league members) and referee-app integration.

This is a Flutter (mobile + web) rewrite of the frontend only. The Supabase backend (`supabase/`) is kept from the legacy Astro + React project (specs in `docs/legacy/`). Conventions follow the sibling referee app.

## Tech Stack

- Flutter / Dart (Android, iOS, web)
- Backend: Supabase (Postgres + RLS, Auth, Edge Functions) via `supabase_flutter`
- Routing: `go_router`
- State: `ChangeNotifier` + `ValueNotifier` (no Riverpod/Bloc)
- l10n: Flutter official l10n (ARB), English + Polish
- Tests: `flutter_test`, `mocktail`; pgTAP for the database

## Dev Commands

```bash
flutter pub get
scripts/run_dev.sh [-d chrome]                # flutter run with SUPABASE_URL/SUPABASE_ANON_KEY from .env (fails if TODO)
flutter run --dart-define-from-file=config/env.local.json   # all four defines (copy config/env.example.json)
flutter test                                  # all tests (add --coverage for lcov)
deno test netlify/edge-functions/             # edge function tests (S68 link-preview meta, Deno 2.x; no secrets needed)
deno test supabase/functions/                 # Supabase function tests (S127: email-worker, invite-member; S134: delete-account; S144: admin-account; no secrets, no network; CI runs them too)
flutter analyze                               # lint
dart format .                                 # format (CI: --set-exit-if-changed)
flutter gen-l10n                              # regenerate lib/l10n/generated (commit it)
supabase start                                # local backend (Docker)
mise run db-start && mise run run-local -- -d chrome   # local backend, then the app against it (ENV_NAME=local, no keys copied)
mise run test-db                             # DB integration tests (tag integration, integration_test_db/) against the RUNNING local stack; never hosted
scripts/run_db_tests.sh                       # same as test-db; refuses non-local URLs, purges only s49-*@example.test users on exit
mise run e2e                                 # browser e2e (S48, e2e/): Playwright against the Flutter web build and the RUNNING local stack; purges only e2e-*@example.test data
mise run check-invite-flow                    # live invitation flow (S128) against the RUNNING local stack: serves invite-member + email-worker, s128-* test data purged on exit
scripts/check_invite_flow.sh                  # same as check-invite-flow; refuses non-local URLs, never prints keys or the token
scripts/run_e2e.sh                            # same as e2e; builds build/web with E2E=true, refuses non-local URLs, purges e2e-* users on exit
scripts/e2e_test_users.sh confirm|purge       # restricted to e2e-*@example.test (S48); called by e2e/helpers
scripts/run_local.sh [-d chrome]              # same as run-local without mise (needs supabase start)
mise run run-referee -- -d <device>          # VolleyRef referee app ($REFEREE_APP_DIR, default ../refereeApp) against the local stack (S85)
scripts/run_referee_local.sh [flutter args]   # same as run-referee without mise (starts the local stack if down)
mise run db-demo                              # DEV ONLY: demo users and leagues (supabase/demo_data.sql) into the running local stack
mise run db-reset-demo                        # DEV ONLY: supabase db reset, then db-demo
scripts/demo_data.sh                          # what db-demo runs (docker exec psql; needs the local stack up)
supabase db reset                             # re-apply all migrations from zero
supabase test db                              # pgTAP tests in supabase/tests/
supabase db push                              # production only, via the supabase-deploy workflow
scripts/audit_claude_md.sh                    # CLAUDE.md vs file tree
scripts/loc_check.sh                          # file size gate
scripts/check_specs.sh                        # specs vs roadmap, dependency graph and links
scripts/check_parity.sh                      # parity checklist vs the legacy inventory: every id once, status values, test paths exist (S50)
scripts/data_sanity.sql                      # READ-ONLY counts (psql -At -F '|' -f; S50); the production before/after use was dropped on 2026-12-09 (decision 0016)
scripts/check_policy_pages.sh                 # static policy pages (web/policies): structure and EN/PL parity (S67, decision 0017)
scripts/version.sh                            # app version from git describe (APP_VERSION define; prints unknown without git)
```

## Project Structure

```
lib/
  controllers/   # ChangeNotifier controllers: all screen logic
  models/        # plain data classes (fromJson / toJson)
  pages/         # thin screens (views)
  router/        # go_router route table (URL contract), 404 handling
  components/    # shared presentation widgets
  design/        # tokens (colours, spacing, radii, layout) and light/dark themes
  services/      # Supabase access wrappers (only place that imports supabase_flutter)
  domain/        # pure Dart rules: standings, schedule, set validation
  l10n/          # app_en.arb, app_pl.arb (+ generated/)
supabase/        # migrations, config.toml, edge functions, pgTAP tests
netlify/edge-functions/  # Netlify edge function meta-injection.ts (S68, the only top-level file: Netlify treats every top-level .ts as an edge function)
  lib/           # S68 helpers, no default export, no index.ts: meta_builder.ts (pure functions), meta_builder.test.ts (Deno tests)
test/            # mirrors lib/
e2e/             # browser e2e tests (S48): Playwright specs against the Flutter web build and the local stack; own package.json (exact pin, no browser download); see e2e/README.md; CI: .github/workflows/e2e.yml (workflow_dispatch and PRs to dev, not part of ci.yml)
integration_test_db/  # DB integration tests (S49, tag integration): RLS matrix, standings parity and playoff ranking parity (S157) against the local stack; run only by scripts/run_db_tests.sh, outside plain flutter test
specification/   # specs, roadmap.md
docs/legacy/     # specs copied from the legacy project (read-only history)
agent_docs/      # task-specific guides
scripts/         # audit_claude_md.sh, loc_check.sh, check_specs.sh, check_parity.sh, data_sanity.sql, check_policy_pages.sh, check_invite_flow.sh (S128), run_dev.sh, run_local.sh, run_referee_local.sh, demo_data.sh, version.sh, run_db_tests.sh, db_test_users.sh, run_e2e.sh, e2e_test_users.sh
assets/          # images (VolleyRef logo); registered in pubspec by spec S73
config/          # env.example.json (committed); env.*.json (git-ignored) for --dart-define-from-file
netlify.toml     # web hosting config (Netlify): policy rewrites, /referee/* link fallback, SPA redirect, headers, edge functions (S68)
web/flutter_bootstrap.js  # S163 custom Flutter bootstrap: assetBase b/<build id>/ from the __BUILD_ID__ placeholder (written by build-web.yml; kept = plain assets/ path)
web/policies/    # static policy pages (S67): volleyref/ (EN) and volleyref/pl/ (PL) index.html; gamegrid/ (EN) and gamegrid/pl/ (PL) index.html (S101, draft banner until the owner approves the text); policy.css; plain HTML, no JavaScript
web/referee/       # S86 referee link fallback: index.html (EN + PL, plain HTML) and referee.js (reads the #t= fragment in the browser only)
web/.well-known/  # S86 App Link / Universal Link association: assetlinks.json, apple-app-site-association (TODO values, hitl-todo.md)
dart_test.yaml  # test tags: `integration` (integration_test_db/, excluded from plain flutter test)
docs/decisions/  # one short record per owner decision (index: README.md)
docs/parity-checklist.md  # S50: every legacy inventory id (docs/legacy/behaviour-inventory.md) with spec, test file, status and notes; checked by scripts/check_parity.sh
docs/cutover-signoff.md   # S50/S53: owner sign-off template (v0.7.0 exit criteria, owner gates, first deploy results)
docs/auth-redirect-urls.md  # redirect URLs for the hosted Supabase Auth allow-list (S15, S53)
docs/cutover-runbook.md  # S53: first production deploy (existing Netlify site, hosted DB recreated from zero, decision 0016); OWNER-ONLY steps are marked
docs/referee-integration-guide.md  # S85 overview and checklist for the referee app developer: flow, owner decisions Q-S85-1..3, test plan, open points (the contract below wins)
docs/referee-app-contract.md  # S86 contract for the VolleyRef referee app (QR v2, RPCs, errors, lock); the SQL wins
docs/rbac.md  # S54 DRAFT: league roles (owner, admin, viewer) and the permission matrix, finalised by S55/S56
```

## Architecture

MVC: controllers hold all logic, views are thin. Dependencies are injected through constructors (no globals, no `GlobalKey`). Supabase is reached ONLY through `lib/services/` behind abstract interfaces, so controllers are unit-tested with fakes. Pure rules live in `lib/domain/`. Layering: pages -> controllers -> services / domain -> models. Details: `agent_docs/architecture.md`.

## Key Notes

- RLS is the security boundary. Never trust the client: hiding a button is not authorization. Every table has RLS and a pgTAP test.
- Secrets live only in GitHub Secrets. The local `.env` holds only the four non-secret app values; never put tokens, passwords or keystores in it, and never read `.env` or any git-ignored file (also enforced by `deny` rules in the owner's Claude Code settings).
- Never use the service-role key in the app. Only the anon (publishable) key is shipped.
- Never edit an applied migration; add a new timestamped one.
- No hardcoded user-facing strings: use l10n keys in BOTH ARB files, then `flutter gen-l10n`.
- Comments and docs in English.
- Soft limit ~400 LOC per Dart file; CI warns at 500, fails at 1000.

## Workflow Rules

- Before any non-trivial work (several files, schema/RLS change, l10n, new screen) write a spec in `specification/` first; register it in `specification/roadmap.md`.
- One small PR per spec step; link the spec in the PR. Tests and l10n ship with the change.
- Conventional Commits (`feat:`, `fix:`, `chore:`, `docs:`, `test:`, `refactor:`, `ci:`); scope optional.
- **Backtrack rule:** if implementation deviates from a spec (different signature, extra file, changed criterion, skipped item), record it in that spec under `## Backtrack` in the same commit.
- **Implementing a spec or task:** run the global `implement-task` skill, extended by the project skill `.claude/skills/implement`. `implement-task` drives the work: generator, verifier, four cold reviews, models, and the record in `.ai/.tasks/<change-id>/` through `task-record` (the Herdr control panel shows its progress). `implement` adds the project rules, which go into the task's rules ledger and the briefs: its preconditions (spec resolved through `specification/roadmap.md`, spec status, `deps:`, branch off `dev`), the generator constraints and checks, the verifier checklist, and its Finish steps (`## Backtrack`, spec `Status` and roadmap row, `scripts/check_specs.sh`, one commit per spec with its `-dev.N` tag, `hitl-todo.md`, report in Polish). Where the two disagree on the process itself (models, iteration loop, "no journal or plan file"), `implement-task` wins.
- Branches: `dev` is the integration branch, `test` is the test environment, `master` holds releases (decision 0021). **Never commit or push directly to `dev`, `test` or `master`** (GitHub rulesets `protect-dev`, `protect-test` and `protect-master` require green `analyze`, `test`, `build-web` and `Branch flow / branch-flow`, so a direct push is rejected). Promotion flow: feature branch -> PR to `dev` -> PR `dev` -> `test` -> PR `test` -> `master`. `master` receives PRs only from `test`, and `test` only from `dev` (`Branch flow / branch-flow` checks the head branch). All work, including docs, specs and `hitl-todo.md` edits, goes on a branch off `dev` named `feat/<topic>`, `fix/<topic>`, `docs/<topic>`, `chore/<topic>` or `tests/<topic>` (plural: git cannot hold a `test/...` branch next to the `test` branch) and reaches `dev` only through a PR; the owner merges. Tags `vX.Y.Z` on `master` trigger release builds.
- **Tagging:** every spec commit gets an annotated tag `vX.Y.Z-dev.N` (numbering restarts after each release); the release commit gets the plain `vX.Y.Z`. `-dev` tags never trigger `release.yml` or `build-android.yml`. Do not push tags in bulk (owner TODO in `hitl-todo.md`). The version shown in the app footer comes from `git describe` (`scripts/version.sh`, S81).
- **Docs rule:** any change that adds, removes or renames files in a folder MUST update that folder's `CLAUDE.md` in the same change. Run `scripts/audit_claude_md.sh` (or the `claude-md-audit` skill) before opening a PR.
- Before a PR: `dart format .`, `flutter analyze`, `flutter test`, both ARB files, audit script.

## Agent Docs

- `agent_docs/architecture.md` - MVC, DI, error handling, data flow
- `agent_docs/supabase-rls-rbac.md` - RLS model, planned `league_members` roles, `has_league_role`
- `agent_docs/auth-and-email.md` - Supabase Auth, custom SMTP, SPF/DKIM/DMARC, invitations
- `agent_docs/ci-cd.md` - workflows, Netlify hosting, TODO secrets checklist, branch protection
- `agent_docs/localization.md` - ARB conventions, gen-l10n, drift check
- `agent_docs/error-codes.md` - backend error codes (Postgres, PostgREST, Auth) and their `AppError` mapping
- `agent_docs/environment-setup.md` - dart-define values (SUPABASE_URL, SUPABASE_ANON_KEY, SITE_URL, ENV_NAME, APP_VERSION), config/ files
- `agent_docs/referee-app-handoff.md` - VolleyRef hand-off: local run of both apps (`run-referee`), claim flow test with demo data (links `docs/referee-app-contract.md`, S85)
- `lib/controllers/CLAUDE.md`, `lib/services/CLAUDE.md`, `lib/domain/CLAUDE.md`, `lib/pages/CLAUDE.md`, `lib/router/CLAUDE.md`, `lib/components/CLAUDE.md`, `lib/design/CLAUDE.md`, `lib/l10n/CLAUDE.md` - micro maps per folder
- `supabase/CLAUDE.md` - migration and RLS rules
- `test/CLAUDE.md` - test layout and fakes
- Skill `.claude/skills/claude-md-audit/SKILL.md` - audits all CLAUDE.md files
- Skill `.claude/skills/implement/SKILL.md` - project rules for implementing specs by id; extends the global `implement-task` skill (see Workflow Rules)
- `hitl-todo.md` - owner-only TODOs (external values, CI variables, hosted-project steps)
