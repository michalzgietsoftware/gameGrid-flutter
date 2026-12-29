# Referee app hand-off (VolleyRef, local run and claim test)

**For:** the developer of the VolleyRef referee app (`refereeApp` repository). **Specs:** S86 (owns the contract and the referee-side work), S85 (this local run tooling).

## Read first

- The overview and checklist for the referee app work: [`docs/referee-integration-guide.md`](../docs/referee-integration-guide.md) (flow, decisions of 2026-12-15, test plan, open points).
- The contract: [`docs/referee-app-contract.md`](../docs/referee-app-contract.md). It defines the referee QR (payload v2), the RPCs, the live row, the lock, the error texts and the versioning rules. This page does not repeat it.
- The shared test vectors: `test/contract/referee_link_v2_vectors.json` (GameGrid). The referee repository keeps a copy of the same file; the `invalidTokens` list must be rejected by your parser.
- Decision record for the payload: `docs/decisions/0015-referee-qr-v2-link-and-claim-token.md`.

## Run both apps against the local stack

Prerequisites: Docker, the Supabase CLI, Flutter, and `jq` (only for the curl steps below). The referee repository must be next to GameGrid (`../refereeApp`) or named by `REFEREE_APP_DIR` (put it in `.env`; mise loads that file).

1. Start the backend and load the demo accounts (DEV ONLY):

   ```bash
   mise run db-start
   mise run db-demo          # or mise run db-reset-demo for a clean database
   ```

2. Run GameGrid on the web, port 3000 (sign-in redirects need that port, see `agent_docs/environment-setup.md`):

   ```bash
   mise run run-local -- -d chrome
   ```

3. Run the referee app against the same stack. Extra arguments go to `flutter run`:

   ```bash
   mise run run-referee -- -d <device id>     # for example an emulator id from `flutter devices`
   ```

   `scripts/run_referee_local.sh` reads the API URL and the anon key from `supabase status`, writes them to a temporary JSON file (mode 600, removed on exit) and starts `flutter run --dart-define-from-file` inside the referee repository. It passes `SUPABASE_URL`, `SUPABASE_ANON_KEY`, `SITE_URL` (`http://127.0.0.1:3000`) and `ENV_NAME=local`. It never reads the service-role key and never prints a key. On Android it runs `adb reverse` for the API port and the web port, so `127.0.0.1` works from the device.

   Until VolleyRef reads these defines (S86 phase B), the app receives them and does not use them yet.

## Test the claim flow with demo data

`SITE_URL` is `127.0.0.1`. A phone cannot open the link in a QR code that points there, and the App Link and the fallback page (`web/referee/index.html`) are served by Netlify only. So the local test uses the RPCs directly (A), or the custom scheme on the device (B). The real App Link is checked on a device after deploy (S86 acceptance).

Demo accounts (password `devpassword123`): `demo-owner@example.com` owns the leagues, `demo-empty@example.com` has none and plays the referee. Pick a SCHEDULED match of a STARTED league of `demo-owner` and note its id from the browser address `/matches/<match uuid>`.

### A. Backend only (curl)

Each invite token is single use for one claim. Use a fresh invite for each run.

```bash
eval "$(supabase status -o env 2>/dev/null | grep -E '^(API_URL|ANON_KEY)=')"    # sets API_URL and ANON_KEY in this shell only
MATCH=<match uuid>
login() {
  curl -s -X POST "$API_URL/auth/v1/token?grant_type=password" \
    -H "apikey: $ANON_KEY" -H "Content-Type: application/json" \
    -d "{\"email\":\"$1\",\"password\":\"devpassword123\"}" | jq -r .access_token
}
rpc() {  # rpc <function> <access token> <json body>
  curl -s -X POST "$API_URL/rest/v1/rpc/$1" \
    -H "apikey: $ANON_KEY" -H "Authorization: Bearer $2" -H "Content-Type: application/json" -d "$3"
  echo
}
OWNER=$(login demo-owner@example.com)
REF=$(login demo-empty@example.com)

INVITE=$(rpc create_referee_invite "$OWNER" "{\"p_match_id\":\"$MATCH\"}")
TOKEN=$(echo "$INVITE" | jq -r .token)        # returned once; the owner's QR carries the same value

# S137: the referee role is granted by the platform owner, not declared. On the local stack, as postgres
# ($DB_URL from `supabase status -o env`): returns 'granted' the first time, 'unchanged' after that
psql "$DB_URL" -c "select public.admin_set_account_role('demo-empty@example.com', 'referee', true);"
rpc claim_match_referee "$REF" "{\"p_match_id\":\"$MATCH\",\"p_token\":\"$TOKEN\"}"   # header, or {"error": ...}
rpc start_match "$REF" "{\"p_match_id\":\"$MATCH\",\"p_home_is_team_a\":true}"
rpc push_match_live "$REF" "{\"p_match_id\":\"$MATCH\",\"p_rev\":1,\"p_live\":{\"current_set\":1,\"home_points\":5,\"away_points\":3,\"home_sets\":0,\"away_sets\":0,\"completed_sets\":[],\"serving\":\"home\"}}"
```

The referee's result is a proposal (S65): `submit_match_result` returns `{"status":"pending_approval"}`, the match stays unfinished and the standings do not change until the league owner or an admin decides. Approve (or reject, with an optional reason) through the owner's session:

```bash
rpc submit_match_result "$REF" "{\"p_match_id\":\"$MATCH\",\"p_home_score\":3,\"p_away_score\":0,\"p_set_scores\":{\"sets\":[{\"home\":25,\"away\":20},{\"home\":25,\"away\":22},{\"home\":25,\"away\":18}]}}"
rpc approve_match_result "$OWNER" "{\"p_match_id\":\"$MATCH\"}"                     # match FINISHED, standings and log updated
# or: rpc reject_match_result "$OWNER" "{\"p_match_id\":\"$MATCH\",\"p_reason\":\"wrong set order\"}"
```

Check each result against the contract (section 3): the claim returns the header, `start_match` returns the live row with `rev` 0, and the match page in the browser shows the live state after its next poll (about 10 seconds). Negative cases to try, with the error texts from contract section 3.1 and section 7:

- a wrong token, or a random match uuid: `{"error":"invalid_or_expired_claim"}` (returned, not raised);
- a sixth failed claim within 10 minutes: `claim_rate_limited`;
- a claim by a user without the referee role (run it before the `admin_set_account_role` grant above): `{"error":"referee_role_required"}`, no attempt recorded, the same token still works afterwards;
- `set_referee_capability` with `{"p_on":true}` by that user: `role_granted_by_admin` (raised; the role is never self-declared);
- a second referee on the same match: `match_already_has_referee`;
- `push_match_live` with `p_rev` not greater than the stored one: the stored row comes back and nothing changes.
- a second `submit_match_result` while the proposal is pending: `result_pending`; after a rejection `result_rejected` (the referee may not resubmit); after approval `match_finished`.

### A2. Assignment by the owner, confirmation by the referee (S63, S106)

The QR claim is one way to become a referee; the owner can also assign a registered referee, who then accepts or declines.
Use a second SCHEDULED match of the same league that has no active referee (`MATCH2`): the first match has the confirmed referee from step A.
Run these in the same shell (`login` and `rpc` from step A):

```bash
REF_ID=$(curl -s -X POST "$API_URL/auth/v1/token?grant_type=password" \
  -H "apikey: $ANON_KEY" -H "Content-Type: application/json" \
  -d '{"email":"demo-empty@example.com","password":"devpassword123"}' | jq -r .user.id)
MATCH2=<another SCHEDULED match uuid of the same league, not yet claimed>
rpc assign_match_referee "$OWNER" "{\"p_match_id\":\"$MATCH2\",\"p_referee_user_id\":\"$REF_ID\"}"    # assignment row, status pending
rpc my_assigned_matches "$REF" '{}'                                                                    # MATCH2 with referee_status pending
rpc respond_match_referee "$REF" "{\"p_match_id\":\"$MATCH2\",\"p_accept\":true}"                      # status confirmed
```

Expected: `assign_match_referee` returns the row with `status` `pending`, and `respond_match_referee` with `p_accept` true
returns it as `confirmed`. Negative cases (run them at the step named in brackets):

- `start_match` for `MATCH2` while still pending (after assign, before respond): `not_match_referee`;
- `respond_match_referee` with `p_accept` true a second time: `assignment_not_pending`;
- `respond_match_referee` by the owner, who has no assignment row: `not_match_referee`;
- `assign_match_referee` on `MATCH` (it has started in step A): `match_already_started` (`match_finished` if the result was approved). `match_already_has_referee` needs a second, unstarted match that already has an active referee;
- `set_referee_capability` with `{"p_on":false}` declines the pending and confirmed assignments of unstarted matches (run it last; to grant the role again, run the `admin_set_account_role` line above);
- `respond_match_referee` with `p_accept` false declines the assignment, `my_assigned_matches` no longer lists it, and the owner can assign another referee.

Assignments are refused for a match whose scheduled start has passed (`match_already_started`), so use a match that starts later.

### A3. Result approval (S65)

After the result of step A is submitted, the owner decides it in GameGrid or with the owner's session as above. Expected results:

- after `approve_match_result`: the match is FINISHED, its standings include the score, and it no longer appears in `my_assigned_matches`; `push_match_live` and a second `submit_match_result` then give `match_finished`;
- after `reject_match_result`: the match stays SCHEDULED with its start time and no live row. `push_match_live` and `submit_match_result` give `result_rejected`; `start_match` gives `match_already_started`; `set_match_stats_status` is still allowed while the match is started and not FINISHED. The owner enters the result in GameGrid, which the owner may do because the client lock does not apply after a rejection.

Test the decision of each proposal once: a proposal is approved or rejected, not both (a second decision raises `result_not_pending`).

### B. Scan on a device or emulator (after VolleyRef phase B)

Create a fresh invite first (step A, up to `INVITE`), because the scan is the claim. Then open the custom-scheme form that the referee app must accept (contract section 1):

```bash
adb shell am start -a android.intent.action.VIEW -d "volleyref://referee/$MATCH?t=$TOKEN"
```

The app should show the claim screen for that match and, after `start_match`, the live screen. Until phase B lands, the app has no such route and this step does not apply.

## Not covered by the local run

- The App Link / Universal Link on a device (needs the deployed site and the `.well-known` files, S86 phase A3 and `hitl-todo.md`).
- The fallback page for a phone without VolleyRef (Netlify only).
- Production: the referee app never uses a service-role key, and no production value is set in this stack.
