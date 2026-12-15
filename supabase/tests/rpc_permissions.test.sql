-- S57: permission matrix for the five league RPCs (generate_league_schedule, transition_league_status_safe,
-- anonymize_team, abort_live_match, create_referee_invite), one row per RPC and an outcome per actor:
-- anon, stranger (authenticated, no membership), viewer, admin, owner. Each cell runs as the real role with
-- request.jwt.claims set and is rolled back, so every cell starts from the same fixtures.
-- Leagues: P (private, PLANNED; owner O, admin A, viewer V), PUB (public, PLANNED; owner O).
-- Matches: MP (P, not started: invite target), MLIVE (P, started: abort target).
-- The referee role is not listed: it is a match-scoped role and has no league RPC right (docs/rbac.md).
begin;
create extension if not exists pgtap with schema extensions;

-- one scalar call as a database role; writes never persist. Returns ok:<value> or error:<SQLSTATE>.
create function pg_temp.call_as(p_role text, p_uid text, p_sql text)
returns text
language plpgsql
as $$
declare
  v text := null;
begin
  perform set_config('request.jwt.claims',
    case when p_uid is null then json_build_object('role', p_role)::text
         else json_build_object('sub', p_uid, 'role', p_role)::text end, true);
  execute format('set local role %I', p_role);
  begin
    execute 'select (' || p_sql || ')::text' into v;
    v := 'ok:' || coalesce(v, 'null');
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

insert into auth.users (id, email) values
  ('aaaaaaaa-0000-0000-0000-000000000001', 'rpcm-owner@test.io'),
  ('bbbbbbbb-0000-0000-0000-000000000002', 'rpcm-admin@test.io'),
  ('cccccccc-0000-0000-0000-000000000003', 'rpcm-viewer@test.io'),
  ('dddddddd-0000-0000-0000-000000000004', 'rpcm-stranger@test.io');

insert into public.leagues (id, name, season_name, user_id, start_date, created_by, updated_by, is_public, status) values
  ('11111111-1111-1111-1111-111111111111', 'P', '2026', 'aaaaaaaa-0000-0000-0000-000000000001', now() + interval '30 days', 'aaaaaaaa-0000-0000-0000-000000000001', 'aaaaaaaa-0000-0000-0000-000000000001', false, 'PLANNED'),
  ('33333333-3333-3333-3333-333333333333', 'PUB', '2026', 'aaaaaaaa-0000-0000-0000-000000000001', now() + interval '30 days', 'aaaaaaaa-0000-0000-0000-000000000001', 'aaaaaaaa-0000-0000-0000-000000000001', true, 'PLANNED');
insert into public.league_members (league_id, user_id, role) values
  ('11111111-1111-1111-1111-111111111111', 'bbbbbbbb-0000-0000-0000-000000000002', 'admin'),
  ('11111111-1111-1111-1111-111111111111', 'cccccccc-0000-0000-0000-000000000003', 'viewer');
insert into public.teams (id, league_id, name) values
  ('a1111111-1111-1111-1111-111111111111', '11111111-1111-1111-1111-111111111111', 'P1'),
  ('a2222222-2222-2222-2222-222222222222', '11111111-1111-1111-1111-111111111111', 'P2'),
  ('a5555555-5555-5555-5555-555555555555', '33333333-3333-3333-3333-333333333333', 'U1'),
  ('a6666666-6666-6666-6666-666666666666', '33333333-3333-3333-3333-333333333333', 'U2');
insert into public.matches (id, league_id, home_team_id, away_team_id, scheduled_at) values
  ('e1111111-1111-1111-1111-111111111111', '11111111-1111-1111-1111-111111111111', 'a1111111-1111-1111-1111-111111111111', 'a2222222-2222-2222-2222-222222222222', now() + interval '2 days'),
  ('e2222222-2222-2222-2222-222222222222', '11111111-1111-1111-1111-111111111111', 'a1111111-1111-1111-1111-111111111111', 'a2222222-2222-2222-2222-222222222222', now() + interval '3 days');
-- MLIVE is live: started_at is set through the referee RPC bypass (the superuser is not a client role)
select set_config('app.referee_rpc', 'on', true);
update public.matches set started_at = now() where id = 'e2222222-2222-2222-2222-222222222222';
select set_config('app.referee_rpc', 'off', true);

-- the actors, in the column order of the expected arrays below
create temp table actors (ord int, label text, uid text, dbrole text);
insert into actors values
  (1, 'anon',     null,                                   'anon'),
  (2, 'stranger', 'dddddddd-0000-0000-0000-000000000004', 'authenticated'),
  (3, 'viewer',   'cccccccc-0000-0000-0000-000000000003', 'authenticated'),
  (4, 'admin',    'bbbbbbbb-0000-0000-0000-000000000002', 'authenticated'),
  (5, 'owner',    'aaaaaaaa-0000-0000-0000-000000000001', 'authenticated');

-- the matrix: one row per RPC, expected outcome per actor (anon, stranger, viewer, admin, owner)
create temp table ops (id serial, rpc text, sql text, exp text[]);
insert into ops (rpc, sql, exp) values
('generate_league_schedule (P)',
  $q$select success from public.generate_league_schedule('11111111-1111-1111-1111-111111111111', '[{"home_team_id":"a1111111-1111-1111-1111-111111111111","away_team_id":"a2222222-2222-2222-2222-222222222222","scheduled_at":"2027-03-01T10:00:00Z"}]'::jsonb)$q$,
  array['error:42501', 'error:42501', 'error:42501', 'ok:true', 'ok:true']),
('generate_league_schedule (PUB)',
  $q$select success from public.generate_league_schedule('33333333-3333-3333-3333-333333333333', '[{"home_team_id":"a5555555-5555-5555-5555-555555555555","away_team_id":"a6666666-6666-6666-6666-666666666666","scheduled_at":"2027-03-01T10:00:00Z"}]'::jsonb)$q$,
  array['error:42501', 'error:42501', 'error:42501', 'error:42501', 'ok:true']),
('transition_league_status_safe (P to STARTED)',
  $q$select success from public.transition_league_status_safe('11111111-1111-1111-1111-111111111111', (select version from public.leagues where id = '11111111-1111-1111-1111-111111111111'), 'STARTED')$q$,
  array['error:42501', 'error:42501', 'error:42501', 'ok:true', 'ok:true']),
('transition_league_status_safe (PUB to STARTED)',
  $q$select success from public.transition_league_status_safe('33333333-3333-3333-3333-333333333333', (select version from public.leagues where id = '33333333-3333-3333-3333-333333333333'), 'STARTED')$q$,
  array['error:42501', 'error:42501', 'error:42501', 'error:42501', 'ok:true']),
('anonymize_team (P1)',
  $q$select 'done' from public.anonymize_team('a1111111-1111-1111-1111-111111111111')$q$,
  array['error:42501', 'error:42501', 'error:42501', 'ok:done', 'ok:done']),
('abort_live_match (MLIVE)',
  $q$select 'done' from public.abort_live_match('e2222222-2222-2222-2222-222222222222')$q$,
  array['error:42501', 'error:42501', 'error:42501', 'ok:done', 'ok:done']),
('create_referee_invite (MP)',
  $q$select (public.create_referee_invite('e1111111-1111-1111-1111-111111111111') ->> 'token') is not null$q$,
  array['error:42501', 'error:42501', 'error:42501', 'ok:true', 'ok:true']);

select plan((select count(*)::int from ops) * 5 + 1);

select is(pg_temp.call_as(a.dbrole, a.uid, o.sql), o.exp[a.ord], o.rpc || ' / ' || a.label)
from ops o cross join actors a
order by o.id, a.ord;

-- anon has no EXECUTE on the five RPCs (directly or through PUBLIC)
select ok(not bool_or(has_function_privilege('anon', p.oid, 'execute')), 'anon has no EXECUTE on the five league RPCs')
from pg_proc p
where p.pronamespace = 'public'::regnamespace
  and p.proname in ('generate_league_schedule', 'transition_league_status_safe', 'anonymize_team',
                    'abort_live_match', 'create_referee_invite');

select * from finish();
rollback;
