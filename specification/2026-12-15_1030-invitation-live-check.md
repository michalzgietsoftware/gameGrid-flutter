# S128 Live check of the invitation flow

**Status:** Done | **Release:** v0.8.0 RBAC & invitations | **ID:** S128

**Depends on:** `2026-12-06_1355-invite-edge-function-and-smtp.md`

## TLDR

S60 was tested with fakes and pgTAP only; nothing ran the real `invite-member` function against the real local stack. In this CLI version `supabase start` does not start the edge runtime (`docs/smtp-setup.md` documents `supabase functions serve`). This spec adds a repeatable local check and an owner-only production check.

## Goal

One command proves: create an invitation through the real function, see the mail in the local mail catcher, accept it as the invited user.

## Non-goals

- No change to the function itself (findings go to Backtrack, fixes to their own spec).
- No automated production check from CI. The production check is a documented owner procedure.

## Behaviour

- `scripts/check_invite_flow.sh` (refuses non-local URLs like `scripts/run_db_tests.sh`; never reads `.env` or other git-ignored files; local test users `s128-*@example.test`, purged on exit):
  1. checks the local stack is up;
  2. starts `supabase functions serve invite-member email-worker` with a scratch env file in the scratchpad or `mktemp` directory made from the committed dev values (`config.toml` `[edge_runtime.secrets]`);
  3. creates an owner and an invitee through local Auth, a league for the owner;
  4. POSTs to `invite-member` with the owner's JWT and asserts 200, then 409 on the repeat, 403 for a user who is not owner/admin, 401 without a JWT;
  5. waits for the worker (or calls it with the dev secret) and finds the message in Mailpit (`http://127.0.0.1:54324`) with the `/invitations/<token>` link; the token is read only from the mail, never printed;
  6. signs in as the invitee, calls `accept_league_invitation` with that token and asserts membership;
  7. stops the function server and removes the test users.
  Wire it as `mise run check-invite-flow`. Not part of plain `flutter test` and not part of CI.
- Document why the edge runtime is not started by `supabase start` here (find the real cause in the CLI docs or config; if it is a flag or a config setting, fix it, if it is the CLI version, record that) in `docs/smtp-setup.md`.
- Owner-only production procedure in `docs/cutover-runbook.md` (marked OWNER-ONLY): after the first deploy, set the function secrets, send one invitation from a real owner account to a mailbox the owner controls, check the mail arrives from the verified sender domain, open the link, accept; check `email_outbox` shows `sent` and an empty payload. Also add the item to `hitl-todo.md`.

## Files to create / change

| Path | Action | Purpose |
|---|---|---|
| `scripts/check_invite_flow.sh` | create | the local check |
| `mise.toml` | change | task `check-invite-flow` |
| `docs/smtp-setup.md`, `docs/cutover-runbook.md`, `hitl-todo.md`, `CLAUDE.md`, `scripts` map | change | docs and owner steps |

## Acceptance criteria

- [x] The script passes against the local stack and leaves no data behind (asserted by a count before and after). Two runs on 2026-12-15, exit 0, counts equal (4|4|4|4|0|0|0 before and after).
- [x] The script fails clearly when a step fails, with the real exit code. Checked with a copy that injects a failure at step 11: `FAIL: ...`, exit 1, no test user, league or function server left.
- [x] No token or key is printed. The token is read from the mail body into a variable, and the script output was checked by hand (no key, token or password in it).
- [x] The production procedure is in the runbook (step 13a) and `hitl-todo.md` (S128 item).

## Backtrack

- 2026-12-15 (implementation): `invite-member` is served with the gateway JWT check on (no `--no-verify-jwt`), as in production (no `verify_jwt` override for it in `config.toml`). The 401 case is therefore answered by the gateway; the function's own 401 is covered by its Deno tests. `email-worker` runs without a JWT, as its config says.
- 2026-12-15 (implementation): the worker is called directly with the dev secret after the mail is queued, not by waiting for the cron tick. The cron path is not exercised by the check (it is covered by the SQL tests and the runbook).
- 2026-12-15 (implementation): test users are created with the Auth admin API (service role key read from `supabase status`, never printed) with `email_confirm`, instead of sign-up plus a confirmation step. Two checks were added that the spec did not list: the outbox row is `sent` with an empty payload, and a second accept with the same token returns `already_accepted`.
- 2026-12-15 (investigation, finding in `docs/smtp-setup.md` section 5b): `supabase start` (CLI 3.2.0) does not start the edge runtime although `config.toml` has `[edge_runtime] enabled = true`. No flag or config setting found that fixes it (`--experimental` and `--debug` did not change it); the cause is NOT confirmed. `config.toml` is unchanged. A newer CLI (3.6.0) was not tested.

## Done when

- [x] Acceptance criteria above all checked; roadmap row Done
- [ ] One PR for this spec only (not yet opened: the change is committed by the owner's flow, not by this run)
