#!/usr/bin/env bash
# Runs the browser e2e tests (S48, e2e/) against the LOCAL Supabase stack.
# Prerequisite: the stack is up (`mise run db-start` or `supabase start`). This script never starts, stops
# or resets the stack and never runs a destructive SQL statement. It builds the Flutter web app in release
# mode with --dart-define=E2E=true (semantics on) and the local defines, serves build/web through
# e2e/serve-web.mjs (started by Playwright), runs `npx playwright test`, and on every exit path purges the
# e2e-*@example.test users and their leagues (scripts/e2e_test_users.sh purge, restricted by pattern).
# Keys are read from `supabase status -o env` into this process only; they are never printed.
# Browser: E2E_BROWSER_PATH if set; otherwise /usr/sbin/brave-browser when that file exists (local runs);
# otherwise the Playwright chromium build (CI after `npx playwright install chromium`).
# Env: E2E_WEB_PORT (default 3100; SITE_URL follows it), E2E_SKIP_BUILD=1 (reuse build/web as it is).
# Usage: scripts/run_e2e.sh [playwright test args...]   (mise run e2e)
set -euo pipefail
cd "$(git rev-parse --show-toplevel 2>/dev/null || echo "$(dirname "$0")/..")"
root=$(pwd)

port=${E2E_WEB_PORT:-3100}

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
    echo "error: refusing to run e2e tests against host '$host'. Only the local stack (127.0.0.1 or localhost)." >&2
    exit 1
    ;;
esac

if [ -z "${E2E_BROWSER_PATH:-}" ] && [ -x /usr/sbin/brave-browser ]; then
  export E2E_BROWSER_PATH=/usr/sbin/brave-browser
  echo "run-e2e: browser is $E2E_BROWSER_PATH (set E2E_BROWSER_PATH to use another)" >&2
fi

# Purge the e2e users on every exit path (passing or failing), keeping the exit code.
purge() {
  local code=$?
  if ! "$root/scripts/e2e_test_users.sh" purge >/dev/null 2>&1; then
    echo "warning: could not purge e2e-*@example.test users (is Docker up?). Run: scripts/e2e_test_users.sh purge" >&2
    [ "$code" -ne 0 ] || code=1
  fi
  exit "$code"
}
trap purge EXIT
trap 'exit 130' INT
trap 'exit 143' TERM

# Refuse to start when something already listens on the port (Playwright would reuse or clash with it).
if (exec 3<>"/dev/tcp/127.0.0.1/$port") 2>/dev/null; then
  echo "error: port $port is already in use on 127.0.0.1. Stop that process, or set E2E_WEB_PORT to another port." >&2
  exit 1
fi

if [ "${E2E_SKIP_BUILD:-}" != 1 ]; then
  echo "run-e2e: building the web app (release, E2E=true, local defines)" >&2
  flutter build web --release \
    --dart-define=E2E=true \
    --dart-define=SUPABASE_URL="$api_url" \
    --dart-define=SUPABASE_ANON_KEY="$anon_key" \
    --dart-define=SITE_URL="http://127.0.0.1:$port" \
    --dart-define=ENV_NAME=local \
    --dart-define=APP_VERSION="$(scripts/version.sh)"
fi

cd e2e
E2E_WEB_PORT="$port" SUPABASE_URL="$api_url" SUPABASE_ANON_KEY="$anon_key" npx --no-install playwright test "$@"
