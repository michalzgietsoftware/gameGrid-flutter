# 0012 Hosting on Netlify; external values as TODO in .env

**Date:** 2026-12-06 | **Decided by:** owner | **Specs:** CI, S09, S53, S68

## Decision

Web hosting is Netlify (the earlier hosting plan was dropped). CI builds Flutter Web and deploys with the Netlify CLI; previews use `--alias pr-<number>`. Every external value is a `TODO` in `.env` until the owner provides it; deploy workflows skip with a notice while secrets are unset, so CI is green without secrets.

## Reasoning

Netlify supports edge functions (0001) on the same host. TODO placeholders make missing configuration explicit and fail fast in `scripts/run_dev.sh`.

## Consequences

See `agent_docs/ci-cd.md` (TODO secrets checklist) and `netlify.toml`.
