#!/usr/bin/env bash
# Runs the app against the local Supabase stack (Docker) with ENV_NAME=local, without copying keys by hand.
# Prerequisite: `mise run db-start` (or `supabase start`).
# Usage: scripts/run_local.sh [flutter run args...]   e.g. scripts/run_local.sh -d chrome
#   LOCAL_WEB_PORT (default 3000) is the port used for SITE_URL and for `--web-port` on web targets.
#   SITE_URL is http://127.0.0.1:<port>: supabase/config.toml allow-lists that origin (not localhost).
# The temp env file holds the local anon key: it is created with mktemp, chmod 600 and removed on exit.
set -eu
cd "$(git rev-parse --show-toplevel 2>/dev/null || dirname "$0"/..)"

port=${LOCAL_WEB_PORT:-3000}

if ! status=$(supabase status -o env 2>/dev/null); then
  echo "error: local Supabase is not running. Run: mise run db-start" >&2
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

env_file=$(mktemp)
chmod 600 "$env_file"
cleanup() { rm -f "$env_file"; }
trap cleanup EXIT
trap 'exit 130' INT
trap 'exit 143' TERM

{
  printf 'SUPABASE_URL=%s\n' "$api_url"
  printf 'SUPABASE_ANON_KEY=%s\n' "$anon_key"
  printf 'SITE_URL=http://127.0.0.1:%s\n' "$port"
  printf 'ENV_NAME=local\n'
} > "$env_file"

# Web targets need a fixed port so that SITE_URL matches the browser origin.
extra=()
web=false
has_port=false
has_host=false
for arg in "$@"; do
  case "$arg" in
    chrome|web-server) web=true ;;
    --web-port|--web-port=*) has_port=true ;;
    --web-hostname|--web-hostname=*) has_host=true ;;
  esac
done
if [ "$web" = true ]; then
  [ "$has_host" = true ] || extra+=("--web-hostname=127.0.0.1")
  [ "$has_port" = true ] || extra+=("--web-port=$port")
fi

ENV_FILE="$env_file" scripts/run_dev.sh "$@" ${extra[@]+"${extra[@]}"}
