# S127 Deno tests for Supabase functions in CI

**Status:** Draft | **Release:** v0.8.0 RBAC & invitations | **ID:** S127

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

(empty)

## Done when

- [ ] Acceptance criteria above all checked; roadmap row Done; one PR for this spec only
