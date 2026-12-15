# S127 Deno tests for Supabase functions in CI

**Status:** Done | **Release:** v0.8.0 RBAC & invitations | **ID:** S127

**Depends on:** `2026-12-06_1355-invite-edge-function-and-smtp.md`

## TLDR

The Deno tests of `supabase/functions/email-worker/` (S104) and `supabase/functions/invite-member/` (S60) run only on a developer machine; `ci.yml` runs Deno only for `netlify/edge-functions/`. Owner decision 2026-12-15: they must run in CI.

## Goal

A pull request that breaks a Supabase function test fails CI.

## Non-goals

- No live edge runtime or database in this job (see S128).
- No change of the required checks of the `protect-dev` ruleset by this spec; adding the job to the ruleset is an owner step (`hitl-todo.md`).

## Behaviour

- `.github/workflows/ci.yml`: extend the existing Deno setup (same pinned `setup-deno` and Deno version) so the condition covers `supabase/functions/**/*.ts` as well, and add a step `deno test` for `supabase/functions/` (`--no-check` is NOT used; a type check failure should fail the job). Tests must need no secrets and no network; if a test does, fix the test, not the workflow.
- Decide in the Backtrack whether the steps join the existing `test` job (the required check, so a failure blocks merges at once) or a new job (then the owner adds it to the ruleset). Recommendation: the existing job, to be required without a ruleset change.
- `agent_docs/ci-cd.md` and the root `CLAUDE.md` dev command list mention `deno test supabase/functions/`.

## Files to create / change

| Path | Action | Purpose |
|---|---|---|
| `.github/workflows/ci.yml` | change | run the function tests |
| `agent_docs/ci-cd.md`, `CLAUDE.md`, `supabase/functions/README.md` | change | docs |

## Acceptance criteria

- [ ] CI runs `deno test supabase/functions/` and it passes on the PR (shown in the PR checks).
- [ ] A deliberately failing test (shown once in the PR description, not committed) fails the job.
- [ ] No secret is used.

## Backtrack

- Decision (2026-12-15, implementation): the steps join the existing `test` job of `ci.yml`, not a new job. `CI / test` is already a required check of `protect-dev` and `protect-master`, so a failing function test blocks merges without a ruleset change. The `Setup Deno` step (same pins: `denoland/setup-deno@v2.0.5`, Deno `2.9.8`) now runs when either `netlify/edge-functions/*.ts` or `supabase/functions/**/*.ts` exists. The new `Supabase function tests` step runs `deno test supabase/functions/` with the type check on. Each test step has its own `hashFiles` guard.
- No test needed a change: `deno test supabase/functions/` passes locally (54 tests, exit 0) with no secrets and no network.
- Not done here: the YAML syntax check with a parser and `actionlint` (no parser available offline in this session); the failing-test check in the PR description is still an open step for the PR.

## Done when

- [ ] Acceptance criteria above all checked; roadmap row Done; one PR for this spec only
