#!/usr/bin/env bash
# Runs the app against the local Supabase stack (Docker) with ENV_NAME=local, without copying keys by hand.
# Prerequisite: `mise run db-start` (or `supabase start`).
# Usage: scripts/run_local.sh [flutter run args...]   e.g. scripts/run_local.sh -d chrome
# Policy pages (VolleyRef privacy, EN and PL) are reachable on the web target at http://127.0.0.1:<port>/policies/volleyref and /policies/volleyref/pl (dev redirect route; Netlify serves them in production).
#   LOCAL_WEB_PORT (default 3000) is the port used for SITE_URL and for `--web-port` on web targets.
#   SITE_URL is http://127.0.0.1:<port>: supabase/config.toml allow-lists that origin (not localhost).
# Android (emulator or USB phone): runs `adb reverse tcp:<API port> tcp:<API port>` for each connected device
#   so that the 127.0.0.1 API URL works from the device (adb optional; see adb_reverse_android).
# With no device flag and no connected Android device, the target defaults to the Flutter web server (`-d web-server`).
#   The script prints the URL on stderr and opens NO browser: open http://127.0.0.1:<port>/ in your own browser.
#   `-d chrome` (explicit) makes Flutter launch a browser itself, for the debug connection.
# Before a web target starts, the script checks that the port is free and exits 1 with a message when it is not.
# On the Chrome target, an unset CHROME_EXECUTABLE is filled from the first Chromium-based browser on PATH (setup_chrome).
# The temp env file holds the local anon key: it is created with mktemp, chmod 600 and removed on exit.
set -eu
cd "$(git rev-parse --show-toplevel 2>/dev/null || echo "$(dirname "$0")/..")"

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

# Android devices reach the host through `adb reverse`: 127.0.0.1 inside the emulator or phone is not the host.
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

# Prints the value of -d / -dX / --device-id X / --device-id=X from the arguments (empty when absent).
device_arg() {
  local prev="" arg
  for arg in "$@"; do
    if [ "$prev" = "-d" ] || [ "$prev" = "--device-id" ]; then
      printf '%s\n' "$arg"
      return 0
    fi
    case "$arg" in
      --device-id=*) printf '%s\n' "${arg#--device-id=}"; return 0 ;;
      -d?*) printf '%s\n' "${arg#-d}"; return 0 ;;
    esac
    prev=$arg
  done
}

# Prints the serials of the Android devices in state "device" (one per line; empty when adb fails).
list_android_serials() {
  "$1" devices 2>/dev/null | awk '$2 == "device" {print $1}' || true
}

# Prints "<command> <path>" for the first Chromium-based browser on PATH (order: google-chrome, google-chrome-stable,
# chromium, chromium-browser, brave-browser, microsoft-edge); returns 1 when none is found.
find_chrome() {
  local name path
  for name in google-chrome google-chrome-stable chromium chromium-browser brave-browser microsoft-edge; do
    if path=$(command -v "$name" 2>/dev/null) && [ -n "$path" ]; then
      printf '%s %s\n' "$name" "$path"
      return 0
    fi
  done
  return 1
}

# Sets CHROME_EXECUTABLE for Flutter's chrome device when the caller has not set it. google-chrome is left to
# Flutter (it finds that binary itself). Never aborts: a missing browser is a warning on stderr.
setup_chrome() {
  local found name path
  [ -z "${CHROME_EXECUTABLE:-}" ] || return 0
  if ! found=$(find_chrome 2>/dev/null); then
    echo "warning: no Chromium-based browser found on PATH (google-chrome, chromium, brave-browser, microsoft-edge). Flutter needs one for the web target: install one, or set CHROME_EXECUTABLE to its path (for example in .env, which mise loads). Flutter will report the missing device next." >&2
    return 0
  fi
  name=${found%% *}
  path=${found#* }
  case "$name" in
    google-chrome|google-chrome-stable) return 0 ;;
  esac
  export CHROME_EXECUTABLE="$path"
  echo "run-local: using $path as CHROME_EXECUTABLE" >&2
  return 0
}

# Succeeds when the arguments contain a device flag (-d X, -dX, --device-id X, --device-id=X).
has_device_flag() {
  local arg
  for arg in "$@"; do
    case "$arg" in
      -d|-d?*|--device-id|--device-id=*) return 0 ;;
    esac
  done
  return 1
}

# Prints the port a web target is served on: the value of --web-port X / --web-port=X from the arguments, else $port.
web_port_value() {
  local prev="" arg
  for arg in "$@"; do
    if [ "$prev" = "--web-port" ]; then
      printf '%s\n' "$arg"
      return 0
    fi
    case "$arg" in
      --web-port=*) printf '%s\n' "${arg#--web-port=}"; return 0 ;;
    esac
    prev=$arg
  done
  printf '%s\n' "$port"
  return 0
}

# Succeeds when something already listens on 127.0.0.1:<port>. Uses `ss -ltn` when it works, otherwise a bash
# /dev/tcp probe. A failed check is silent and counts as "free" (Flutter then reports the real error).
port_in_use() {
  local out
  if command -v ss >/dev/null 2>&1 && out=$(ss -ltn 2>/dev/null); then
    printf '%s\n' "$out" | awk -v p="$1" '{ n = split($4, a, ":"); if (a[n] == p) found = 1 } END { exit !found }'
    return
  fi
  (exec 3<>"/dev/tcp/127.0.0.1/$1") 2>/dev/null
}

# Runs `adb reverse` for the API port on every connected Android device (state "device").
# Never aborts the script: problems are warnings on stderr.
adb_reverse_android() {
  local api_port adb serials target
  api_port=$(printf '%s\n' "$api_url" | sed -n 's#^[a-zA-Z]*://[^/:]*:\([0-9][0-9]*\).*#\1#p')
  api_port=${api_port:-54321}
  target=$(device_arg "$@")
  if ! adb=$(find_adb); then
    case "$target" in
      *emulator*|*android*)
        echo "warning: adb not found, so the app cannot reach the local Supabase from the Android device. Install Android platform-tools, or run: adb reverse tcp:$api_port tcp:$api_port" >&2 ;;
    esac
    return 0
  fi
  serials=$(list_android_serials "$adb")
  printf '%s\n' "$serials" | while IFS= read -r serial; do
    [ -n "$serial" ] || continue
    if "$adb" -s "$serial" reverse "tcp:$api_port" "tcp:$api_port" >/dev/null 2>&1; then
      echo "adb reverse tcp:$api_port -> $serial (local Supabase reachable from the device)"
    else
      echo "warning: adb reverse failed for $serial; the app may not reach the local Supabase on that device. Run: adb -s $serial reverse tcp:$api_port tcp:$api_port" >&2
    fi
  done
  return 0
}

# No device flag and no connected Android device (adb missing, failing or no `device` state): Flutter would
# find no supported target on Linux, so serve the web app (no browser is opened). With an Android device
# connected, Flutter picks it.
serve_default=false
if ! has_device_flag "$@"; then
  serials=""
  if adb=$(find_adb); then
    serials=$(list_android_serials "$adb")
  fi
  if [ -z "$serials" ]; then
    serve_default=true
    set -- -d web-server "$@"
  fi
fi

# Target is the Chrome device (passed as `-d chrome`): make sure Flutter can find a browser.
if [ "$(device_arg "$@")" = chrome ]; then
  setup_chrome
fi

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
  web_port=$(web_port_value "$@")
  if port_in_use "$web_port"; then
    echo "error: port $web_port is already in use on 127.0.0.1 (another dev server or app?). Stop that process, or choose another port: LOCAL_WEB_PORT=3001 mise run run-local (or pass --web-port=<port> after --). SITE_URL follows LOCAL_WEB_PORT, but supabase/config.toml only allow-lists http://127.0.0.1:3000 for auth redirects, so sign-in redirects need port 3000." >&2
    exit 1
  fi
  if [ "$serve_default" = true ]; then
    echo "run-local: no Android device connected, serving the web app (no browser is opened): open http://127.0.0.1:$web_port/ in your browser (pass -d <id> to choose another target)" >&2
  fi
fi

adb_reverse_android "$@"

ENV_FILE="$env_file" scripts/run_dev.sh "$@" ${extra[@]+"${extra[@]}"}
