# HITL TODO (human-in-the-loop)

Items only the owner can do: external values, accounts, hosted-project steps. Implementation agents add lines here instead of burying them in chat.

- [ ] Set GitHub repository variables `SITE_URL` and `ENV_NAME` (`vars.SITE_URL`, `vars.ENV_NAME`); used by `.github/workflows/build-web.yml` and `build-android.yml` (S03). Until then CI builds succeed but the app shows `ConfigErrorPage`.
- [ ] Set `SITE_URL` and `ENV_NAME` in the local `.env` (see `.env.example`; `scripts/run_dev.sh` fails on missing or TODO values) (S03).
- [ ] Branch protection for `master` and `dev` (GitHub Settings -> Branches): require status checks `CI / analyze`, `CI / test`, `CI / build-web`. The old check `CI / checks` no longer exists; the first PR run must complete before GitHub offers these names (S09).
- [ ] After the first PR/push run of `CI` on GitHub confirm `analyze`, `test` and `build-web` are green and that a failing test blocks the PR; only then treat the S09 criterion "Pull requests fail when analyze or tests fail" as met (spec `2026-12-06_0940-ci-analyze-test-web-build.md`, marked Done earlier because it cannot be verified locally).
- [ ] Supply a 1024x1024 original of the VolleyRef logo and rerun `dart run flutter_launcher_icons` (S77). The 192px source (`assets/images/volleyref_logo.png`) is upscaled meanwhile.
- [ ] S80 palette source: after the referee app finishes v0.6.0 UI polishing, decide whether to re-sync the palette, backdrop and component tokens (a new spec; the source pin is `c88b4dfc`). Also confirm that "twins" means palette, backdrop and component format, not the referee navigation structure (S80 open questions).
- [ ] Push version tags deliberately (`git push origin <tag>` one at a time, never `--tags` in bulk). Push `v0.1.2-dev.N` tags only after the `release.yml` / `build-android.yml` `-dev` exclusion (S81) is on the remote; otherwise old tags may start release builds. Spec: `2026-12-07_1100-version-footer-from-git-tag.md`.
- [ ] Add the redirect URLs of `docs/auth-redirect-urls.md` to each hosted Supabase project (Authentication > URL Configuration: Site URL and `<SITE_URL>/auth/callback` for integration and prod, plus `io.gamegrid.app://auth-callback`). Then send one sign-up and one reset email per environment and check the landing (S15, verified in S53).
