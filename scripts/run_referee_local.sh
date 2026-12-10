#!/usr/bin/env bash
# Runs the VolleyRef referee app (sibling repository) against the local Supabase stack of GameGrid (S85).
# Usage: scripts/run_referee_local.sh [flutter run args...]   e.g. mise run run-referee -- -d emulator-5554
#   REFEREE_APP_DIR  path of the referee app repository (default: ../refereeApp, next to this repository).
#                    It must hold a pubspec.yaml; otherwise the script fails with a message. mise loads .env.
#   LOCAL_WEB_PORT   port of the GameGrid web app on 127.0.0.1 (default 3000), used for SITE_URL as in run_local.sh.
# The local stack is reused when it runs; otherwise `supabase start` starts it (needs Docker).
# The API URL and the anon (publishable) key come from `supabase status -o env` and go into a temp JSON file
#   (mktemp, chmod 600, removed on exit) for `flutter run --dart-define-from-file`. Nothing is typed or committed.
#   The service-role key is never read. The values are never printed.
# Android devices (state "device" in `adb devices`) get `adb reverse` for the API port and the GameGrid web port,
#   so 127.0.0.1 works from the device (as in run_local.sh). adb is optional: a missing adb is a warning.
# The app gets SUPABASE_URL, SUPABASE_ANON_KEY, SITE_URL and ENV_NAME=local. VolleyRef reads them with
#   fromEnvironment from phase B of S86 on; until then the values are passed but not read by the referee app.
# flutter run is started inside the referee repository. This script does not change that repository.
set -eu
cd "$(git rev-parse --show-toplevel 2>/dev/null || echo "$(dirname "$0")/..")"

referee_dir=${REFEREE_APP_DIR:-../refereeApp}
if [ ! -f "$referee_dir/pubspec.yaml" ]; then
  echo "error: referee app not found at $referee_dir (no pubspec.yaml). Clone the VolleyRef repository there, or set REFEREE_APP_DIR=/path/to/refereeApp (for example in .env)." >&2
  exit 1
fi
referee_dir=$(cd "$referee_dir" && pwd)

if ! command -v supabase >/dev/null 2>&1; then
  echo "error: supabase CLI not found on PATH. Install it (https://supabase.com/docs/guides/cli), then run: mise run db-start" >&2
  exit 1
fi

port=${LOCAL_WEB_PORT:-3000}
site_url="http://127.0.0.1:$port"

# Reuse the running stack; start it when `supabase status` fails (no stack, or Docker is down).
if ! status=$(supabase status -o env 2>/dev/null); then
  echo "run-referee: local Supabase is not running, starting it (supabase start)" >&2
  if ! supabase start >&2; then
    echo "error: supabase start failed. Check that Docker is running, then run: mise run db-start" >&2
    exit 1
  fi
  if ! status=$(supabase status -o env 2>/dev/null); then
    echo "error: local Supabase did not report its status after start. Run: mise run db-status" >&2
    exit 1
  fi
fi

# Reads KEY="value" from `supabase status -o env` output (values are never printed).
read_status() {
  printf '%s\n' "$status" | grep -E "^$1=" | tail -n1 | cut -d= -f2- | sed -e 's/^"//' -e 's/"$//' | tr -d '\r' || true
}

api_url=$(read_status API_URL)
anon_key=$(read_status ANON_KEY)
[ -n "$anon_key" ] || anon_key=$(read_status PUBLISHABLE_KEY)
if [ -z "$api_url" ] || [ -z "$anon_key" ]; then
  echo "error: no API_URL or anon key in 'supabase status'. Run: mise run db-start" >&2
  exit 1
fi

env_file=$(mktemp)
chmod 600 "$env_file"
cleanup() { rm -f "$env_file"; }
trap cleanup EXIT
trap 'exit 130' INT
trap 'exit 143' TERM

# flutter run --dart-define-from-file expects JSON. The values come from the local stack and need no escaping.
{
  printf '{\n'
  printf '  "SUPABASE_URL": "%s",\n' "$api_url"
  printf '  "SUPABASE_ANON_KEY": "%s",\n' "$anon_key"
  printf '  "SITE_URL": "%s",\n' "$site_url"
  printf '  "ENV_NAME": "local"\n'
  printf '}\n'
} > "$env_file"

# Prints the adb path (PATH first, then the SDK platform-tools folders); returns 1 when none is found.
find_adb() {
  if command -v adb >/dev/null 2>&1; then
    command -v adb
    return 0
  fi
  for sdk in "${ANDROID_HOME:-}" "${ANDROID_SDK_ROOT:-}" "${HOME:-}/Android/Sdk"; do
    if [ -n "$sdk" ] && [ -x "$sdk/platform-tools/adb" ]; then
      printf '%s\n' "$sdk/platform-tools/adb"
      return 0
    fi
  done
  return 1
}

# Runs `adb reverse` for the API port and the web port on every connected Android device.
# Never aborts the script: problems are warnings on stderr.
adb_reverse_android() {
  local api_port adb serials serial
  api_port=$(printf '%s\n' "$api_url" | sed -n 's#^[a-zA-Z]*://[^/:]*:\([0-9][0-9]*\).*#\1#p')
  api_port=${api_port:-54321}
  if ! adb=$(find_adb); then
    echo "warning: adb not found, so the referee app cannot reach the local Supabase from an Android device. Install Android platform-tools, or run: adb reverse tcp:$api_port tcp:$api_port" >&2
    return 0
  fi
  serials=$("$adb" devices 2>/dev/null | awk '$2 == "device" {print $1}' || true)
  printf '%s\n' "$serials" | while IFS= read -r serial; do
    [ -n "$serial" ] || continue
    if "$adb" -s "$serial" reverse "tcp:$api_port" "tcp:$api_port" >/dev/null 2>&1 \
      && "$adb" -s "$serial" reverse "tcp:$port" "tcp:$port" >/dev/null 2>&1; then
      echo "adb reverse tcp:$api_port and tcp:$port -> $serial (local stack reachable from the device)" >&2
    else
      echo "warning: adb reverse failed for $serial; the app may not reach the local stack on that device. Run: adb -s $serial reverse tcp:$api_port tcp:$api_port" >&2
    fi
  done
  return 0
}

adb_reverse_android

echo "run-referee: $referee_dir with the local stack (SITE_URL=$site_url, ENV_NAME=local)" >&2
cd "$referee_dir"
flutter run --dart-define-from-file="$env_file" "$@"
