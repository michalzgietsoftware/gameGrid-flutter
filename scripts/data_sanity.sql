-- data_sanity.sql: READ-ONLY data report for the GameGrid database (S50).
--
-- Purpose: run before and after the frontend switch against the production project, then diff the two
-- outputs. Counts must be identical. No data is modified: every statement is a SELECT inside a read-only
-- transaction (begin read only ... rollback), so any accidental write fails with an error.
-- Emails and names are never printed, only counts.
--
-- How to run (production, through a read-only role or connection; the role needs SELECT on public and auth):
--   psql "$READONLY_DATABASE_URL" -v ON_ERROR_STOP=1 -At -F '|' -f scripts/data_sanity.sql > before.txt
--   ... switch the frontend ...
--   psql "$READONLY_DATABASE_URL" -v ON_ERROR_STOP=1 -At -F '|' -f scripts/data_sanity.sql > after.txt
--   diff before.txt after.txt
--
-- Output: one line per item, `section|item|count`, in a fixed order, then one `summary|...` line with the
-- same numbers and an md5 fingerprint of all detail lines, so one line can be compared first.
-- The transaction lines BEGIN and ROLLBACK are printed by psql too; they are the same in both runs.
--
-- Local check (dev stack only, read-only SQL):
--   docker exec -i supabase_db_gamegrid psql -U postgres -v ON_ERROR_STOP=1 -At -F '|' -f - < scripts/data_sanity.sql
--
-- started_at (S86) is read through to_jsonb() so the script also runs before the S86 migration is applied
-- to a database; the column is then absent and the count is 0.

begin read only;

with
detail as (
  select 10 as o, 'leagues' as section,
         'status=' || status::text || ' is_public=' || is_public::text || ' archived=' || (archived_at is not null)::text as item,
         count(*) as n
    from leagues
   group by status, is_public, (archived_at is not null)
  union all
  select 20, 'leagues', 'total', count(*) from leagues
  union all
  select 30, 'teams', 'total', count(*) from teams
  union all
  select 40, 'matches', 'status=' || status::text, count(*) from matches group by status
  union all
  select 45, 'matches', 'started_at_not_null', count(*)
    from matches m
   where (to_jsonb(m) ->> 'started_at') is not null
  union all
  select 50, 'orphans', 'teams_without_league',
         count(*) from teams t
   where not exists (select 1 from leagues l where l.id = t.league_id)
  union all
  select 51, 'orphans', 'matches_without_league',
         count(*) from matches m
   where not exists (select 1 from leagues l where l.id = m.league_id)
  union all
  select 52, 'orphans', 'matches_with_missing_team',
         count(*) from matches m
   where not exists (select 1 from teams t where t.id = m.home_team_id)
      or not exists (select 1 from teams t where t.id = m.away_team_id)
  union all
  select 53, 'orphans', 'matches_with_team_of_other_league',
         count(*) from matches m
    join teams h on h.id = m.home_team_id
    join teams a on a.id = m.away_team_id
   where h.league_id <> m.league_id or a.league_id <> m.league_id
  union all
  select 54, 'orphans', 'leagues_without_profile_owner',
         count(*) from leagues l
   where not exists (select 1 from profiles p where p.id = l.user_id)
  union all
  select 55, 'orphans', 'profiles_without_auth_user',
         count(*) from profiles p
   where not exists (select 1 from auth.users u where u.id = p.id)
  union all
  select 56, 'info', 'auth_users_without_profile',
         count(*) from auth.users u
   where not exists (select 1 from profiles p where p.id = u.id)
  union all
  select 57, 'info', 'leagues_owned_by_archive_user',
         count(*) from leagues l
   where l.user_id = '00000000-0000-0000-0000-000000000002'
  union all
  select 60, 'duplicates', 'auth_email_groups_case_insensitive',
         count(*) from (
           select lower(email) from auth.users
            where email is not null
            group by lower(email)
           having count(*) > 1
         ) d
),
ordered as (
  select o, section, item, n from detail
),
fingerprint as (
  select md5(coalesce(string_agg(section || '|' || item || '|' || n::text, E'\n' order by o, item), '')) as fp
    from ordered
)
select section, item, n
  from (
    select o, section, item, n from ordered
    union all
    select 99 as o, 'summary' as section,
           'leagues=' || (select count(*) from leagues)
           || ';public=' || (select count(*) from leagues where is_public)
           || ';archived=' || (select count(*) from leagues where archived_at is not null)
           || ';teams=' || (select count(*) from teams)
           || ';matches=' || (select count(*) from matches)
           || ';finished=' || (select count(*) from matches where status = 'FINISHED')
           || ';scheduled=' || (select count(*) from matches where status = 'SCHEDULED')
           || ';started=' || (select count(*) from matches m where (to_jsonb(m) ->> 'started_at') is not null)
           || ';orphans=' || (select coalesce(sum(n), 0) from ordered where section = 'orphans')
           || ';dup_email_groups=' || (select n from ordered where item = 'auth_email_groups_case_insensitive')
           || ';fingerprint=' || (select fp from fingerprint) as item,
           null::bigint as n
  ) out
 order by o, item;

rollback;
