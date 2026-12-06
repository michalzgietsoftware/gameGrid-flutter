# CI/CD

All workflows are in `.github/workflows/`. Third-party actions are pinned to major versions, every workflow has a `concurrency` group and least-privilege `permissions:`.

## Workflows

| File | Trigger | What |
|---|---|---|
| `ci.yml` | PR, push to dev/master | pub get, gen-l10n drift check, `dart format --set-exit-if-changed`, analyze, tests + coverage artifact, `scripts/audit_claude_md.sh`, `scripts/loc_check.sh` |
| `supabase.yml` | PR / push touching `supabase/**` | `supabase start`, `db reset` from zero, `db lint`, `supabase test db` (pgTAP in `supabase/tests/`) |
| `build-web.yml` | PR, push to master | build Flutter web (artifact); PR -> Cloudflare Pages preview, master -> production deploy |
| `build-android.yml` | tags `v*` | appbundle + apk, signed when secrets exist, uploaded to the GitHub Release |
| `release.yml` | tags `v*` | GitHub Release with notes generated from conventional commits |
| `supabase-deploy.yml` | manual, or master after CI success | `supabase db push` to production behind Environment `production` |

## Secrets and variables

Repository secrets (Settings -> Secrets and variables -> Actions):

| Name | Used by | Notes |
|---|---|---|
| `SUPABASE_URL` | build-web, build-android | public project URL baked into the build |
| `SUPABASE_ANON_KEY` | build-web, build-android | anon / publishable key (public by design) |
| `CLOUDFLARE_API_TOKEN` | build-web | token with "Cloudflare Pages: Edit" |
| `CLOUDFLARE_ACCOUNT_ID` | build-web | |
| `ANDROID_KEYSTORE_BASE64` | build-android | `base64 -w0 upload.jks`; signing skipped when absent |
| `ANDROID_KEYSTORE_PASSWORD`, `ANDROID_KEY_ALIAS`, `ANDROID_KEY_PASSWORD` | build-android | |

Environment `production` secrets (Settings -> Environments -> production):

| Name | Notes |
|---|---|
| `SUPABASE_ACCESS_TOKEN` | personal access token for the CLI |
| `SUPABASE_PROJECT_REF` | production project ref |
| `SUPABASE_DB_PASSWORD` | production database password |

Repository variables: `CLOUDFLARE_PAGES_PROJECT` (Pages project name, default `gamegrid`).

## Manual steps (cannot be done from the repo)

1. Create GitHub Environment `production`: enable Required reviewers (add the owner), restrict deployment branches to `master`.
2. Branch protection for `master` and `dev`: require PR, require status checks `CI / checks`, `Supabase / migrations` (when relevant), require linear history optional, block force pushes, require review from CODEOWNERS on `master`.
3. Add the secrets above; create the Cloudflare Pages project (Direct Upload type) named as `CLOUDFLARE_PAGES_PROJECT`.
4. Enable Dependabot alerts and Actions "Allow GitHub Actions to create and approve pull requests" only if needed.
5. Replace the CODEOWNERS placeholder `@aboshii` if the owner changes.

## Swapping the web host

`build-web.yml` is split into a `build` job (produces the `web-build` artifact) and a `deploy` job. Only the `deploy` job knows about Cloudflare. To switch to Firebase Hosting, Netlify or GitHub Pages replace the single "Deploy" step (and its secrets) with the equivalent action; the build job and artifact name stay the same.

## Release flow

1. Merge `dev` into `master` via PR (CI green).
2. Tag `vX.Y.Z` on `master` and push the tag.
3. `release.yml` creates the Release with notes; `build-android.yml` attaches binaries; web deploys from the master push.
4. Run `supabase-deploy.yml` (or let it follow CI on master) and approve in the `production` environment.
