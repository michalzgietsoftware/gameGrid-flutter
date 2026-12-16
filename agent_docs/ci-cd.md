# CI/CD

All workflows are in `.github/workflows/`. Third-party actions are pinned to major versions (exception: `denoland/setup-deno` is pinned to an exact tag by S68), every workflow has a `concurrency` group and least-privilege `permissions:`. Hosting is Netlify (decision `docs/decisions/0012-hosting-netlify-and-env-secrets.md`). Every external value is a `TODO` until the owner provides it; deploy jobs skip with a notice while secrets are TODO or unset, so CI is green on a fresh repository.

## Workflows

| File | Trigger | What |
|---|---|---|
| `ci.yml` | PR, push to dev/master | three jobs: `analyze` (gen-l10n drift check, `dart format --set-exit-if-changed`, `flutter analyze`, `scripts/audit_claude_md.sh`, `scripts/check_specs.sh`, `scripts/loc_check.sh`); `test` (`flutter test --coverage`, incl. the EN/PL ARB sync test, coverage artifact); `build-web` (`flutter build web --release` with placeholder dart-defines and `APP_VERSION` from `scripts/version.sh`, checkout with `fetch-depth: 0`, no secrets). The `test` job also runs `deno test netlify/edge-functions/` (S68) and `deno test supabase/functions/` (S127: email-worker, invite-member; type check on, no secrets, no network), with `denoland/setup-deno@v2.0.5` and Deno `2.9.8`. Each Deno step is guarded by its own `hashFiles` so it is skipped while its directory holds no TypeScript file. The steps sit in the required `test` job, so no ruleset change was needed (S127 Backtrack). Status check names: `CI / analyze`, `CI / test`, `CI / build-web` |
| `supabase.yml` | PR / push touching `supabase/**` | `supabase start`, `db reset` from zero, `db lint`, `supabase test db` (pgTAP in `supabase/tests/`) |
| `build-web.yml` | PR, push to master (production deploy on every `master` push; moving it to `vX.Y.Z` tags is planned for the next app version, roadmap Backlog, decision 0016) | build Flutter web with `APP_VERSION` (`fetch-depth: 0`) (artifact `web-build`); deploy with the Netlify CLI: master -> `--prod`, PR -> preview with `--alias pr-<number>` and the URL posted as a PR comment. Skips deploy with a notice while `NETLIFY_*` secrets are TODO. |
| `build-android.yml` | tags `v*`, not `v*-dev*` | appbundle + apk with `APP_VERSION` (`fetch-depth: 0`), signed when keystore secrets exist (debug signing with a warning otherwise), uploaded to the GitHub Release |
| `release.yml` | tags `v*`, not `v*-dev*` | GitHub Release with notes generated from conventional commits. `-dev` tags never start it (`tags: ['v*', '!v*-dev*']`) |
| `e2e.yml` | manual (`workflow_dispatch`), PR to `dev` with path filter (`lib/**`, `e2e/**`, `supabase/**`, `pubspec*`, `web/**`) | S48 browser e2e: Flutter web build with the local defines, `supabase start -x ...` (CLI pinned to 3.2.0), `npm ci` in `e2e/`, `npx playwright install --with-deps chromium`, `scripts/run_e2e.sh`; uploads `e2e/test-results` and `e2e/playwright-report` on failure; `supabase stop --no-backup` always. Not in `ci.yml`: not a required check yet. Unverified in CI until the owner runs it (see `e2e/README.md`) |
| `supabase-deploy.yml` | manual, or master after CI success | `supabase db push --remote` and function deploy to production behind Environment `production`; skips with a notice while the Supabase secrets are TODO |

Flutter SDK pin: `FLUTTER_VERSION` in the `env:` block of `ci.yml` (currently `3.47.9`, stable channel, used by every job through `subosito/flutter-action`; `build-web.yml` and `build-android.yml` repeat the literal `3.47.9`, bump all together). Bump it together with the local SDK (`flutter --version`) in one PR. Pub packages are cached per job (key from `pubspec.lock`).

## Secrets and variables

Local values live in `.env` (gitignored; template `.env.example`): only the four app values (`SUPABASE_URL`, `SUPABASE_ANON_KEY`, `SITE_URL`, `ENV_NAME`), all local and non-secret. Server-side secrets exist only as GitHub Secrets, never in `.env`; agents must not read `.env` at all (global rule plus `deny` rules in the owner's Claude Code settings). `scripts/run_dev.sh` reads `.env` and passes only `SUPABASE_URL`, `SUPABASE_ANON_KEY`, `SITE_URL` and `ENV_NAME` to the app with `--dart-define`; it fails with a clear message when a value is `TODO`. `AppConfig.isSupabaseConfigured` is false for empty or `TODO` values.

Repository secrets (Settings -> Secrets and variables -> Actions):

| Name | Used by | Notes |
|---|---|---|
| `SUPABASE_URL` | build-web, build-android | public project URL baked into the build |
| `SUPABASE_ANON_KEY` | build-web, build-android | anon / publishable key (public by design) |
| `vars.SITE_URL` | build-web, build-android | repository **variable** (not secret): public site URL for auth redirects (`https://gamegrid-volley.netlify.app`, set 2026-12-09); empty builds show ConfigErrorPage |
| `vars.ENV_NAME` | build-web, build-android | repository **variable**: `prod` (set 2026-12-09). The app also accepts `local` and `integration`, but only `prod` and `local` environments exist (decision 0016); empty builds show ConfigErrorPage |
| `NETLIFY_AUTH_TOKEN` | build-web | Netlify personal access token |
| `NETLIFY_SITE_ID` | build-web | site id of the existing site `gamegrid-volley` (Site configuration -> Site details) |
| `ANDROID_KEYSTORE_BASE64` | build-android | `base64 -w0 upload.jks`; signing skipped when absent |
| `ANDROID_KEYSTORE_PASSWORD`, `ANDROID_KEY_ALIAS`, `ANDROID_KEY_PASSWORD` | build-android | |

Environment `production` secrets (Settings -> Environments -> production):

| Name | Notes |
|---|---|
| `SUPABASE_ACCESS_TOKEN` | personal access token for the CLI |
| `SUPABASE_PROJECT_REF` | production project ref |
| `SUPABASE_DB_PASSWORD` | production database password |

Netlify site environment variables (TODO, owner): `SUPABASE_URL`, `SUPABASE_ANON_KEY` (anon key only, never the service-role key). The edge function `netlify/edge-functions/meta-injection.ts` (S68) reads them with `Deno.env.get` for bot requests to `/matches/*`, `/public/leagues/*` and `/leagues/*`; without them it passes every request through. Tests run locally and in CI with `deno test netlify/edge-functions/` and `deno test supabase/functions/` (no secrets needed).

## TODO secrets checklist

Tick each item when the value is provided (and replace the `TODO` in your local `.env` where the value is also needed locally). The order for the first production deploy is in `docs/cutover-runbook.md`.

- [ ] `SUPABASE_URL` and `SUPABASE_ANON_KEY`: the NEW hosted Supabase project (EU region, decision 0016, runbook step 2); the old project's values are obsolete. Local values come from `supabase start`. Add as repository secrets.
- [x] `SITE_URL` and `ENV_NAME`: repository variables `https://gamegrid-volley.netlify.app` and `prod` (set by the owner, 2026-12-09).
- [ ] `SUPABASE_PROJECT_REF`, `SUPABASE_ACCESS_TOKEN`, `SUPABASE_DB_PASSWORD`: add to Environment `production` (ref and password of the NEW project).
- [ ] `NETLIFY_AUTH_TOKEN` and `NETLIFY_SITE_ID`: the existing Netlify site `gamegrid-volley` (the old Astro site). Unlink its Git repository and stop its builds so the Astro build cannot overwrite the Flutter deploy, delete its old environment variables (runbook step 7), then add both as repository secrets. Deploys come from Actions only.
- [ ] `ANDROID_KEYSTORE_BASE64`, `ANDROID_KEYSTORE_PASSWORD`, `ANDROID_KEY_ALIAS`, `ANDROID_KEY_PASSWORD`: create the upload keystore (only before the first Play release).
- [ ] Netlify site env vars `SUPABASE_URL`, `SUPABASE_ANON_KEY` (anon key only; the S68 edge function falls back to the plain app without them).
- [ ] SMTP/email provider values (Backlog: provider not decided).
- [ ] Referee app deep-link scheme for Supabase redirect URLs (S76).

## Manual steps (cannot be done from the repo)

1. Create GitHub Environment `production` before the first merge to `master`: enable Required reviewers (add the owner), restrict deployment branches to `master` (runbook step 6; otherwise the first `supabase-deploy.yml` run creates it unprotected).
2. Branch protection for `master` and `dev`: require PR, require status checks `CI / analyze`, `CI / test`, `CI / build-web`, `Supabase / migrations` (when relevant), require linear history optional, block force pushes, require review from CODEOWNERS on `master`.
3. Add the secrets above (see the checklist).
4. Enable Dependabot alerts and Actions "Allow GitHub Actions to create and approve pull requests" only if needed.
5. Replace the CODEOWNERS placeholder `@aboshii` if the owner changes.

## Netlify

`build-web.yml` is split into a `build` job (produces the `web-build` artifact) and a `deploy` job. Only the `deploy` job knows about the host. Production is the existing site `https://gamegrid-volley.netlify.app` (decision 0016); it has no Git link and no build settings of its own. `netlify.toml` (repo root) holds the SPA redirect `/* /index.html 200`, security headers (CSP is report-only until the e2e smoke tests pass), cache headers and the `[[edge_functions]]` blocks for `meta-injection` (active since S68; static policy pages S67 are served before the SPA fallback). Previews are `https://pr-<number>--<site>.netlify.app`.

## Tags and versions

- Every spec commit gets an annotated tag `vX.Y.Z-dev.N` (restart `N` after each release); the release commit gets `vX.Y.Z`. The history up to `v0.1.1` is tagged retroactively.
- `-dev` tags never trigger `release.yml` or `build-android.yml`; only `vX.Y.Z` does.
- Tags are created deliberately, one at a time. Do not push tags in bulk (`git push origin --tags` is an owner step, `hitl-todo.md`).
- `scripts/version.sh` (git describe) feeds `APP_VERSION` into every build; see `agent_docs/environment-setup.md`.

## Release flow

1. Merge `dev` into `master` via PR (CI green).
2. Tag `vX.Y.Z` on `master` and push the tag.
3. `release.yml` creates the Release with notes; `build-android.yml` attaches binaries; web deploys from the master push. Planned (owner 2026-12-09): the next app version deploys web from the `vX.Y.Z` tag instead, so the footer version from `scripts/version.sh` names the release (roadmap Backlog "Tag-based production web deploy"; workflows unchanged for now).
4. Run `supabase-deploy.yml` (or let it follow CI on master) and approve in the `production` environment.
