# CI/CD

All workflows are in `.github/workflows/`. Third-party actions are pinned to major versions (exception: `denoland/setup-deno` is pinned to an exact tag by S68), every workflow has a `concurrency` group and least-privilege `permissions:`. Hosting is Netlify (decision `docs/decisions/0012-hosting-netlify-and-env-secrets.md`). Three environments exist: `local`, `test` (branch `test`, its own Netlify site and Supabase project) and `prod` (branch `master`), decision `docs/decisions/0021-test-environment-and-promotion-flow.md` (amends 0016). Promotion: feature -> `dev` -> `test` -> `master`. Every external value is a `TODO` until the owner provides it; deploy jobs skip with a notice while secrets are TODO or unset, so CI is green on a fresh repository.

## Workflows

| File | Trigger | What |
|---|---|---|
| `ci.yml` | PR, push to dev/test/master | three jobs: `analyze` (gen-l10n drift check, `dart format --set-exit-if-changed`, `flutter analyze`, `scripts/audit_claude_md.sh`, `scripts/check_specs.sh`, `scripts/loc_check.sh`); `test` (`flutter test --coverage`, incl. the EN/PL ARB sync test, coverage artifact); `build-web` (`flutter build web --release` with placeholder dart-defines and `APP_VERSION` from `scripts/version.sh`, checkout with `fetch-depth: 0`, no secrets). The `test` job also runs `deno test netlify/edge-functions/` (S68) and `deno test supabase/functions/` (S127: email-worker, invite-member; type check on, no secrets, no network), with `denoland/setup-deno@v2.0.5` and Deno `2.9.8`. Each Deno step is guarded by its own `hashFiles` so it is skipped while its directory holds no TypeScript file. The steps sit in the required `test` job, so no ruleset change was needed (S127 Backtrack). Status check names: `CI / analyze`, `CI / test`, `CI / build-web` |
| `branch-flow.yml` | PR (types opened, synchronize, reopened, edited) | job `branch-flow` (name `Branch flow / branch-flow`, S135, decision 0021): a PR to `master` must come from `test`, a PR to `test` from `dev`; other bases pass. Its own file so that `edited` (a changed base) re-runs it; `edited` is not in `ci.yml`. Concurrency per PR number. Check name: `Branch flow / branch-flow` |
| `supabase.yml` | PR / push to dev/test/master touching `supabase/**` | `supabase start`, `db reset` from zero, `db lint`, `supabase test db` (pgTAP in `supabase/tests/`) |
| `build-web.yml` | PR; push to test and master (production deploy on every `master` push; moving it to `vX.Y.Z` tags is planned for the next app version, roadmap Backlog, decision 0016) | build Flutter web with `APP_VERSION` (`fetch-depth: 0`) (artifact `web-build`). Values by target (decision 0021): push to `master` = production secrets and `vars.ENV_NAME`; push to `test` and every PR = `TEST_*` secrets and `vars.TEST_SITE_URL`, `ENV_NAME=integration`. Deploy with the Netlify CLI: `master` -> production site `--prod`; `test` -> test site `--prod` (message `test <sha7>`); PR -> test site preview `--alias pr-<number>` with the URL posted as a PR comment. The deploy job runs its steps with `shell: bash` (`-eo pipefail`), so a failed `netlify deploy` (for example `JSONHTTPError: Forbidden`) fails the job instead of hiding behind `| tee deploy.json`. A PR never uses the production site. Skips deploy with a notice while the chosen site id (`NETLIFY_SITE_ID` or `TEST_NETLIFY_SITE_ID`) or `NETLIFY_AUTH_TOKEN` is TODO or unset. |
| `build-android.yml` | tags `v*`, not `v*-dev*` | appbundle + apk with `APP_VERSION` (`fetch-depth: 0`), signed when keystore secrets exist (debug signing with a warning otherwise), uploaded to the GitHub Release |
| `release.yml` | tags `v*`, not `v*-dev*` | GitHub Release with notes generated from conventional commits. `-dev` tags never start it (`tags: ['v*', '!v*-dev*']`) |
| `e2e.yml` | manual (`workflow_dispatch`), PR to `dev` with path filter (`lib/**`, `e2e/**`, `supabase/**`, `pubspec*`, `web/**`) | S48 browser e2e: Flutter web build with the local defines, `supabase start -x ...` (CLI pinned to 3.2.0), `npm ci` in `e2e/`, `npx playwright install --with-deps chromium`, `scripts/run_e2e.sh`; uploads `e2e/test-results` and `e2e/playwright-report` on failure; `supabase stop --no-backup` always. Not in `ci.yml`: not a required check yet. Unverified in CI until the owner runs it (see `e2e/README.md`) |
| `supabase-deploy.yml` | manual (`workflow_dispatch` with input `target`: `test` or `production`), after a successful push CI / Supabase run on `master` (job `production`, `workflow_run`), or on every push to `test` (job `test`: code reaches `test` only through a PR from `dev` with green checks, ruleset `protect-test`) | `supabase db push --remote` and function deploy, one job per project: `production` behind Environment `production` (required reviewers), `test` behind Environment `integration` (no reviewers, branch `test`). Separate concurrency groups; the test group never cancels a running push. Skips with a notice while the job's Supabase secrets are TODO |
| `test-demo-data.yml` | manual only (`workflow_dispatch`, input `confirm` must be `test`) | loads `supabase/demo_data.sql` into the TEST project with `psql` (`postgresql-client`), password from the `TEST_DEMO_PASSWORD` secret; Environment `integration`; skips with a notice while `TEST_DB_URL` or `TEST_DEMO_PASSWORD` is TODO or unset. Never production (S135, decision 0021). |

Flutter SDK pin: `FLUTTER_VERSION` in the `env:` block of `ci.yml` (currently `3.47.9`, stable channel, used by every job through `subosito/flutter-action`; `build-web.yml` and `build-android.yml` repeat the literal `3.47.9`, bump all together). Bump it together with the local SDK (`flutter --version`) in one PR. Pub packages are cached per job (key from `pubspec.lock`).

## Secrets and variables

Local values live in `.env` (gitignored; template `.env.example`): only the four app values (`SUPABASE_URL`, `SUPABASE_ANON_KEY`, `SITE_URL`, `ENV_NAME`), all local and non-secret. Server-side secrets exist only as GitHub Secrets, never in `.env`; agents must not read `.env` at all (global rule plus `deny` rules in the owner's Claude Code settings). `scripts/run_dev.sh` reads `.env` and passes only `SUPABASE_URL`, `SUPABASE_ANON_KEY`, `SITE_URL` and `ENV_NAME` to the app with `--dart-define`; it fails with a clear message when a value is `TODO`. `AppConfig.isSupabaseConfigured` is false for empty or `TODO` values.

Repository secrets (Settings -> Secrets and variables -> Actions):

| Name | Used by | Notes |
|---|---|---|
| `SUPABASE_URL` | build-web, build-android | public project URL baked into the build |
| `SUPABASE_ANON_KEY` | build-web, build-android | anon / publishable key (public by design) |
| `vars.SITE_URL` | build-web, build-android | repository **variable** (not secret): public site URL for auth redirects (`https://gamegrid-volley.netlify.app`, set 2026-12-09); empty builds show ConfigErrorPage |
| `vars.ENV_NAME` | build-web, build-android | repository **variable**: `prod` (set 2026-12-09), used for `master` builds. Test builds use the literal `integration` in `build-web.yml` (decision 0021), not a variable. Empty builds show ConfigErrorPage |
| `NETLIFY_AUTH_TOKEN` | build-web | Netlify personal access token, shared by the production and the test site (one Netlify account) |
| `NETLIFY_SITE_ID` | build-web (master push) | site id of the production site `gamegrid-volley` (Site configuration -> Site details). Never used for a PR or a test push |
| `SUPABASE_URL` / `SUPABASE_ANON_KEY` | build-web | production project (master builds) |
| `TEST_SUPABASE_URL`, `TEST_SUPABASE_ANON_KEY` | build-web (test push, PR previews) | secrets of the test project (S135, decision 0021) |
| `TEST_NETLIFY_SITE_ID` | build-web (test push, PR previews) | site id of the test site (no Git link, deploys from Actions only) |
| `vars.TEST_SITE_URL` | build-web | repository **variable**: public URL of the test site, `https://<test-site>.netlify.app` (auth redirects, `docs/auth-redirect-urls.md`) |
| `ANDROID_KEYSTORE_BASE64` | build-android | `base64 -w0 upload.jks`; signing skipped when absent |
| `ANDROID_KEYSTORE_PASSWORD`, `ANDROID_KEY_ALIAS`, `ANDROID_KEY_PASSWORD` | build-android | |

Environment `production` secrets (Settings -> Environments -> production):

| Name | Notes |
|---|---|
| `SUPABASE_ACCESS_TOKEN` | personal access token for the CLI |
| `SUPABASE_PROJECT_REF` | production project ref |
| `SUPABASE_DB_PASSWORD` | production database password |

Environment `integration` (Settings -> Environments -> integration: no required reviewers, deployment branch `test`: the test job runs on a push to `test` or by hand from `test`). Test project values, never the production ones:

| Name | Notes |
|---|---|
| `SUPABASE_ACCESS_TOKEN` | same personal access token as production (the CLI account is shared) |
| `SUPABASE_PROJECT_REF` | test project ref |
| `SUPABASE_DB_PASSWORD` | test database password |
| `TEST_DB_URL` | session pooler connection string of the test project (used by `test-demo-data.yml`; never printed) |
| `TEST_DEMO_PASSWORD` | password of the demo accounts in the test project (never the local `devpassword123`) |

Netlify site environment variables (TODO, owner; per site, production and test): `SUPABASE_URL`, `SUPABASE_ANON_KEY` (anon key only, never the service-role key). The edge function `netlify/edge-functions/meta-injection.ts` (S68) reads them with `Deno.env.get` for bot requests to `/matches/*`, `/public/leagues/*` and `/leagues/*`; without them it passes every request through. Tests run locally and in CI with `deno test netlify/edge-functions/` and `deno test supabase/functions/` (no secrets needed).

## TODO secrets checklist

Tick each item when the value is provided (and replace the `TODO` in your local `.env` where the value is also needed locally). The order for the first production deploy is in `docs/cutover-runbook.md`.

- [ ] `SUPABASE_URL` and `SUPABASE_ANON_KEY`: the NEW hosted Supabase project (EU region, decision 0016, runbook step 2); the old project's values are obsolete. Local values come from `supabase start`. Add as repository secrets.
- [x] `SITE_URL` and `ENV_NAME`: repository variables `https://gamegrid-volley.netlify.app` and `prod` (set by the owner, 2026-12-09).
- [ ] `SUPABASE_PROJECT_REF`, `SUPABASE_ACCESS_TOKEN`, `SUPABASE_DB_PASSWORD`: add to Environment `production`
- [ ] `NETLIFY_AUTH_TOKEN` and `NETLIFY_SITE_ID`:
- [ ] `TEST_SUPABASE_URL`, `TEST_SUPABASE_ANON_KEY`, `TEST_NETLIFY_SITE_ID` (repository secrets) and `TEST_SITE_URL` (repository variable): the test project and the test Netlify site (S135 owner steps 1 to 3). Until they are set, PR previews and test deploys are skipped with a notice.
- [ ] Environment `integration`: `SUPABASE_ACCESS_TOKEN`, `SUPABASE_PROJECT_REF`, `SUPABASE_DB_PASSWORD` (test project), `TEST_DB_URL` and `TEST_DEMO_PASSWORD` (S135 owner step 4).
- [ ] `ANDROID_KEYSTORE_BASE64`, `ANDROID_KEYSTORE_PASSWORD`, `ANDROID_KEY_ALIAS`, `ANDROID_KEY_PASSWORD`: create the upload keystore (only before the first Play release).
- [ ] Netlify site env vars `SUPABASE_URL`, `SUPABASE_ANON_KEY` (anon key only; the S68 edge function falls back to the plain app without them).
- [ ] SMTP/email provider values (Backlog: provider not decided).
- [ ] Referee app deep-link scheme for Supabase redirect URLs (S76).

## Manual steps (cannot be done from the repo)

1. Create GitHub Environment `production` before the first merge to `master`: enable Required reviewers (add the owner), restrict deployment branches to `master` (runbook step 6; otherwise the first `supabase-deploy.yml` run creates it unprotected).
2. Rulesets for `master`, `test` and `dev` (`protect-master`, `protect-test`, `protect-dev`): require PR, require status checks `CI / analyze`, `CI / test`, `CI / build-web`, `Supabase / migrations` (when relevant); `Branch flow / branch-flow` on `protect-master` and `protect-test`; require linear history optional, block force pushes, require review from CODEOWNERS on `master`.
2a. Branch `test` (created from `dev` on GitHub) and the test site and project (S135 owner steps 1, 2, 5): the test Netlify site has no Git link and no builds; the test Supabase project is in an EU region with the Auth settings of the `test` row in `docs/auth-redirect-urls.md`.
2b. GitHub Environment `integration`: no required reviewers, deployment branch `test`, secrets as in the table above (S135 owner step 4). The test database is deployed on every push to `test`; a manual `supabase-deploy.yml` run with `target = test` from ref `test` stays possible. `test-demo-data.yml` is dispatched from ref `test`. GitHub offers "Run workflow" (`workflow_dispatch`) only for workflow files on the default branch (`master`), so `test-demo-data.yml` and the manual `target = test` run work only after the first release that contains S135 (`test` -> `master`); until then load the demo data from the owner's own terminal with `psql "<TEST_DB_URL>" -v ON_ERROR_STOP=1 -v demo_password='<TEST_DEMO_PASSWORD>' -f supabase/demo_data.sql`.
3. Add the secrets above (see the checklist).
4. Enable Dependabot alerts and Actions "Allow GitHub Actions to create and approve pull requests" only if needed.
5. Replace the CODEOWNERS placeholder `@aboshii` if the owner changes.

## Netlify

`build-web.yml` is split into a `build` job (produces the `web-build` artifact) and a `deploy` job. Only the `deploy` job knows about the host. Production is the existing site `https://gamegrid-volley.netlify.app` (decision 0016); it has no Git link and no build settings of its own. The test site (decision 0021, S135) is a second site with no Git link and no build settings; it receives the `test` pushes (`--prod`) and the PR previews (`pr-<number>` alias). Its URL is the repository variable `TEST_SITE_URL`. `netlify.toml` (repo root) holds the SPA redirect `/* /index.html 200`, security headers (CSP is report-only until the e2e smoke tests pass), cache headers (S163: assets are loaded from the versioned path `/b/<build id>/assets/...`, rewritten to the plain files and cached `immutable`; `/assets/*` keeps revalidation) and the `[[edge_functions]]` blocks for `meta-injection` (active since S68; static policy pages S67 are served before the SPA fallback). Previews are `https://pr-<number>--<test-site>.netlify.app`, always on the test site (never production).

## Tags and versions

- Every spec commit gets an annotated tag `vX.Y.Z-dev.N` (restart `N` after each release); the release commit gets `vX.Y.Z`. The history up to `v0.1.1` is tagged retroactively.
- `-dev` tags never trigger `release.yml` or `build-android.yml`; only `vX.Y.Z` does.
- Tags are created deliberately, one at a time. Do not push tags in bulk (`git push origin --tags` is an owner step, `hitl-todo.md`).
- `scripts/version.sh` (git describe) feeds `APP_VERSION` into every build; see `agent_docs/environment-setup.md`.

## Release flow

Promotion (decision 0021): feature branch -> PR to `dev` -> PR `dev` -> `test` -> PR `test` -> `master`. `Branch flow / branch-flow` refuses a PR to `master` from any branch but `test`, and a PR to `test` from any branch but `dev`.

1. Feature PRs go to `dev` (PR previews on the test site, test database not touched by PRs).
2. Merge `dev` into `test` via PR (CI green). The push to `test` deploys the web app to the test site (`--prod`) and, after green CI, pushes migrations and functions to the test project (`supabase-deploy.yml`, job `test`). Check the test site and the test project here. Until the S135 workflow change is on `master`, the automatic test job does not run: dispatch `supabase-deploy.yml` with `target = test` from ref `test` (Manual steps 2b). Demo data for the test project: run `test-demo-data.yml` by hand with `confirm = test` (once, or after a `db reset` of the test project).
3. Merge `test` into `master` via PR (CI green, `Branch flow / branch-flow` green).
4. Tag `vX.Y.Z` on `master` and push the tag.
5. `release.yml` creates the Release with notes; `build-android.yml` attaches binaries; web deploys from the master push. Planned (owner 2026-12-09): the next app version deploys web from the `vX.Y.Z` tag instead, so the footer version from `scripts/version.sh` names the release (roadmap Backlog "Tag-based production web deploy"; workflows unchanged for now).
6. Run `supabase-deploy.yml` with `target = production` (or let it follow CI on master) and approve in the `production` environment.

## Versioned web assets (S163)

Flutter web emits its assets under fixed names and the icon font is tree-shaken, so a cached copy from an older deploy can lack new glyphs. `web/flutter_bootstrap.js` (custom bootstrap) passes `assetBase: "b/<build id>/"` to the Flutter loader, so fonts, the asset and font manifests and images are requested from `b/<id>/assets/...`. The `build` job of `build-web.yml` writes the short commit sha into the `__BUILD_ID__` placeholder of `build/web/flutter_bootstrap.js` after `flutter build web` (production, test and PR preview alike). `netlify.toml` rewrites `/b/:build/*` to `/:splat` (status 200) and serves `/b/*` with `Cache-Control: public, max-age=31536000, immutable`; `/assets/*` keeps `max-age=0, must-revalidate` for requests on the plain path. A local build or `flutter run` keeps the placeholder and loads the plain `assets/` path. `main.dart.js`, `flutter_bootstrap.js`, `index.html` and the CanvasKit files are unchanged.
