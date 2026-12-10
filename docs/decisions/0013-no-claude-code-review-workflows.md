# 0013 No Claude code-review workflows in CI

**Date:** 2026-12-07 | **Decided by:** owner | **Specs:** S09

## Decision

The Claude code-review workflows from the legacy repository are not kept. CI is the workflow from S09 only (analyze, test, ARB check, web build). No Claude-driven review workflow is added to `.github/workflows/`.

## Reasoning

Owner choice. The reasoning was not recorded.

## Consequences

The open question in S09 is closed. Nothing in `.github/workflows/` changes, because the legacy review workflows were never copied into this repository.
