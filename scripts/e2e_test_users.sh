#!/usr/bin/env bash
# Helper for the e2e browser tests (S48): confirms or purges the e2e test users on the LOCAL Supabase stack.
# Only addresses matching e2e-<8 to 40 lowercase letters or digits>@example.test are touched. The same
# regex guards the email argument and the SQL, so no other row is read or written.
# Usage:
#   scripts/e2e_test_users.sh confirm <email>   mark one test address as confirmed and grant organizer and
#                                               team_owner (the local Auth config requires confirmation; called
#                                               by e2e/helpers/users.ts)
#   scripts/e2e_test_users.sh purge             delete the leagues, profiles and auth users of all e2e test
#                                               addresses (called by e2e/helpers/teardown.ts and run_e2e.sh)
# The SQL goes through `docker exec psql` in the DB container (container name from supabase/config.toml).
# Never prints keys or tokens. Never starts, stops or resets the stack, never runs a DDL statement.
set -euo pipefail
cd "$(git rev-parse --show-toplevel 2>/dev/null || echo "$(dirname "$0")/..")"

config=supabase/config.toml
# POSIX ERE, the same pattern as the SQL below. Keep the two in step.
pattern='^e2e-[a-z0-9]{8,40}@example\.test$'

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
      echo "error: refusing to confirm an address outside e2e-*@example.test." >&2
      exit 1
    fi
    docker exec -i "$container" psql -U postgres -d postgres -q -v ON_ERROR_STOP=1 -v email="$email" <<'SQL'
update auth.users
set email_confirmed_at = coalesce(email_confirmed_at, now())
where email = :'email'
  and email ~ '^e2e-[a-z0-9]{8,40}@example\.test$';
-- S137: e2e accounts create leagues and teams, so they hold organizer and team_owner (granted, idempotent)
insert into public.user_capabilities (user_id, capability, source)
select u.id, c.capability::public.user_capability, 'granted'
from auth.users u
cross join (values ('organizer'), ('team_owner')) as c(capability)
where u.email = :'email'
  and u.email ~ '^e2e-[a-z0-9]{8,40}@example\.test$'
on conflict (user_id, capability) do nothing;
SQL
    ;;
  purge)
    # Leagues first (their teams and matches cascade), then profiles (the archive trigger finds no
    # leagues left), then the auth rows. The pattern is the only filter.
    docker exec -i "$container" psql -U postgres -d postgres -q -v ON_ERROR_STOP=1 <<'SQL'
begin;
create temp table e2e_test_users on commit drop as
  select id from auth.users where email ~ '^e2e-[a-z0-9]{8,40}@example\.test$';
delete from leagues where user_id in (select id from e2e_test_users);
delete from profiles where id in (select id from e2e_test_users);
delete from auth.users where id in (select id from e2e_test_users);
commit;
SQL
    ;;
  *)
    echo "usage: scripts/e2e_test_users.sh confirm <email> | purge" >&2
    exit 2
    ;;
esac
