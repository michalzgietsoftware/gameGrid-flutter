# docs/legacy - the old GameGrid (Astro/React) project

Snapshot taken on 2026-12-06 from `/home/zgietmt/Documents/Development/gameGrid` so that this repository is self-contained. Files are verbatim copies unless noted. The old `docs/_archive/`, `docs/refactoring/` (TanStack Query migration notes), `node_modules`, `coverage` and the three duplicate PRD drafts (`10xDevs-*`, `claude-PRD`, `gpt5-PRD`, `mvp.md`) were deliberately skipped.

**Start here:** [`behaviour-inventory.md`](behaviour-inventory.md) is the one document written for this migration (not copied): the screen-by-screen and endpoint-by-endpoint contract the Flutter app must match, derived from the code (section 9 lists bugs and surprises). When it disagrees with an old document, the inventory wins because it was derived from the code.

Legend: **Use** = still describes behaviour or intent; **Context** = background only; **Obsolete** = describes the old stack or a feature that will not be ported.

| Path | What it is | Status |
|---|---|---|
| `behaviour-inventory.md` | Routes, screens, dialogs, API endpoints, DB objects, validation and lifecycle rules, quirks, e2e coverage | **Use (authoritative)** |
| `old-project-readme.md` | Old README (stack, scripts, scope) | Context; stack parts obsolete |
| `prd/prd.md` | Main PRD of the MVP (Polish) | Use |
| `prd/mvp-consolidated-PRD.md`, `prd/mvp-consolidated-long-PRD.md` | Consolidated MVP spec (short and long) | Use |
| `prd/ui-plan.md`, `prd/ui-planning-session.md` | UI architecture and the planning conversation | Context (React/Tailwind specifics obsolete) |
| `planning/roadmapTo1.0.md` | Old roadmap (v0.1.0 - v1.0.0) | Use for Backlog origin; superseded by `specification/roadmap.md` |
| `planning/v0.4.0-rbac-monetization-plan.md` | Old RBAC + monetisation design (polymorphic `resource_objects`/`user_roles`, tiers) | Context; **RBAC design superseded** by `league_members` (v0.8.0); tier ideas remain in Backlog |
| `planning/features/v0.2.0-feature1-set-scoring.md` | Set-by-set scoring feature spec | Use (rules; already in the inventory) |
| `planning/features/v0.2.0-feature2-match-pages.md` | Match detail pages + QR | Use |
| `planning/features/v0.2.0-feature3-league-lifecycle.md` | League lifecycle (statuses, trigger, cron, flags) | Use |
| `planning/features/v0.2.0-cross-feature-tasks.md` | Cross-feature checklist for v0.2.0 | Context |
| `planning/features/v0.3.0-*.md` | Plans for password change and mobile API auth, headers say "PLANNED - NOT YET IMPLEMENTED" (password change IS implemented; mobile auth exists in code as `externalLogin`) | Password change: Use. Mobile API key auth: **Obsolete (not ported)** |
| `database/db-plan.md`, `database/sonnet4.5-db-plan.md`, `database/summary.md`, `database/future-plans.md` | Original MVP schema plans and rationale, post-MVP DB ideas | Context. The real schema is in `supabase/migrations/` (and `reference-code/sql/`); plans differ in details |
| `api/api-plan.md` | REST API plan | **Obsolete** as an API; useful for payload shapes and status codes (also in the inventory section 6) |
| `api/auth-spec.md` | Auth module spec (Supabase SSR cookies, middleware) | Context; cookie/SSR parts obsolete, flows (register, reset, callback) still describe behaviour |
| `api/mobile-auth.md`, `api/flutter-integration-guide.md` | Bearer-token / `X-API-Key` mobile integration | **Obsolete** (decision: not ported; `supabase_flutter` authenticates natively). Kept as reference for S66 contract thinking |
| `testing/test-plan.md` | Master test plan (Polish) | Context; adapt scenarios to Flutter |
| `testing/README.md`, `testing/QUICK_START.md` | Vitest/Playwright how-to | **Obsolete** (tooling) |
| `testing/api-service-layer-test-plan.md` | Unit test plan for the Node service layer | Context: lists the cases worth re-testing in Dart services/domain |
| `testing/E2E_TEARDOWN_SUMMARY.md` | How e2e data was cleaned up | Use for S48 teardown design |
| `ops/SUPABASE_CONFIGURATION.md` | Supabase dashboard settings (auth, redirect URLs, email templates) | Use (needed for S15 and S53) |
| `ops/tech-stack.md` | Old tech stack | **Obsolete** |
| `ops/supabase-config.toml`, `ops/supabase-functions-README.md` | Local Supabase config and Edge Function notes | Use (backend stays) |
| `reference-code/services/*.ts` | Old service layer (leagues, teams, matches, schedule, scheduler, standings, errors) and their unit tests | **Use as porting source** for S18-S39 (logic to port to Dart, tests give vectors) |
| `reference-code/setScoresValidator.ts`, `validators.ts`, `validators.test.ts`, `validationMessages.ts` | Validation rules (zod) | **Use as porting source** (S20, S27, S34) |
| `reference-code/qrcode.ts`, `flags.ts`, `types.ts` | QR payload generation, feature flags, DTO types | Use (S44, S08) |
| `reference-code/sql/*.sql` | The 13 migrations (copy; the live ones are in `supabase/migrations/`) | Use (read-only reference) |
| `reference-code/e2e/` | Playwright specs and page objects | Use as the source for S48 scenarios; tool-specific code obsolete |
| `reference-code/policies-astro/` | Astro source of `/policies/volleyref` (EN, PL) | Use (S46) |

## Known doc drift (why the inventory exists)
- Docs say "public leagues feature (unauthenticated access to standings)"; no such page exists in code (inventory Q-02).
- README says schedule dates are "every 7 days"; code assigns one match per week (Q-04).
- `docs/features/v0.3.0-*` are marked planned although password change and the mobile login endpoint are in the code.
- The SQL standings view and the TypeScript sort are two separate implementations of the same rules.
