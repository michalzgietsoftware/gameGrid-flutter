# HITL TODO (human-in-the-loop)

Items only the owner can do: external values, accounts, hosted-project steps. Implementation agents add lines here instead of burying them in chat.

- [ ] Set GitHub repository variables `SITE_URL` and `ENV_NAME` (`vars.SITE_URL`, `vars.ENV_NAME`); used by `.github/workflows/build-web.yml` and `build-android.yml` (S03). Until then CI builds succeed but the app shows `ConfigErrorPage`.
- [ ] Set `SITE_URL` and `ENV_NAME` in the local `.env` (see `.env.example`; `scripts/run_dev.sh` fails on missing or TODO values) (S03).
