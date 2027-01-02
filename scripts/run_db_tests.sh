#!/usr/bin/env bash
# Runs the DB integration tests (S49, tag `integration`, integration_test_db/) against the LOCAL Supabase stack.
# Prerequisite: the stack is up (`mise run db-start` or `supabase start`). This script never starts, stops
# or resets the stack and never runs a destructive SQL statement; it only deletes the s49-*@example.test
# test users it created (scripts/db_test_users.sh purge, on exit).
# Reads API URL and anon key from `supabase status -o env` into the test process environment; the values
# are never printed. Refuses to run unless the API host is 127.0.0.1 or localhost.
# Usage: scripts/run_db_tests.sh [flutter test args...]   (mise run test-db)
set -euo pipefail
cd "$(git rev-parse --show-toplevel 2>/dev/null || echo "$(dirname "$0")/..")"

if ! status=$(supabase status -o env 2>/dev/null); then
  echo "error: local Supabase is not running. Run: mise run db-start (or supabase start), then retry." >&2
  exit 1
fi

# Reads KEY="value" from `supabase status -o env` output (values are never printed).
read_status() {
  printf '%s\n' "$status" | grep -E "^$1=" | tail -n1 | cut -d= -f2- | sed -e 's/^"//' -e 's/"$//' | tr -d '\r' || true
}

api_url=$(read_status API_URL)
anon_key=$(read_status ANON_KEY)
[ -n "$anon_key" ] || anon_key=$(read_status PUBLISHABLE_KEY)
if [ -z "$api_url" ] || [ -z "$anon_key" ]; then
  echo "error: local Supabase is not running (no API_URL or anon key in 'supabase status'). Run: mise run db-start" >&2
  exit 1
fi

host=$(printf '%s\n' "$api_url" | sed -n 's#^[a-zA-Z]*://\([^/:]*\).*#\1#p')
case "$host" in
  127.0.0.1|localhost) ;;
  *)
    echo "error: refusing to run DB integration tests against host '$host'. Only the local stack (127.0.0.1 or localhost)." >&2
    exit 1
    ;;
esac

# Purge the test users on every exit path (passing or failing), keeping the test exit code.
purge() {
  local code=$?
  if ! scripts/db_test_users.sh purge >/dev/null 2>&1; then
    echo "warning: could not purge s49-*@example.test users (is Docker up?). Run: scripts/db_test_users.sh purge" >&2
  fi
  exit "$code"
}
trap purge EXIT
trap 'exit 130' INT
trap 'exit 143' TERM

# The Flutter tool treats any test path under <cwd>/integration_test* as an integration_test run (it needs
# package:integration_test). Running from inside integration_test_db/ keeps the plain flutter test mode.
# S49_USERS_SCRIPT is absolute because the test process runs from the package root.
(
  cd integration_test_db
  SUPABASE_URL="$api_url" SUPABASE_ANON_KEY="$anon_key" S49_USERS_SCRIPT="$PWD/../scripts/db_test_users.sh" \
    flutter test --tags integration rls_matrix_test.dart standings_parity_test.dart playoff_parity_test.dart "$@"
)
