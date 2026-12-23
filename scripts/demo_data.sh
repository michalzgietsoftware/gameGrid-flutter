#!/usr/bin/env bash
# Loads the DEV ONLY demo data (supabase/demo_data.sql) into the running local Supabase stack (S82).
# Prerequisite: the local stack is up (`mise run db-start`). Local only; the test project is loaded by test-demo-data.yml (S135).
# Usage: scripts/demo_data.sh   (mise run db-demo; mise run db-reset-demo does a db reset first)
# The SQL is piped into psql inside the DB container (docker exec), so no host psql is needed.
# The container name comes from supabase/config.toml project_id: supabase_db_<project_id>.
# Prints the demo accounts and how to run the app. Never prints keys or tokens.
set -euo pipefail
cd "$(git rev-parse --show-toplevel 2>/dev/null || echo "$(dirname "$0")/..")"

sql_file=supabase/demo_data.sql
config=supabase/config.toml

if ! command -v docker >/dev/null 2>&1; then
  echo "error: docker not found on PATH. Install and start Docker (the local Supabase stack runs in it)." >&2
  exit 1
fi
if ! command -v supabase >/dev/null 2>&1; then
  echo "error: supabase CLI not found on PATH. Install it (https://supabase.com/docs/guides/cli), then run: mise run db-start" >&2
  exit 1
fi
if [ ! -f "$sql_file" ]; then
  echo "error: $sql_file not found." >&2
  exit 1
fi

project_id=$(sed -n 's/^project_id[[:space:]]*=[[:space:]]*"\([^"]*\)".*/\1/p' "$config" | head -n1)
if [ -z "$project_id" ]; then
  echo "error: no project_id in $config." >&2
  exit 1
fi
container="supabase_db_${project_id}"

if ! docker ps --format '{{.Names}}' 2>/dev/null | grep -qx "$container"; then
  echo "error: local Supabase is not running (container $container is not up). Run: mise run db-start" >&2
  exit 1
fi

echo "demo-data: applying $sql_file to $container (dev only)" >&2
if ! docker exec -i "$container" psql -U postgres -d postgres -v ON_ERROR_STOP=1 -v demo_password=devpassword123 < "$sql_file"; then
  echo "error: applying the demo data failed (see the psql output above). The transaction was rolled back." >&2
  exit 1
fi

cat <<'EOF'

Demo data is loaded (local only). Sign in with one of these test accounts (password for all: devpassword123):
  demo-owner@example.com   12 leagues in all statuses, long names, public leagues, two archived (not listed)
  demo-empty@example.com   no leagues (empty state)
  dev-owner@example.com    three leagues from seed.sql (PLANNED, STARTED, FINISHED)

Run the app against the local stack:  mise run run-local
Note: public demo leagues break the pgTAP tests. Run `mise run db-reset` before `mise run db-test`.
EOF
