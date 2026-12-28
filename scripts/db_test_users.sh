#!/usr/bin/env bash
# Helper for the DB integration tests (S49): confirms or purges the test users on the LOCAL Supabase stack.
# Only addresses matching s49-*@example.test are touched; no other row is read or written.
# Usage:
#   scripts/db_test_users.sh confirm <email>   mark one test address as confirmed and grant organizer and
#                                              team_owner (the local Auth config requires confirmation; called by
#                                              integration_test_db)
#   scripts/db_test_users.sh grant <email> referee   grant one account role (referee only) to one test address
#   scripts/db_test_users.sh purge             delete the leagues, profiles and auth users of all test
#                                              addresses (called by scripts/run_db_tests.sh on exit)
# The SQL goes through `docker exec psql` in the DB container (container name from supabase/config.toml).
# Never prints keys or tokens. Never starts, stops or resets the stack.
set -euo pipefail
cd "$(git rev-parse --show-toplevel 2>/dev/null || echo "$(dirname "$0")/..")"

config=supabase/config.toml
pattern='^s49-[a-z0-9-]+@example\.test$'

project_id=$(sed -n 's/^project_id[[:space:]]*=[[:space:]]*"\([^"]*\)".*/\1/p' "$config" | head -n1)
if [ -z "$project_id" ]; then
  echo "error: no project_id in $config." >&2
  exit 1
fi
container="supabase_db_${project_id}"

if ! docker ps --format '{{.Names}}' 2>/dev/null | grep -qx "$container"; then
  echo "error: local Supabase is not running (container $container is not up)." >&2
  exit 1
fi

case "${1:-}" in
  confirm)
    email=${2:-}
    if ! printf '%s\n' "$email" | grep -Eq "$pattern"; then
      echo "error: refusing to confirm an address outside s49-*@example.test." >&2
      exit 1
    fi
    docker exec -i "$container" psql -U postgres -d postgres -q -v ON_ERROR_STOP=1 -v email="$email" <<'SQL'
update auth.users
set email_confirmed_at = coalesce(email_confirmed_at, now())
where email = :'email';
-- S137: test accounts create leagues and teams, so they hold organizer and team_owner (granted, idempotent)
insert into public.user_capabilities (user_id, capability, source)
select u.id, c.capability::public.user_capability, 'granted'
from auth.users u
cross join (values ('organizer'), ('team_owner')) as c(capability)
where u.email = :'email'
on conflict (user_id, capability) do nothing;
SQL
    ;;
  grant)
    email=${2:-}
    role=${3:-}
    if ! printf '%s
' "$email" | grep -Eq "$pattern"; then
      echo "error: refusing to grant a role to an address outside s49-*@example.test." >&2
      exit 1
    fi
    if [ "$role" != "referee" ]; then
      echo "error: only the referee role can be granted by this script (organizer and team_owner come with confirm)." >&2
      exit 1
    fi
    docker exec -i "$container" psql -U postgres -d postgres -q -v ON_ERROR_STOP=1 -v email="$email" -v role="$role" <<'SQL'
insert into public.user_capabilities (user_id, capability, source)
select u.id, :'role'::public.user_capability, 'granted'
from auth.users u
where u.email = :'email'
on conflict (user_id, capability) do nothing;
SQL
    ;;
  purge)
    # Leagues first (their teams and matches cascade), then profiles (the archive trigger finds no
    # leagues left), then the auth rows. The pattern is the only filter.
    docker exec -i "$container" psql -U postgres -d postgres -q -v ON_ERROR_STOP=1 <<'SQL'
begin;
create temp table s49_test_users on commit drop as
  select id from auth.users where email ~ '^s49-[a-z0-9-]+@example\.test$';
delete from leagues where user_id in (select id from s49_test_users);
delete from profiles where id in (select id from s49_test_users);
delete from auth.users where id in (select id from s49_test_users);
commit;
SQL
    ;;
  *)
    echo "usage: scripts/db_test_users.sh confirm <email> | grant <email> referee | purge" >&2
    exit 2
    ;;
esac
