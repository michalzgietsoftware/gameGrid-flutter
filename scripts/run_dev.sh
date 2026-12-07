#!/usr/bin/env bash
# Runs the app with SUPABASE_URL / SUPABASE_ANON_KEY taken from .env (see .env.example).
# Usage: scripts/run_dev.sh [flutter run args...]   e.g. scripts/run_dev.sh -d chrome
# Only the app defines (SUPABASE_URL, SUPABASE_ANON_KEY, SITE_URL, ENV_NAME, APP_VERSION from scripts/version.sh) are passed to the app (never tokens or keystore values).
set -eu
cd "$(git rev-parse --show-toplevel 2>/dev/null || echo "$(dirname "$0")/..")"

ENV_FILE=${ENV_FILE:-.env}
if [ ! -f "$ENV_FILE" ]; then
  echo "error: $ENV_FILE not found. Run: cp .env.example .env  and replace the TODO values." >&2
  exit 1
fi

# Read KEY=VALUE without sourcing the file (no shell evaluation of values).
get() {
  grep -E "^$1=" "$ENV_FILE" | tail -n1 | cut -d= -f2- | sed -e 's/^"//' -e 's/"$//' -e "s/^'//" -e "s/'$//" | tr -d '\r'
}

url=$(get SUPABASE_URL || true)
key=$(get SUPABASE_ANON_KEY || true)
site=$(get SITE_URL || true)
env_name=$(get ENV_NAME || true)

fail=0
for pair in "SUPABASE_URL:$url" "SUPABASE_ANON_KEY:$key" "SITE_URL:$site" "ENV_NAME:$env_name"; do
  name=${pair%%:*}; value=${pair#*:}
  if [ -z "$value" ] || [ "$value" = "TODO" ]; then
    echo "error: $name is '${value:-empty}' in $ENV_FILE. Set a real value (local: run 'supabase start' and copy it from the output; production: ask the owner)." >&2
    fail=1
  fi
done
[ "$fail" -eq 0 ] || exit 1

exec flutter run \
  --dart-define=SUPABASE_URL="$url" \
  --dart-define=SUPABASE_ANON_KEY="$key" \
  --dart-define=SITE_URL="$site" \
  --dart-define=ENV_NAME="$env_name" \
  --dart-define=APP_VERSION="$(scripts/version.sh)" \
  "$@"
