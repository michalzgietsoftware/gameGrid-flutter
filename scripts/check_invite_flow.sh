#!/usr/bin/env bash
# Live check of the league invitation flow (S128) against the LOCAL Supabase stack.
# One run: owner and invitee (test users s128-*@example.test) -> league -> POST invite-member (real function
# served by `supabase functions serve`) -> 200, 409 (repeat), 403 (not owner or admin), 401 (no JWT) ->
# email-worker (dev secret) -> the mail in Mailpit (token read from the mail only) -> accept_league_invitation
# as the invitee -> membership, and the outbox row shows sent with an empty payload.
# Cleanup on every exit path: the function server is stopped, the s128-* users, their leagues and outbox rows
# are deleted, and the scratch directory is removed. Row counts before and after must be equal.
# Prerequisites: the local stack is up (`mise run db-start` or `supabase start`); Docker; jq; curl; openssl.
# Never reads .env or any git-ignored file. Keys come from `supabase status -o env` into shell variables only;
# they, the token, the password and the mail body are never printed. The functions env file is written under
# mktemp -d (mode 600) from the committed dev values in supabase/config.toml [edge_runtime.secrets].
# Refuses any API host other than 127.0.0.1 or localhost. Not part of flutter test and not part of CI.
# Usage: scripts/check_invite_flow.sh          (mise run check-invite-flow)
set -euo pipefail
cd "$(git rev-parse --show-toplevel 2>/dev/null || echo "$(dirname "$0")/..")"

config=supabase/config.toml
# Same test-user pattern in the shell and in the SQL below. Keep the two in step.
user_pattern='^s128-[a-f0-9]{12}-(owner|invitee)@example\.test$'

fail() {
  printf 'FAIL: %s\n' "$*" >&2
  exit 1
}

step() {
  printf -- '-- %s\n' "$*"
}

for tool in jq curl openssl docker; do
  command -v "$tool" >/dev/null 2>&1 || fail "$tool not found on PATH."
done

if ! status=$(supabase status -o env 2>/dev/null); then
  fail "local Supabase is not running. Run: mise run db-start (or supabase start), then retry."
fi

# Reads KEY="value" from `supabase status -o env` output (values are never printed).
read_status() {
  printf '%s\n' "$status" | grep -E "^$1=" | tail -n1 | cut -d= -f2- | sed -e 's/^"//' -e 's/"$//' | tr -d '\r' || true
}

api_url=$(read_status API_URL)
anon_key=$(read_status ANON_KEY)
[ -n "$anon_key" ] || anon_key=$(read_status PUBLISHABLE_KEY)
service_key=$(read_status SERVICE_ROLE_KEY)
mailpit_url=$(read_status MAILPIT_URL)
[ -n "$mailpit_url" ] || mailpit_url=http://127.0.0.1:54324
if [ -z "$api_url" ] || [ -z "$anon_key" ] || [ -z "$service_key" ]; then
  fail "no API_URL or keys in 'supabase status'. Run: mise run db-start"
fi

for url in "$api_url" "$mailpit_url"; do
  host=$(printf '%s\n' "$url" | sed -n 's#^[a-zA-Z]*://\([^/:]*\).*#\1#p')
  case "$host" in
    127.0.0.1|localhost) ;;
    *) fail "refusing to run against host '$host'. Only the local stack (127.0.0.1 or localhost)." ;;
  esac
done

project_id=$(sed -n 's/^project_id[[:space:]]*=[[:space:]]*"\([^"]*\)".*/\1/p' "$config" | head -n1)
[ -n "$project_id" ] || fail "no project_id in $config."
container="supabase_db_${project_id}"
if ! docker ps --format '{{.Names}}' 2>/dev/null | grep -qx "$container"; then
  fail "local Supabase database is not running (container $container). Run: mise run db-start"
fi

work=$(mktemp -d)
chmod 700 "$work"
serve_pid=""
counts_before=""
counts_after=""

db() {
  docker exec -i "$container" psql -U postgres -d postgres -q -At -v ON_ERROR_STOP=1 -c "$1"
}

# Deletes the s128 test data only: leagues of the test owners first (memberships, invitations and attempts
# cascade), then profiles, auth users, and the outbox rows addressed to test addresses.
purge_test_data() {
  docker exec -i "$container" psql -U postgres -d postgres -q -v ON_ERROR_STOP=1 >/dev/null 2>&1 <<SQL
begin;
create temp table s128_test_users on commit drop as
  select id from auth.users where email ~ '$user_pattern';
delete from public.leagues where user_id in (select id from s128_test_users);
delete from public.profiles where id in (select id from s128_test_users);
delete from auth.users where id in (select id from s128_test_users);
delete from public.email_outbox where to_email ~ '$user_pattern';
commit;
SQL
}

# Row counts of every table this check writes to. Equal before and after means nothing was left behind.
row_counts() {
  db "select concat_ws('|',
    (select count(*) from auth.users),
    (select count(*) from public.profiles),
    (select count(*) from public.leagues),
    (select count(*) from public.league_members),
    (select count(*) from public.league_invitations),
    (select count(*) from public.league_invitation_attempts),
    (select count(*) from public.email_outbox))"
}

stop_serve() {
  if [ -n "$serve_pid" ]; then
    kill -INT "$serve_pid" 2>/dev/null || true
    for _ in $(seq 1 30); do
      kill -0 "$serve_pid" 2>/dev/null || break
      sleep 1
    done
    kill -KILL "$serve_pid" 2>/dev/null || true
    wait "$serve_pid" 2>/dev/null || true
    serve_pid=""
  fi
}

cleanup() {
  local code=$?
  set +e
  stop_serve
  if ! purge_test_data; then
    printf 'warning: could not purge s128-* test data. Run the check again, or check by hand.\n' >&2
    [ "$code" -ne 0 ] || code=1
  fi
  rm -rf "$work"
  exit "$code"
}
trap cleanup EXIT
trap 'exit 130' INT
trap 'exit 143' TERM

# Prints the HTTP status of one request; body goes to the file given first. Network errors print 000.
http() {
  local out=$1
  shift
  curl -sS -o "$out" -w '%{http_code}' "$@" 2>/dev/null || printf '000'
}

step "1. stack reachable (database container up, Auth API answers)"
if [ "$(http "$work/health.json" "$api_url/auth/v1/health" -H "apikey: $anon_key")" != 200 ]; then
  fail "Auth health check failed on the local API. Check: supabase status"
fi
printf '   ok\n'

step "2. clear leftovers of earlier runs, then count rows"
purge_test_data || fail "could not purge earlier s128-* test data."
counts_before=$(row_counts) || fail "could not count rows."
printf '   counts (users|profiles|leagues|members|invitations|attempts|outbox) before: %s\n' "$counts_before"

step "3. scratch functions env file from the committed dev values"
env_file="$work/functions.env"
umask 077
: > "$env_file"
for key in EMAIL_WORKER_SECRET EMAIL_TRANSPORT SITE_URL; do
  value=$(sed -n "/^\[edge_runtime\.secrets\]/,/^\[/{/^$key *=/{s/^[^=]*= *\"\(.*\)\".*/\1/p;q}}" "$config")
  [ -n "$value" ] || fail "$config [edge_runtime.secrets] has no $key."
  printf '%s=%s\n' "$key" "$value" >> "$env_file"
done
chmod 600 "$env_file"
worker_secret=$(sed -n '/^\[edge_runtime\.secrets\]/,/^\[/{/^EMAIL_WORKER_SECRET *=/{s/^[^=]*= *"\(.*\)".*/\1/p;q}}' "$config")
printf '   ok (values not printed)\n'

step "4. serve invite-member and email-worker"
supabase functions serve invite-member email-worker --env-file "$env_file" >"$work/serve.log" 2>&1 &
serve_pid=$!

show_serve_log() {
  if [ -f "$work/serve.log" ]; then
    grep -v -i -E 'key|secret|token|authorization' "$work/serve.log" | tail -n 20 >&2 || true
  fi
}

functions_ready=0
for _ in $(seq 1 90); do
  if ! kill -0 "$serve_pid" 2>/dev/null; then
    show_serve_log
    fail "functions serve exited early (its log above, without secrets)."
  fi
  if [ "$(http "$work/probe.json" -X POST "$api_url/functions/v1/invite-member")" = 401 ]; then
    functions_ready=1
    break
  fi
  sleep 2
done
if [ "$functions_ready" -ne 1 ]; then
  show_serve_log
  fail "invite-member did not answer within 180 seconds."
fi
printf '   ok\n'

step "5. create owner and invitee through local Auth"
create_user() {
  local email=$1 password body code
  password=$(openssl rand -hex 16)
  body=$(jq -cn --arg e "$email" --arg p "$password" '{email: $e, password: $p, email_confirm: true}')
  code=$(http "$work/user.json" -X POST "$api_url/auth/v1/admin/users" \
    -H "apikey: $service_key" -H "Authorization: Bearer $service_key" \
    -H 'Content-Type: application/json' -d "$body")
  [ "$code" = 200 ] || fail "creating a test user returned $code."
  CREATED_ID=$(jq -r '.id // empty' "$work/user.json")
  CREATED_PW=$password
  [ -n "$CREATED_ID" ] || fail "the created test user has no id."
}

sign_in() {
  local email=$1 password=$2 body code
  body=$(jq -cn --arg e "$email" --arg p "$password" '{email: $e, password: $p}')
  code=$(http "$work/signin.json" -X POST "$api_url/auth/v1/token?grant_type=password" \
    -H "apikey: $anon_key" -H 'Content-Type: application/json' -d "$body")
  [ "$code" = 200 ] || fail "signing in a test user returned $code."
  SIGNED_IN_TOKEN=$(jq -r '.access_token // empty' "$work/signin.json")
  [ -n "$SIGNED_IN_TOKEN" ] || fail "sign-in returned no access token."
}

stamp=$(openssl rand -hex 6)
owner_email="s128-${stamp}-owner@example.test"
invitee_email="s128-${stamp}-invitee@example.test"
[[ "$owner_email" =~ $user_pattern ]] || fail "internal: owner address does not match the test pattern."
[[ "$invitee_email" =~ $user_pattern ]] || fail "internal: invitee address does not match the test pattern."

create_user "$owner_email"
OWNER_ID=$CREATED_ID
owner_pw=$CREATED_PW
create_user "$invitee_email"
INVITEE_ID=$CREATED_ID
invitee_pw=$CREATED_PW
sign_in "$owner_email" "$owner_pw"
OWNER_TOKEN=$SIGNED_IN_TOKEN
sign_in "$invitee_email" "$invitee_pw"
INVITEE_TOKEN=$SIGNED_IN_TOKEN
printf '   ok\n'

step "6. owner creates a league"
league_body=$(jq -cn --arg uid "$OWNER_ID" \
  '{name: "S128 live check", season_name: "s128", user_id: $uid, created_by: $uid, updated_by: $uid, start_date: (now | todate)}')
code=$(http "$work/league.json" -X POST "$api_url/rest/v1/leagues" \
  -H "apikey: $anon_key" -H "Authorization: Bearer $OWNER_TOKEN" \
  -H 'Content-Type: application/json' -H 'Prefer: return=representation' -d "$league_body")
[ "$code" = 201 ] || fail "creating the league returned $code."
LEAGUE_ID=$(jq -r '.[0].id // empty' "$work/league.json")
[ -n "$LEAGUE_ID" ] || fail "the league has no id."
printf '   ok\n'

invite_body=$(jq -cn --arg l "$LEAGUE_ID" --arg e "$invitee_email" '{league_id: $l, email: $e, role: "viewer"}')

step "7. invite-member: 200 for the owner"
code=$(http "$work/invite1.json" -X POST "$api_url/functions/v1/invite-member" \
  -H "Authorization: Bearer $OWNER_TOKEN" -H 'Content-Type: application/json' -d "$invite_body")
[ "$code" = 200 ] || fail "owner invitation returned $code (expected 200)."
INVITATION_ID=$(jq -r '.invitation_id // empty' "$work/invite1.json")
[[ "$INVITATION_ID" =~ ^[0-9a-f-]{36}$ ]] || fail "the 200 body has no invitation_id."
printf '   ok\n'

step "8. invite-member: 409 on the repeat"
code=$(http "$work/invite2.json" -X POST "$api_url/functions/v1/invite-member" \
  -H "Authorization: Bearer $OWNER_TOKEN" -H 'Content-Type: application/json' -d "$invite_body")
[ "$code" = 409 ] || fail "repeat invitation returned $code (expected 409)."
printf '   ok\n'

step "9. invite-member: 403 for a user who is not owner or admin"
code=$(http "$work/invite3.json" -X POST "$api_url/functions/v1/invite-member" \
  -H "Authorization: Bearer $INVITEE_TOKEN" -H 'Content-Type: application/json' -d "$invite_body")
[ "$code" = 403 ] || fail "invitation by a non-admin returned $code (expected 403)."
printf '   ok\n'

step "10. invite-member: 401 without a JWT"
code=$(http "$work/invite4.json" -X POST "$api_url/functions/v1/invite-member" \
  -H 'Content-Type: application/json' -d "$invite_body")
[ "$code" = 401 ] || fail "invitation without a JWT returned $code (expected 401)."
printf '   ok\n'

step "11. email-worker sends the queued mail (dev secret)"
code=$(http "$work/worker.json" -X POST "$api_url/functions/v1/email-worker" \
  -H "x-email-worker-secret: $worker_secret" -H 'Content-Type: application/json')
[ "$code" = 200 ] || fail "email-worker returned $code (expected 200)."
printf '   ok\n'

step "12. the mail is in Mailpit; read the invitation link (token not printed)"
MAIL_ID=""
for _ in $(seq 1 30); do
  if [ "$(http "$work/messages.json" -G "$mailpit_url/api/v1/messages" --data-urlencode 'limit=200')" = 200 ]; then
    MAIL_ID=$(jq -r --arg a "$invitee_email" \
      '[.messages[]? | select(any(.To[]?; .Address == $a))][0].ID // empty' "$work/messages.json")
    [ -z "$MAIL_ID" ] || break
  fi
  sleep 2
done
[ -n "$MAIL_ID" ] || fail "no mail for the invitee in Mailpit within 60 seconds."
[ "$(http "$work/message.json" "$mailpit_url/api/v1/message/$MAIL_ID")" = 200 ] || fail "could not read the mail."
mail_text=$(jq -r '.Text // ""' "$work/message.json")
TOKEN=""
if [[ "$mail_text" =~ /invitations/([A-Za-z0-9_-]+) ]]; then
  TOKEN=${BASH_REMATCH[1]}
fi
[ "${#TOKEN}" -ge 16 ] || fail "the mail has no /invitations/<token> link."
printf '   ok\n'

step "13. invitee accepts with the token from the mail"
accept_body=$(jq -cn --arg t "$TOKEN" '{p_token: $t}')
code=$(http "$work/accept.json" -X POST "$api_url/rest/v1/rpc/accept_league_invitation" \
  -H "apikey: $anon_key" -H "Authorization: Bearer $INVITEE_TOKEN" \
  -H 'Content-Type: application/json' -d "$accept_body")
[ "$code" = 200 ] || fail "accept_league_invitation returned $code (expected 200)."
result=$(jq -r '.result // empty' "$work/accept.json")
[ "$result" = accepted ] || fail "accept returned '$(jq -r '.error // "no result"' "$work/accept.json")' (expected accepted)."
printf '   ok\n'

step "14. membership of the invitee (read as the invitee)"
code=$(http "$work/member.json" -G "$api_url/rest/v1/league_members" \
  --data-urlencode 'select=role' \
  --data-urlencode "league_id=eq.$LEAGUE_ID" \
  --data-urlencode "user_id=eq.$INVITEE_ID" \
  -H "apikey: $anon_key" -H "Authorization: Bearer $INVITEE_TOKEN")
[ "$code" = 200 ] || fail "reading the membership returned $code."
role=$(jq -r '.[0].role // empty' "$work/member.json")
[ "$role" = viewer ] || fail "membership role is '$role' (expected viewer)."
printf '   ok (role viewer)\n'

step "15. a second accept with the same token is refused"
code=$(http "$work/accept2.json" -X POST "$api_url/rest/v1/rpc/accept_league_invitation" \
  -H "apikey: $anon_key" -H "Authorization: Bearer $INVITEE_TOKEN" \
  -H 'Content-Type: application/json' -d "$accept_body")
error=$(jq -r '.error // empty' "$work/accept2.json")
[ "$code" = 200 ] && [ "$error" = already_accepted ] || fail "second accept returned $code / '$error' (expected already_accepted)."
printf '   ok\n'

step "16. outbox row is sent with an empty payload"
[[ "$INVITATION_ID" =~ ^[0-9a-f-]{36}$ ]] || fail "internal: invitation id is not a uuid."
outbox_state=""
for _ in $(seq 1 15); do
  outbox_state=$(db "select status || '|' || (payload = '{}'::jsonb) from public.email_outbox where idempotency_key = 'league_invitation:$INVITATION_ID'" || true)
  [ "$outbox_state" != "sent|true" ] || break
  sleep 2
done
[ "$outbox_state" = "sent|true" ] || fail "outbox row state is '$outbox_state' (expected sent|true)."
printf '   ok\n'

step "17. purge test data and compare row counts"
stop_serve
purge_test_data || fail "could not purge s128-* test data."
counts_after=$(row_counts) || fail "could not count rows after the run."
printf '   counts before: %s\n   counts after:  %s\n' "$counts_before" "$counts_after"
[ "$counts_before" = "$counts_after" ] || fail "row counts differ after cleanup: test data was left behind."
printf '\nPASS: invitation flow works end to end on the local stack; no test data left.\n'
