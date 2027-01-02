-- S150: RLS of the tournament tables league_stages, league_groups, league_draws, league_group_teams and
-- bracket_nodes. Read: anon sees a public league only, a stranger the same, viewer, admin and owner see the
-- private league too. Write: the full matrix (insert, update, delete, truncate) runs for anon, viewer and owner;
-- stranger and admin run the stage update; the service role can write. The matches columns stage_id, group_id and
-- court are not client-writable (column privileges). Leagues: PRV (private, owner O, admin A, viewer V), PUB (public, owner O).
-- Every cell runs as the real database role with request.jwt.claims set and is rolled back.
begin;
create extension if not exists pgtap with schema extensions;
select plan(66);

create function pg_temp.attempt(p_role text, p_uid text, p_sql text)
returns text
language plpgsql
as $$
declare
  v_n bigint;
  v text := null;
begin
  perform set_config('request.jwt.claims',
    case when p_uid is null then json_build_object('role', p_role)::text
         else json_build_object('sub', p_uid, 'role', p_role)::text end, true);
  execute format('set local role %I', p_role);
  begin
    if p_sql ilike 'select%' then
      execute 'select count(*) from (' || p_sql || ') q' into v_n;
    else
      execute p_sql;
      get diagnostics v_n = row_count;
    end if;
    v := 'rows:' || v_n;
    raise exception 'rollback' using errcode = 'P0001';
  exception
    when sqlstate 'P0001' then
      if v is null then v := 'error:P0001'; end if;
    when others then
      v := 'error:' || sqlstate;
  end;
  execute 'reset role';
  return v;
end;
$$;

insert into auth.users (id, email) values
  ('15100000-0000-0000-0000-000000000001', 's150r-owner@test.io'),
  ('15100000-0000-0000-0000-000000000002', 's150r-admin@test.io'),
  ('15100000-0000-0000-0000-000000000003', 's150r-viewer@test.io'),
  ('15100000-0000-0000-0000-000000000004', 's150r-stranger@test.io');
insert into public.user_capabilities (user_id, capability, source) values
  ('15100000-0000-0000-0000-000000000001', 'organizer', 'granted');

insert into public.leagues (id, name, season_name, user_id, start_date, created_by, updated_by, is_public, status, format) values
  ('15100000-0000-0000-0000-0000000000a1', 'PRV', '2026', '15100000-0000-0000-0000-000000000001', now() + interval '30 days', '15100000-0000-0000-0000-000000000001', '15100000-0000-0000-0000-000000000001', false, 'PLANNED', 'groups_knockout'),
  ('15100000-0000-0000-0000-0000000000a2', 'PUB', '2026', '15100000-0000-0000-0000-000000000001', now() + interval '30 days', '15100000-0000-0000-0000-000000000001', '15100000-0000-0000-0000-000000000001', true, 'PLANNED', 'groups_knockout');
insert into public.league_members (league_id, user_id, role) values
  ('15100000-0000-0000-0000-0000000000a1', '15100000-0000-0000-0000-000000000002', 'admin'),
  ('15100000-0000-0000-0000-0000000000a1', '15100000-0000-0000-0000-000000000003', 'viewer');
insert into public.teams (id, league_id, name) values
  ('15100000-0000-0000-0000-0000000000b1', '15100000-0000-0000-0000-0000000000a1', 'T1'),
  ('15100000-0000-0000-0000-0000000000b2', '15100000-0000-0000-0000-0000000000a2', 'T2'),
  ('15100000-0000-0000-0000-0000000000b3', '15100000-0000-0000-0000-0000000000a1', 'T3');
insert into public.matches (league_id, home_team_id, away_team_id, scheduled_at) values
  ('15100000-0000-0000-0000-0000000000a1', '15100000-0000-0000-0000-0000000000b1', '15100000-0000-0000-0000-0000000000b3', now() + interval '5 days');
-- one full set per league (two stages, one group, one group team, one draw, one node): groups stage 1 (+ group, group team, draw), knockout stage 2 (+ node)
insert into public.league_stages (id, league_id, kind, position) values
  ('15100000-0000-0000-0000-0000000000c1', '15100000-0000-0000-0000-0000000000a1', 'groups', 1),
  ('15100000-0000-0000-0000-0000000000c2', '15100000-0000-0000-0000-0000000000a1', 'knockout', 2),
  ('15100000-0000-0000-0000-0000000000c3', '15100000-0000-0000-0000-0000000000a2', 'groups', 1),
  ('15100000-0000-0000-0000-0000000000c4', '15100000-0000-0000-0000-0000000000a2', 'knockout', 2);
insert into public.league_groups (id, stage_id, name, position) values
  ('15100000-0000-0000-0000-0000000000d1', '15100000-0000-0000-0000-0000000000c1', 'A', 1),
  ('15100000-0000-0000-0000-0000000000d2', '15100000-0000-0000-0000-0000000000c3', 'A', 1);
insert into public.league_group_teams (team_id, group_id) values
  ('15100000-0000-0000-0000-0000000000b1', '15100000-0000-0000-0000-0000000000d1'),
  ('15100000-0000-0000-0000-0000000000b2', '15100000-0000-0000-0000-0000000000d2');
insert into public.league_draws (stage_id, number, kind, options, result) values
  ('15100000-0000-0000-0000-0000000000c1', 1, 'groups', '{}', '{}'),
  ('15100000-0000-0000-0000-0000000000c3', 1, 'groups', '{}', '{}');
insert into public.bracket_nodes (stage_id, round, position, home_source, away_source) values
  ('15100000-0000-0000-0000-0000000000c2', 1, 1, 'seed:1', 'seed:2'),
  ('15100000-0000-0000-0000-0000000000c4', 1, 1, 'seed:1', 'seed:2');

create temp table actors (label text, uid text, dbrole text, sees_private boolean);
insert into actors values
  ('anon',     null,                                   'anon',          false),
  ('stranger', '15100000-0000-0000-0000-000000000004', 'authenticated', false),
  ('viewer',   '15100000-0000-0000-0000-000000000003', 'authenticated', true),
  ('admin',    '15100000-0000-0000-0000-000000000002', 'authenticated', true),
  ('owner',    '15100000-0000-0000-0000-000000000001', 'authenticated', true);

--
-- 1. read matrix: the public league row is always visible (1 row per table), the private one to members only
--
select is(pg_temp.attempt(a.dbrole, a.uid, 'select 1 from public.' || t.tbl),
  'rows:' || ((case when a.sees_private then 2 else 1 end) * (case when t.tbl = 'league_stages' then 2 else 1 end)),
  a.label || ' reads ' || t.tbl || ' (' || case when a.sees_private then 'public and private' else 'public only' end || ')')
from actors a
cross join (values ('league_stages'), ('league_groups'), ('league_draws'), ('league_group_teams'), ('bracket_nodes')) as t(tbl)
order by a.label, t.tbl;

--
-- 2. write matrix: insert, update, delete and truncate are refused for every client role
--
select is(pg_temp.attempt(a.dbrole, a.uid, w.sql), 'error:42501', a.label || ' cannot ' || w.what)
from actors a
cross join (values
  ('insert a stage', $w$insert into public.league_stages (league_id, kind, position) values ('15100000-0000-0000-0000-0000000000a1', 'knockout', 1)$w$),
  ('update a stage', $w$update public.league_stages set courts = 3$w$),
  ('delete a stage', $w$delete from public.league_stages$w$),
  ('insert a group', $w$insert into public.league_groups (stage_id, name, position) values ('15100000-0000-0000-0000-0000000000c1', 'B', 2)$w$),
  ('update a draw', $w$update public.league_draws set reset_reason = 'x'$w$),
  ('delete a node', $w$delete from public.bracket_nodes$w$),
  ('update a group team', $w$update public.league_group_teams set manual_rank = 1$w$),
  ('truncate nodes', $w$truncate public.bracket_nodes$w$)
) as w(what, sql)
where a.label in ('anon', 'viewer', 'owner');

select is(pg_temp.attempt(a.dbrole, a.uid, 'update public.league_stages set courts = 3'), 'error:42501', a.label || ' cannot update a stage')
from actors a where a.label in ('stranger', 'admin');

--
-- 3. catalogue: RLS on, only select policies, no write privileges, no truncate, references or trigger
--
select is((select count(*)::int from pg_class c where c.oid in ('public.league_stages'::regclass, 'public.league_groups'::regclass,
    'public.league_draws'::regclass, 'public.league_group_teams'::regclass, 'public.bracket_nodes'::regclass) and c.relrowsecurity), 5,
  'RLS is enabled on the five tournament tables');
select is((select count(*)::int from pg_policies where schemaname = 'public'
    and tablename in ('league_stages', 'league_groups', 'league_draws', 'league_group_teams', 'bracket_nodes') and cmd <> 'SELECT'), 0,
  'the tournament tables have no insert, update, delete or all policy');
select is((select count(*)::int from pg_policies where schemaname = 'public'
    and tablename in ('league_stages', 'league_groups', 'league_draws', 'league_group_teams', 'bracket_nodes') and cmd = 'SELECT'), 5,
  'one select policy per tournament table');
select is((select count(*)::int from unnest(array['league_stages', 'league_groups', 'league_draws', 'league_group_teams', 'bracket_nodes']) t
    cross join unnest(array['anon', 'authenticated']) r
    cross join unnest(array['INSERT', 'UPDATE', 'DELETE', 'TRUNCATE', 'REFERENCES', 'TRIGGER']) p
    where has_table_privilege(r, 'public.' || t, p)), 0,
  'anon and authenticated hold no write, truncate, references or trigger privilege on the tournament tables');
select is((select count(*)::int from unnest(array['league_stages', 'league_groups', 'league_draws', 'league_group_teams', 'bracket_nodes']) t
    cross join unnest(array['anon', 'authenticated']) r
    where has_table_privilege(r, 'public.' || t, 'SELECT')), 10, 'anon and authenticated can select the tournament tables');
select ok((select bool_and(has_table_privilege('service_role', 'public.' || t, 'INSERT') and has_table_privilege('service_role', 'public.' || t, 'UPDATE'))
    from unnest(array['league_stages', 'league_groups', 'league_draws', 'league_group_teams', 'bracket_nodes']) t),
  'the service role keeps write privileges (S151 RPCs and server code)');

--
-- 4. the guard functions
--
select is((select count(*)::int from pg_proc p where p.pronamespace = 'public'::regnamespace
    and p.proname in ('guard_league_format', 'guard_league_stage_shape', 'guard_league_draws_append_only', 'guard_league_group_team_league',
                      'guard_bracket_node_stage', 'guard_match_stage_consistency', 'guard_teams_tournament_freeze', 'guard_league_stage_delete')
    and p.prosecdef and p.proconfig = array['search_path=""']), 8,
  'the eight S150 guard functions are security definer with an empty search_path');
select is((select count(*)::int from pg_proc p where p.pronamespace = 'public'::regnamespace
    and p.proname in ('guard_league_format', 'guard_league_stage_shape', 'guard_league_draws_append_only', 'guard_league_group_team_league',
                      'guard_bracket_node_stage', 'guard_match_stage_consistency', 'guard_teams_tournament_freeze', 'guard_league_stage_delete')
    and (has_function_privilege('anon', p.oid, 'EXECUTE') or has_function_privilege('authenticated', p.oid, 'EXECUTE'))), 0,
  'no API role can execute the guard functions directly');

--
-- 5. matches: stage_id, group_id and court are not client-writable; every other column still is
--
select is((select count(*)::int from unnest(array['stage_id', 'group_id', 'court']) c
    cross join unnest(array['anon', 'authenticated']) r
    cross join unnest(array['INSERT', 'UPDATE']) p
    where has_column_privilege(r, 'public.matches', c, p)), 0,
  'anon and authenticated hold no INSERT or UPDATE privilege on matches.stage_id, group_id and court');
select is((select count(*)::int from unnest(array['anon', 'authenticated']) r
    cross join unnest(array['INSERT', 'UPDATE']) p
    where has_column_privilege(r, 'public.matches', 'scheduled_at', p) and has_column_privilege(r, 'public.matches', 'set_scores', p)), 4,
  'the other matches columns stay writable (schedule and result writes)');
select is(pg_temp.attempt('authenticated', '15100000-0000-0000-0000-000000000001',
  $w$insert into public.matches (league_id, home_team_id, away_team_id, scheduled_at, stage_id) values ('15100000-0000-0000-0000-0000000000a1', '15100000-0000-0000-0000-0000000000b1', '15100000-0000-0000-0000-0000000000b3', now(), '15100000-0000-0000-0000-0000000000c2')$w$),
  'error:42501', 'the owner cannot insert a match with a stage_id');
select is(pg_temp.attempt('authenticated', '15100000-0000-0000-0000-000000000001',
  $w$insert into public.matches (league_id, home_team_id, away_team_id, scheduled_at, court) values ('15100000-0000-0000-0000-0000000000a1', '15100000-0000-0000-0000-0000000000b1', '15100000-0000-0000-0000-0000000000b3', now(), 1)$w$),
  'error:42501', 'the owner cannot insert a match with a court');
select is(pg_temp.attempt('authenticated', '15100000-0000-0000-0000-000000000001',
  $w$insert into public.matches (league_id, home_team_id, away_team_id, scheduled_at) values ('15100000-0000-0000-0000-0000000000a1', '15100000-0000-0000-0000-0000000000b1', '15100000-0000-0000-0000-0000000000b3', now())$w$),
  'error:42501', 'the owner cannot insert a stage-less match into a tournament (S151 guard_tournament_match_insert)');
select is(pg_temp.attempt('authenticated', '15100000-0000-0000-0000-000000000001',
  $w$update public.matches set group_id = '15100000-0000-0000-0000-0000000000d1'$w$),
  'error:42501', 'the owner cannot update group_id');
select is(pg_temp.attempt('authenticated', '15100000-0000-0000-0000-000000000001',
  $w$update public.matches set scheduled_at = now() + interval '1 day'$w$),
  'rows:1', 'the owner still updates scheduled_at');

select * from finish();
rollback;
