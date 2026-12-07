# HITL TODO (human-in-the-loop)

Items only the owner can do: external values, accounts, hosted-project steps. Implementation agents add lines here instead of burying them in chat.

- [ ] Set GitHub repository variables `SITE_URL` and `ENV_NAME` (`vars.SITE_URL`, `vars.ENV_NAME`); used by `.github/workflows/build-web.yml` and `build-android.yml` (S03). Until then CI builds succeed but the app shows `ConfigErrorPage`.
- [ ] Set `SITE_URL` and `ENV_NAME` in the local `.env` (see `.env.example`; `scripts/run_dev.sh` fails on missing or TODO values) (S03).
- [ ] Branch protection for `master` and `dev` (GitHub Settings -> Branches): require status checks `CI / analyze`, `CI / test`, `CI / build-web`. The old check `CI / checks` no longer exists; the first PR run must complete before GitHub offers these names (S09).
- [ ] Decide whether to keep the old Claude code-review workflows from the legacy repo (spec S09 open question). None are in `.github/workflows/` today, so nothing was changed or added for them (S09).
- [ ] After the first PR/push run of `CI` on GitHub confirm `analyze`, `test` and `build-web` are green and that a failing test blocks the PR; only then treat the S09 criterion "Pull requests fail when analyze or tests fail" as met (spec `2026-12-06_0940-ci-analyze-test-web-build.md`, marked Done earlier because it cannot be verified locally).
- [ ] Decide whether the VolleyRef logo (`assets/images/volleyref_logo.png`) should also become the launcher icon and web favicon (`web/icons/`, `android/`, `ios/`). Generation is out of scope for S73; a later spec would reuse the same file (spec `2026-12-06_0900a-app-branding-and-default-team-logo.md`).
