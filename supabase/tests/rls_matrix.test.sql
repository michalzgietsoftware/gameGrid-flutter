-- S57: table-driven RLS permission matrix (docs/rbac.md) for the tables leagues, teams, matches,
-- match_result_log, match_referees, league_members and the league_standings view. Also the helper recursion
-- guard (S57 a) and the S54 profile deletion gaps (S57 b).
-- Actors: anon (no JWT sub), stranger (authenticated, no membership), viewer and admin (members of P and SL),
-- owner (creator of P, SL and PUB), referee (match_referees row on MS only).
-- Leagues: P (private, PLANNED), SL (private, STARTED), PUB (public, PLANNED).
-- Every cell runs as the real database role with request.jwt.claims set (pg_temp.attempt). Writes are rolled
-- back inside the cell, so each cell starts from the same fixtures. Rows: anon, stranger, viewer, admin, owner, referee.
begin;
create extension if not exists pgtap with schema extensions;

-- one attempt as a database role; writes never persist. Returns rows:N, ok:<value> or error:<SQLSTATE>.
create function pg_temp.attempt(p_mode text, p_role text, p_uid text, p_sql text)
returns text
language plpgsql
as $$
declare
  v text := null;
  v_n bigint;
begin
  perform set_config('request.jwt.claims',
    case when p_uid is null then json_build_object('role', p_role)::text
         else json_build_object('sub', p_uid, 'role', p_role)::text end, true);
  execute format('set local role %I', p_role);
  begin
    if p_mode = 'read' then
      execute 'select count(*) from (' || p_sql || ') as q' into v_n;
      v := 'rows:' || v_n;
    elsif p_mode = 'dml' then
      execute p_sql;
      get diagnostics v_n = row_count;
      v := 'rows:' || v_n;
    else
      execute 'select (' || p_sql || ')::text' into v;
      v := 'ok:' || coalesce(v, 'null');
    end if;
    raise exception 'matrix rollback' using errcode = 'P0001';
  exception
    when sqlstate 'P0001' then
      if v is null then
        v := 'error:P0001';
      end if;
    when others then
      v := 'error:' || sqlstate;
  end;
  execute 'reset role';
  return v;
end;
$$;

-- users: O owns P, SL, PUB; A is admin of P and SL; V is viewer of P and SL; D is a stranger; R is referee of MS
insert into auth.users (id, email) values
  ('aaaaaaaa-0000-0000-0000-000000000001', 'rm-owner@test.io'),
  ('bbbbbbbb-0000-0000-0000-000000000002', 'rm-admin@test.io'),
  ('cccccccc-0000-0000-0000-000000000003', 'rm-viewer@test.io'),
  ('dddddddd-0000-0000-0000-000000000004', 'rm-stranger@test.io'),
  ('eeeeeeee-0000-0000-0000-000000000005', 'rm-referee@test.io');
-- account roles (S137): granted by the owner, never by the app; the fixture creates leagues or teams as authenticated
insert into public.user_capabilities (user_id, capability, source) values
  ('aaaaaaaa-0000-0000-0000-000000000001', 'organizer', 'granted'),
  ('bbbbbbbb-0000-0000-0000-000000000002', 'organizer', 'granted'),
  ('cccccccc-0000-0000-0000-000000000003', 'organizer', 'granted'),
  ('dddddddd-0000-0000-0000-000000000004', 'organizer', 'granted'),
  ('eeeeeeee-0000-0000-0000-000000000005', 'organizer', 'granted');

-- fixtures as the superuser (no auth.uid(): the owner rows come from the insert trigger)
insert into public.leagues (id, name, season_name, user_id, start_date, created_by, updated_by, is_public, status) values
  ('11111111-1111-1111-1111-111111111111', 'P', '2026', 'aaaaaaaa-0000-0000-0000-000000000001', now() + interval '30 days', 'aaaaaaaa-0000-0000-0000-000000000001', 'aaaaaaaa-0000-0000-0000-000000000001', false, 'PLANNED'),
  ('22222222-2222-2222-2222-222222222222', 'SL', '2026', 'aaaaaaaa-0000-0000-0000-000000000001', now() - interval '30 days', 'aaaaaaaa-0000-0000-0000-000000000001', 'aaaaaaaa-0000-0000-0000-000000000001', false, 'STARTED'),
  ('33333333-3333-3333-3333-333333333333', 'PUB', '2026', 'aaaaaaaa-0000-0000-0000-000000000001', now() + interval '30 days', 'aaaaaaaa-0000-0000-0000-000000000001', 'aaaaaaaa-0000-0000-0000-000000000001', true, 'PLANNED');

insert into public.league_members (league_id, user_id, role) values
  ('11111111-1111-1111-1111-111111111111', 'bbbbbbbb-0000-0000-0000-000000000002', 'admin'),
  ('11111111-1111-1111-1111-111111111111', 'cccccccc-0000-0000-0000-000000000003', 'viewer'),
  ('22222222-2222-2222-2222-222222222222', 'bbbbbbbb-0000-0000-0000-000000000002', 'admin'),
  ('22222222-2222-2222-2222-222222222222', 'cccccccc-0000-0000-0000-000000000003', 'viewer');

insert into public.teams (id, league_id, name) values
  ('a1111111-1111-1111-1111-111111111111', '11111111-1111-1111-1111-111111111111', 'P1'),
  ('a2222222-2222-2222-2222-222222222222', '11111111-1111-1111-1111-111111111111', 'P2'),
  ('a7777777-7777-7777-7777-777777777777', '11111111-1111-1111-1111-111111111111', 'P3'),
  ('a5555555-5555-5555-5555-555555555555', '33333333-3333-3333-3333-333333333333', 'U1'),
  ('a6666666-6666-6666-6666-666666666666', '33333333-3333-3333-3333-333333333333', 'U2');

-- SL is STARTED, so the team guard (teams_guard_league_planned) refuses superuser inserts too: the two SL
-- teams are fixtures and are inserted with that trigger disabled (re-enabled before any matrix cell runs)
alter table public.teams disable trigger teams_guard_league_planned;
insert into public.teams (id, league_id, name) values
  ('a3333333-3333-3333-3333-333333333333', '22222222-2222-2222-2222-222222222222', 'S1'),
  ('a4444444-4444-4444-4444-444444444444', '22222222-2222-2222-2222-222222222222', 'S2');
alter table public.teams enable trigger teams_guard_league_planned;

insert into public.matches (id, league_id, home_team_id, away_team_id, scheduled_at) values
  ('e1111111-1111-1111-1111-111111111111', '11111111-1111-1111-1111-111111111111', 'a1111111-1111-1111-1111-111111111111', 'a2222222-2222-2222-2222-222222222222', now() + interval '2 days'),
  ('e2222222-2222-2222-2222-222222222222', '22222222-2222-2222-2222-222222222222', 'a3333333-3333-3333-3333-333333333333', 'a4444444-4444-4444-4444-444444444444', now() - interval '2 days'),
  ('e3333333-3333-3333-3333-333333333333', '33333333-3333-3333-3333-333333333333', 'a5555555-5555-5555-5555-555555555555', 'a6666666-6666-6666-6666-666666666666', now() + interval '2 days');

-- one logged result in P (trigger log_match_result_change writes match_result_log rows)
update public.matches set home_score = 3, away_score = 1 where id = 'e1111111-1111-1111-1111-111111111111';

-- referee R is assigned to MS (league SL, which R cannot read as a league member)
-- status set explicitly: the column default is pending since S63 (this assignment is confirmed)
insert into public.match_referees (match_id, referee_user_id, source, status)
  values ('e2222222-2222-2222-2222-222222222222', 'eeeeeeee-0000-0000-0000-000000000005', 'owner', 'confirmed');

-- the actors, in the column order of the expected arrays below
create temp table actors (ord int, label text, uid text, dbrole text);
insert into actors values
  (1, 'anon',     null,                                   'anon'),
  (2, 'stranger', 'dddddddd-0000-0000-0000-000000000004', 'authenticated'),
  (3, 'viewer',   'cccccccc-0000-0000-0000-000000000003', 'authenticated'),
  (4, 'admin',    'bbbbbbbb-0000-0000-0000-000000000002', 'authenticated'),
  (5, 'owner',    'aaaaaaaa-0000-0000-0000-000000000001', 'authenticated'),
  (6, 'referee',  'eeeeeeee-0000-0000-0000-000000000005', 'authenticated');

-- the matrix: one row per operation, expected outcome per actor (anon, stranger, viewer, admin, owner, referee)
create temp table ops (id serial, area text, op text, mode text, sql text, exp text[]);
insert into ops (area, op, mode, sql, exp) values
-- leagues
('leagues', 'select visible (P, SL, PUB)', 'read', $q$select id from public.leagues where id in ('11111111-1111-1111-1111-111111111111', '22222222-2222-2222-2222-222222222222', '33333333-3333-3333-3333-333333333333')$q$,
  array['rows:1', 'rows:1', 'rows:3', 'rows:3', 'rows:3', 'rows:1']),
('leagues', 'update name, private P', 'dml', $q$update public.leagues set name = name where id = '11111111-1111-1111-1111-111111111111'$q$,
  array['rows:0', 'rows:0', 'rows:0', 'rows:1', 'rows:1', 'rows:0']),
('leagues', 'update name, public PUB', 'dml', $q$update public.leagues set name = name where id = '33333333-3333-3333-3333-333333333333'$q$,
  array['rows:0', 'rows:0', 'rows:0', 'rows:0', 'rows:1', 'rows:0']),
('leagues', 'update archived_at (owner only)', 'dml', $q$update public.leagues set archived_at = now() where id = '11111111-1111-1111-1111-111111111111'$q$,
  array['rows:0', 'rows:0', 'rows:0', 'error:42501', 'rows:1', 'rows:0']),
('leagues', 'update user_id (creator immutable)', 'dml', $q$update public.leagues set user_id = 'bbbbbbbb-0000-0000-0000-000000000002' where id = '11111111-1111-1111-1111-111111111111'$q$,
  array['rows:0', 'rows:0', 'rows:0', 'error:42501', 'error:42501', 'rows:0']),
('leagues', 'delete P (owner only)', 'dml', $q$delete from public.leagues where id = '11111111-1111-1111-1111-111111111111'$q$,
  array['rows:0', 'rows:0', 'rows:0', 'rows:0', 'rows:1', 'rows:0']),
('leagues', 'insert own league (creator)', 'dml', $q$insert into public.leagues (id, name, season_name, user_id, start_date, created_by, updated_by, is_public, status) values ('f1111111-1111-1111-1111-111111111111', 'N', '2026', coalesce(auth.uid(), '00000000-0000-0000-0000-0000000000ff'::uuid), now() + interval '30 days', coalesce(auth.uid(), '00000000-0000-0000-0000-0000000000ff'::uuid), coalesce(auth.uid(), '00000000-0000-0000-0000-0000000000ff'::uuid), false, 'PLANNED')$q$,
  array['error:42501', 'rows:1', 'rows:1', 'rows:1', 'rows:1', 'rows:1']),
('leagues', 'insert league for another user', 'dml', $q$insert into public.leagues (id, name, season_name, user_id, start_date, created_by, updated_by, is_public, status) values ('f2222222-2222-2222-2222-222222222222', 'N', '2026', 'ffffffff-0000-0000-0000-0000000000ff', now() + interval '30 days', 'ffffffff-0000-0000-0000-0000000000ff', 'ffffffff-0000-0000-0000-0000000000ff', false, 'PLANNED')$q$,
  array['error:42501', 'error:42501', 'error:42501', 'error:42501', 'error:42501', 'error:42501']),
-- teams
('teams', 'select visible (P, SL, PUB teams)', 'read', $q$select id from public.teams where league_id in ('11111111-1111-1111-1111-111111111111', '22222222-2222-2222-2222-222222222222', '33333333-3333-3333-3333-333333333333')$q$,
  array['rows:2', 'rows:2', 'rows:7', 'rows:7', 'rows:7', 'rows:2']),
('teams', 'insert into P (PLANNED)', 'dml', $q$insert into public.teams (id, league_id, name) values ('b1111111-1111-1111-1111-111111111111', '11111111-1111-1111-1111-111111111111', 'N')$q$,
  array['error:42501', 'error:42501', 'error:42501', 'rows:1', 'rows:1', 'error:42501']),
('teams', 'insert into SL (STARTED, guard)', 'dml', $q$insert into public.teams (id, league_id, name) values ('b2222222-2222-2222-2222-222222222222', '22222222-2222-2222-2222-222222222222', 'N')$q$,
  array['error:42501', 'error:42501', 'error:42501', 'error:42501', 'error:42501', 'error:42501']),
('teams', 'update name in P (PLANNED)', 'dml', $q$update public.teams set name = name where id = 'a1111111-1111-1111-1111-111111111111'$q$,
  array['rows:0', 'rows:0', 'rows:0', 'rows:1', 'rows:1', 'rows:0']),
('teams', 'update name in SL (STARTED, guard)', 'dml', $q$update public.teams set name = name where id = 'a3333333-3333-3333-3333-333333333333'$q$,
  array['rows:0', 'rows:0', 'rows:0', 'error:42501', 'error:42501', 'rows:0']),
('teams', 'delete from P (PLANNED)', 'dml', $q$delete from public.teams where id = 'a7777777-7777-7777-7777-777777777777'$q$,
  array['rows:0', 'rows:0', 'rows:0', 'rows:1', 'rows:1', 'rows:0']),
('teams', 'delete from SL (STARTED, guard)', 'dml', $q$delete from public.teams where id = 'a4444444-4444-4444-4444-444444444444'$q$,
  array['rows:0', 'rows:0', 'rows:0', 'error:42501', 'error:42501', 'rows:0']),
('teams', 'move team from P to SL', 'dml', $q$update public.teams set league_id = '22222222-2222-2222-2222-222222222222' where id = 'a1111111-1111-1111-1111-111111111111'$q$,
  array['rows:0', 'rows:0', 'rows:0', 'error:42501', 'error:42501', 'rows:0']),
-- matches
('matches', 'select visible (MP, MS, MU)', 'read', $q$select id from public.matches where id in ('e1111111-1111-1111-1111-111111111111', 'e2222222-2222-2222-2222-222222222222', 'e3333333-3333-3333-3333-333333333333')$q$,
  array['rows:1', 'rows:1', 'rows:3', 'rows:3', 'rows:3', 'rows:2']),
('matches', 'insert into P (own teams)', 'dml', $q$insert into public.matches (id, league_id, home_team_id, away_team_id, scheduled_at) values ('e4444444-4444-4444-4444-444444444444', '11111111-1111-1111-1111-111111111111', 'a1111111-1111-1111-1111-111111111111', 'a2222222-2222-2222-2222-222222222222', now() + interval '5 days')$q$,
  array['error:42501', 'error:42501', 'error:42501', 'rows:1', 'rows:1', 'error:42501']),
('matches', 'insert into P with a team of SL', 'dml', $q$insert into public.matches (id, league_id, home_team_id, away_team_id, scheduled_at) values ('e5555555-5555-5555-5555-555555555555', '11111111-1111-1111-1111-111111111111', 'a1111111-1111-1111-1111-111111111111', 'a3333333-3333-3333-3333-333333333333', now() + interval '5 days')$q$,
  array['error:42501', 'error:42501', 'error:42501', 'error:42501', 'error:42501', 'error:42501']),
('matches', 'update schedule in P', 'dml', $q$update public.matches set scheduled_at = now() + interval '1 day' where id = 'e1111111-1111-1111-1111-111111111111'$q$,
  array['rows:0', 'rows:0', 'rows:0', 'rows:1', 'rows:1', 'rows:0']),
('matches', 'update schedule in SL (referee has no update)', 'dml', $q$update public.matches set scheduled_at = now() + interval '1 day' where id = 'e2222222-2222-2222-2222-222222222222'$q$,
  array['rows:0', 'rows:0', 'rows:0', 'rows:1', 'rows:1', 'rows:0']),
('matches', 'move away team of P to SL', 'dml', $q$update public.matches set away_team_id = 'a3333333-3333-3333-3333-333333333333' where id = 'e1111111-1111-1111-1111-111111111111'$q$,
  array['rows:0', 'rows:0', 'rows:0', 'error:42501', 'error:42501', 'rows:0']),
('matches', 'delete from P', 'dml', $q$delete from public.matches where id = 'e1111111-1111-1111-1111-111111111111'$q$,
  array['rows:0', 'rows:0', 'rows:0', 'rows:1', 'rows:1', 'rows:0']),
-- match_referees
('match_referees', 'select assignment of MS', 'read', $q$select match_id from public.match_referees where match_id = 'e2222222-2222-2222-2222-222222222222'$q$,
  array['error:42501', 'rows:0', 'rows:0', 'rows:1', 'rows:1', 'rows:1']),
-- S63: no delete privilege for any client (unassign sets revoked; history is kept)
('match_referees', 'delete assignment of MS (owner or admin of the league)', 'dml', $q$delete from public.match_referees where match_id = 'e2222222-2222-2222-2222-222222222222'$q$,
  array['error:42501', 'error:42501', 'error:42501', 'error:42501', 'error:42501', 'error:42501']),
('match_referees', 'insert assignment', 'dml', $q$insert into public.match_referees (match_id, referee_user_id, source) select match_id, referee_user_id, source from public.match_referees where false$q$,
  array['error:42501', 'error:42501', 'error:42501', 'error:42501', 'error:42501', 'error:42501']),
('match_referees', 'update assignment', 'dml', $q$update public.match_referees set source = source$q$,
  array['error:42501', 'error:42501', 'error:42501', 'error:42501', 'error:42501', 'error:42501']),
-- match_result_log (append-only, written by the trigger; read by owner and admin)
('match_result_log', 'select log of P', 'read', $q$select id from public.match_result_log where league_id = '11111111-1111-1111-1111-111111111111'$q$,
  array['error:42501', 'rows:0', 'rows:0', 'rows:1', 'rows:1', 'rows:0']),
('match_result_log', 'insert log row', 'dml', $q$insert into public.match_result_log select * from public.match_result_log where false$q$,
  array['error:42501', 'error:42501', 'error:42501', 'error:42501', 'error:42501', 'error:42501']),
('match_result_log', 'update log row', 'dml', $q$update public.match_result_log set kind = kind$q$,
  array['error:42501', 'error:42501', 'error:42501', 'error:42501', 'error:42501', 'error:42501']),
('match_result_log', 'delete log row', 'dml', $q$delete from public.match_result_log$q$,
  array['error:42501', 'error:42501', 'error:42501', 'error:42501', 'error:42501', 'error:42501']),
-- league_members (own rows for everyone; owner and admin read the whole league; no write for clients)
('league_members', 'select members of P', 'read', $q$select user_id from public.league_members where league_id = '11111111-1111-1111-1111-111111111111'$q$,
  array['error:42501', 'rows:0', 'rows:1', 'rows:3', 'rows:3', 'rows:0']),
('league_members', 'insert membership', 'dml', $q$insert into public.league_members select * from public.league_members where false$q$,
  array['error:42501', 'error:42501', 'error:42501', 'error:42501', 'error:42501', 'error:42501']),
('league_members', 'update membership role', 'dml', $q$update public.league_members set role = role$q$,
  array['error:42501', 'error:42501', 'error:42501', 'error:42501', 'error:42501', 'error:42501']),
('league_members', 'delete membership', 'dml', $q$delete from public.league_members$q$,
  array['error:42501', 'error:42501', 'error:42501', 'error:42501', 'error:42501', 'error:42501']),
-- league_standings (security invoker: follows teams, matches and leagues RLS)
('league_standings', 'select standings of P', 'read', $q$select team_id from public.league_standings where league_id = '11111111-1111-1111-1111-111111111111'$q$,
  array['rows:0', 'rows:0', 'rows:3', 'rows:3', 'rows:3', 'rows:0']),
('league_standings', 'select standings of PUB', 'read', $q$select team_id from public.league_standings where league_id = '33333333-3333-3333-3333-333333333333'$q$,
  array['rows:2', 'rows:2', 'rows:2', 'rows:2', 'rows:2', 'rows:2']);

select plan((select count(*)::int from ops) * 6 + 53);

-- matrix: every role x table x operation cell
select is(pg_temp.attempt(o.mode, a.dbrole, a.uid, o.sql), o.exp[a.ord], o.area || ' / ' || o.op || ' / ' || a.label)
from ops o cross join actors a
order by o.id, a.ord;

-- policy catalogue: each expected policy exists with its command, and no unexpected policy was added
create temp table expected_policies (tbl text, pol text, cmd text);
insert into expected_policies values
  ('leagues', 'leagues_select', 'SELECT'), ('leagues', 'leagues_insert', 'INSERT'),
  ('leagues', 'leagues_update', 'UPDATE'), ('leagues', 'leagues_delete', 'DELETE'),
  ('teams', 'teams_select', 'SELECT'), ('teams', 'teams_insert', 'INSERT'),
  ('teams', 'teams_update', 'UPDATE'), ('teams', 'teams_delete', 'DELETE'),
  ('matches', 'matches_select', 'SELECT'), ('matches', 'matches_select_assigned', 'SELECT'),
  ('matches', 'matches_insert', 'INSERT'), ('matches', 'matches_update', 'UPDATE'), ('matches', 'matches_delete', 'DELETE'),
  ('match_result_log', 'match_result_log_select', 'SELECT'),
  ('match_referees', 'match_referees_select_self', 'SELECT'), ('match_referees', 'match_referees_select_owner', 'SELECT'),
  ('league_members', 'league_members_select_own', 'SELECT'), ('league_members', 'league_members_select_admin', 'SELECT');

select ok(exists (select 1 from pg_policies p
                  where p.schemaname = 'public' and p.tablename = e.tbl and p.policyname = e.pol and p.cmd = e.cmd),
  'policy ' || e.pol || ' (' || e.cmd || ') exists on ' || e.tbl)
from expected_policies e;

select is((select count(*)::int from pg_policies where schemaname = 'public' and tablename = c.tbl), c.n,
  'policy count on ' || c.tbl || ' (no policy dropped or added silently)')
from (values ('leagues', 4), ('teams', 4), ('matches', 5), ('match_result_log', 1),
             ('match_referees', 2), ('league_members', 2)) as c(tbl, n);

select ok(r.relrowsecurity, 'RLS enabled on ' || r.relname)
from pg_class r join pg_namespace n on n.oid = r.relnamespace
where n.nspname = 'public' and r.relname in ('leagues', 'teams', 'matches', 'match_result_log', 'match_referees', 'league_members');

select ok(coalesce(c.reloptions, '{}') @> array['security_invoker=true'], 'league_standings is security_invoker')
from pg_class c where c.oid = 'public.league_standings'::regclass;

-- (a) the helper recursion guard: the helpers must stay security definer, or the league_members policy recurses
select ok((select bool_and(p.prosecdef) from pg_proc p where p.oid in (
  'public.is_league_member(uuid)'::regprocedure, 'public.league_role(uuid)'::regprocedure,
  'public.has_league_role(uuid,public.league_role[])'::regprocedure)),
  'S57 (a): is_league_member, league_role and has_league_role are security definer');
select ok((select bool_and(coalesce(p.proconfig, '{}') @> array['search_path=""']) from pg_proc p where p.oid in (
  'public.is_league_member(uuid)'::regprocedure, 'public.league_role(uuid)'::regprocedure,
  'public.has_league_role(uuid,public.league_role[])'::regprocedure)),
  'S57 (a): the three helpers pin an empty search_path');
select is(pg_temp.attempt('read', 'authenticated', 'bbbbbbbb-0000-0000-0000-000000000002',
  $q$select user_id from public.league_members where league_id = '11111111-1111-1111-1111-111111111111'$q$), 'rows:3',
  'S57 (a): admin reads the three rows of P through league_members_select_admin (helper inside a league_members policy, no recursion)');
-- mutation check: without security definer the same read recurses into league_members RLS (42P17)
savepoint helpers_invoker;
alter function public.is_league_member(uuid) security invoker;
alter function public.league_role(uuid) security invoker;
alter function public.has_league_role(uuid, public.league_role[]) security invoker;
select ok(pg_temp.attempt('read', 'authenticated', 'bbbbbbbb-0000-0000-0000-000000000002',
  $q$select user_id from public.league_members where league_id = '11111111-1111-1111-1111-111111111111'$q$) like 'error:%',
  'S57 (a): mutation check, security invoker helpers make the same read fail (recursion, 54001 stack depth here), so the test catches a lost security definer');
rollback to savepoint helpers_invoker;
select ok((select bool_and(p.prosecdef) from pg_proc p where p.oid in (
  'public.is_league_member(uuid)'::regprocedure, 'public.league_role(uuid)'::regprocedure,
  'public.has_league_role(uuid,public.league_role[])'::regprocedure)),
  'S57 (a): security definer is back after the mutation check');

-- S120: TRUNCATE is revoked from anon and authenticated (migration 20261214160000). TRUNCATE is not subject to RLS.
-- catalogue check over every relation in public (tables, partitioned tables, views, materialised views, foreign tables)
select ok((select count(*) from pg_class c join pg_namespace n on n.oid = c.relnamespace
  where n.nspname = 'public' and c.relkind in ('r', 'p', 'v', 'm', 'f')) >= 6,
  'S120: the catalogue check sees the public relations (non-empty, so the next assertion is not vacuous)');
select is(
  (select count(*)::int from pg_class c join pg_namespace n on n.oid = c.relnamespace
    where n.nspname = 'public' and c.relkind in ('r', 'p', 'v', 'm', 'f')
      and (has_table_privilege('anon', c.oid, 'TRUNCATE') or has_table_privilege('authenticated', c.oid, 'TRUNCATE'))),
  0, 'S120: no relation in public grants TRUNCATE to anon or authenticated (catalogue)');
-- named relations, including profiles and the league_standings view
select is(
  array(select rel || ' ' || role from unnest(array['public.leagues', 'public.teams', 'public.matches', 'public.profiles', 'public.league_standings']) as rel
    cross join unnest(array['anon', 'authenticated']) as role
    where has_table_privilege(role, rel, 'TRUNCATE') order by 1),
  array[]::text[], 'S120: anon and authenticated have no TRUNCATE on leagues, teams, matches, profiles and league_standings');
-- default privileges: a table created by postgres after the migration grants no TRUNCATE to the API roles
-- (created and rolled back inside this transaction; the other two are rolled back with it)
savepoint s120_default;
create table public.s120_probe (id int);
select ok(not has_table_privilege('anon', 'public.s120_probe', 'TRUNCATE') and not has_table_privilege('authenticated', 'public.s120_probe', 'TRUNCATE'),
  'S120: a table created after the migration grants no TRUNCATE to anon or authenticated (default privileges)');
select ok(has_table_privilege('service_role', 'public.s120_probe', 'TRUNCATE'),
  'S120: service_role keeps TRUNCATE on a table created after the migration');
select lives_ok('truncate public.s120_probe', 'S120: postgres (fixture cleanup) can still TRUNCATE a table created after the migration');
rollback to savepoint s120_default;
-- service_role keeps TRUNCATE on every existing relation (only anon and authenticated were revoked; postgres owns them)
select is(
  (select count(*)::int from pg_class c join pg_namespace n on n.oid = c.relnamespace
    where n.nspname = 'public' and c.relkind in ('r', 'p', 'v', 'm', 'f')
      and not has_table_privilege('service_role', c.oid, 'TRUNCATE')),
  0, 'S120: service_role keeps TRUNCATE on every relation in public');
-- REFERENCES and TRIGGER are revoked from the API roles on every relation in public too
select is(
  (select count(*)::int from pg_class c join pg_namespace n on n.oid = c.relnamespace
    where n.nspname = 'public' and c.relkind in ('r', 'p', 'v', 'm', 'f')
      and (has_table_privilege('anon', c.oid, 'REFERENCES') or has_table_privilege('authenticated', c.oid, 'REFERENCES')
        or has_table_privilege('anon', c.oid, 'TRIGGER') or has_table_privilege('authenticated', c.oid, 'TRIGGER'))),
  0, 'S120: anon and authenticated have no REFERENCES or TRIGGER on any relation in public');

-- (b) S54 gaps in handle_profile_deletion. X owns LX and LX2 (no membership of the archive user yet); Y is a viewer of P.
insert into auth.users (id, email) values
  ('77777777-0000-0000-0000-000000000007', 'rm-x@test.io'),
  ('88888888-0000-0000-0000-000000000008', 'rm-y@test.io');
insert into public.leagues (id, name, season_name, user_id, start_date, created_by, updated_by, is_public, status) values
  ('66666666-0000-0000-0000-000000000001', 'LX', '2026', '77777777-0000-0000-0000-000000000007', now() + interval '30 days', '77777777-0000-0000-0000-000000000007', '77777777-0000-0000-0000-000000000007', false, 'PLANNED'),
  ('66666666-0000-0000-0000-000000000002', 'LX2', '2026', '77777777-0000-0000-0000-000000000007', now() + interval '30 days', '77777777-0000-0000-0000-000000000007', '77777777-0000-0000-0000-000000000007', false, 'PLANNED');
insert into public.league_members (league_id, user_id, role) values
  ('11111111-1111-1111-1111-111111111111', '88888888-0000-0000-0000-000000000008', 'viewer');

-- archive user missing: the guard in handle_profile_deletion skips the hand-over. The leagues still reference X,
-- so the profile delete is refused by the foreign key and nothing moves. Y (no leagues) is deleted and loses its row.
savepoint archive_gone;
delete from auth.users where id = '00000000-0000-0000-0000-000000000002';
select throws_ok($$ delete from public.profiles where id = '77777777-0000-0000-0000-000000000007' $$, '23503', null,
  'S57 (b): archive user missing, deleting a profile that still owns leagues is refused by the foreign key');
select is((select count(*)::int from public.leagues where user_id = '77777777-0000-0000-0000-000000000007'), 2,
  'S57 (b): the refused deletion leaves both leagues of X with X');
select lives_ok($$ delete from public.profiles where id = '88888888-0000-0000-0000-000000000008' $$,
  'S57 (b): archive user missing, a profile without leagues is deleted');
select is((select count(*)::int from public.league_members where user_id = '88888888-0000-0000-0000-000000000008'), 0,
  'S57 (b): the membership of that profile is removed without the archive user');
rollback to savepoint archive_gone;

-- archive user present, and it holds a stale non-owner row in LX2 that the hand-over must replace
insert into public.league_members (league_id, user_id, role) values
  ('66666666-0000-0000-0000-000000000002', '00000000-0000-0000-0000-000000000002', 'viewer');
select lives_ok($$ delete from public.profiles where id = '77777777-0000-0000-0000-000000000007' $$,
  'S57 (b): archive user present, deleting the owner profile hands over both leagues');
select is((select user_id::text from public.leagues where id = '66666666-0000-0000-0000-000000000001'), '00000000-0000-0000-0000-000000000002',
  'S57 (b): LX belongs to the archive user after the hand-over');
select is((select role::text from public.league_members where league_id = '66666666-0000-0000-0000-000000000002' and user_id = '00000000-0000-0000-0000-000000000002'),
  'owner', 'S57 (b): the stale archive viewer row of LX2 is replaced by the owner row');
select is((select count(*)::int from public.league_members where league_id = '66666666-0000-0000-0000-000000000002' and user_id = '00000000-0000-0000-0000-000000000002'), 1,
  'S57 (b): exactly one archive row in LX2 after the replacement');
select is((select count(*)::int from public.league_members where user_id = '77777777-0000-0000-0000-000000000007'), 0,
  'S57 (b): no membership row is left with the deleted owner');

select * from finish();
rollback;
