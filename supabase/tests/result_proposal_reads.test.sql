-- pgTAP: S107 read side of the result proposals (migration 20261222150000_result_proposal_reads.sql).
-- Users: O owner, A admin, R referee (submitted the proposal), S stranger, N anon.
-- League L1 is private, L2 is public (match M4 with a pending proposal, M5 without one).
begin;
create extension if not exists pgtap with schema extensions;
select plan(20);

create function pg_temp.as_user(p_uid uuid)
returns void
language plpgsql
as $$
begin
  perform set_config('request.jwt.claims', json_build_object('sub', p_uid, 'role', 'authenticated')::text, true);
  execute 'set local role authenticated';
end;
$$;

create function pg_temp.as_anon()
returns void
language plpgsql
as $$
begin
  perform set_config('request.jwt.claims', json_build_object('role', 'anon')::text, true);
  execute 'set local role anon';
end;
$$;

create function pg_temp.as_postgres()
returns void
language plpgsql
as $$
begin
  execute 'reset role';
  perform set_config('request.jwt.claims', '', true);
end;
$$;

insert into auth.users (id, email) values
  ('a7000000-0000-0000-0000-000000000001', 'owner@reads.test.io'),
  ('a7000000-0000-0000-0000-000000000002', 'admin@reads.test.io'),
  ('a7000000-0000-0000-0000-000000000003', 'referee@reads.test.io'),
  ('a7000000-0000-0000-0000-000000000004', 'stranger@reads.test.io');

insert into public.profiles (id, full_name, created_by, updated_by) values
  ('a7000000-0000-0000-0000-000000000003', 'Ref Eree', 'a7000000-0000-0000-0000-000000000001', 'a7000000-0000-0000-0000-000000000001')
on conflict (id) do update set full_name = excluded.full_name;

insert into public.leagues (id, name, season_name, user_id, start_date, created_by, updated_by, is_public) values
  ('a7100000-0000-0000-0000-000000000001', 'Reads Private', '2027', 'a7000000-0000-0000-0000-000000000001', now() + interval '30 days', 'a7000000-0000-0000-0000-000000000001', 'a7000000-0000-0000-0000-000000000001', false),
  ('a7100000-0000-0000-0000-000000000002', 'Reads Public', '2027', 'a7000000-0000-0000-0000-000000000001', now() + interval '30 days', 'a7000000-0000-0000-0000-000000000001', 'a7000000-0000-0000-0000-000000000001', true);

insert into public.league_members (league_id, user_id, role) values
  ('a7100000-0000-0000-0000-000000000001', 'a7000000-0000-0000-0000-000000000002', 'admin');

insert into public.teams (id, league_id, name) values
  ('a7200000-0000-0000-0000-000000000001', 'a7100000-0000-0000-0000-000000000001', 'Alpha'),
  ('a7200000-0000-0000-0000-000000000002', 'a7100000-0000-0000-0000-000000000001', 'Bravo'),
  ('a7200000-0000-0000-0000-000000000003', 'a7100000-0000-0000-0000-000000000002', 'Charlie'),
  ('a7200000-0000-0000-0000-000000000004', 'a7100000-0000-0000-0000-000000000002', 'Delta');

insert into public.matches (id, league_id, home_team_id, away_team_id, scheduled_at) values
  ('a7300000-0000-0000-0000-000000000001', 'a7100000-0000-0000-0000-000000000001', 'a7200000-0000-0000-0000-000000000001', 'a7200000-0000-0000-0000-000000000002', now() + interval '2 days'),
  ('a7300000-0000-0000-0000-000000000002', 'a7100000-0000-0000-0000-000000000002', 'a7200000-0000-0000-0000-000000000003', 'a7200000-0000-0000-0000-000000000004', now() + interval '2 days'),
  ('a7300000-0000-0000-0000-000000000003', 'a7100000-0000-0000-0000-000000000002', 'a7200000-0000-0000-0000-000000000003', 'a7200000-0000-0000-0000-000000000004', now() + interval '3 days');

-- proposals are written by the S65 path in a real flow; here as the postgres owner (no client write exists)
insert into public.match_result_proposals (match_id, home_score, away_score, set_scores, submitted_by, status) values
  ('a7300000-0000-0000-0000-000000000001', 3, 0, '{"sets":[{"home":25,"away":20},{"home":25,"away":22},{"home":25,"away":18}]}', 'a7000000-0000-0000-0000-000000000003', 'pending'),
  ('a7300000-0000-0000-0000-000000000002', 3, 1, '{"sets":[{"home":25,"away":20},{"home":25,"away":22},{"home":20,"away":25},{"home":25,"away":18}]}', 'a7000000-0000-0000-0000-000000000003', 'pending');

-- 1-4: owner and admin read the pending proposal with the referee's name
select pg_temp.as_user('a7000000-0000-0000-0000-000000000001');
select is((select count(*)::int from public.get_result_proposal('a7300000-0000-0000-0000-000000000001')), 1, 'owner reads the pending proposal');
select is((select referee_name from public.get_result_proposal('a7300000-0000-0000-0000-000000000001')), 'Ref Eree', 'the referee display name is returned');
select pg_temp.as_postgres();
select pg_temp.as_user('a7000000-0000-0000-0000-000000000002');
select is((select home_score::int from public.get_result_proposal('a7300000-0000-0000-0000-000000000001')), 3, 'admin reads the score');
select pg_temp.as_postgres();

-- 5-6: a stranger and the referee are refused with 42501
select pg_temp.as_user('a7000000-0000-0000-0000-000000000004');
select throws_ok($$ select * from public.get_result_proposal('a7300000-0000-0000-0000-000000000001') $$, '42501', 'not_league_admin', 'a stranger is refused');
select pg_temp.as_postgres();
select pg_temp.as_user('a7000000-0000-0000-0000-000000000003');
select throws_ok($$ select * from public.get_result_proposal('a7300000-0000-0000-0000-000000000001') $$, '42501', 'not_league_admin', 'the submitting referee is refused');
select pg_temp.as_postgres();

-- 7: no row once the proposal is decided (the owner sees nothing to approve)
update public.match_result_proposals set status = 'rejected', decided_at = now() where match_id = 'a7300000-0000-0000-0000-000000000002';
select pg_temp.as_user('a7000000-0000-0000-0000-000000000001');
select is((select count(*)::int from public.get_result_proposal('a7300000-0000-0000-0000-000000000002')), 0, 'a decided proposal is not returned');
select pg_temp.as_postgres();
update public.match_result_proposals set status = 'pending', decided_at = null where match_id = 'a7300000-0000-0000-0000-000000000002';

-- 8-9: the badge ids: owner and admin get the pending matches of their league, others get none and no error
select pg_temp.as_user('a7000000-0000-0000-0000-000000000001');
select is((select array_agg(x order by x) from public.pending_result_proposal_match_ids('a7100000-0000-0000-0000-000000000001') as x), array['a7300000-0000-0000-0000-000000000001'::uuid], 'owner gets the pending match of the league');
select is((select count(*)::int from public.pending_result_proposal_match_ids('a7100000-0000-0000-0000-000000000002')), 1, 'owner of a second league gets only that league');
select pg_temp.as_postgres();
select pg_temp.as_user('a7000000-0000-0000-0000-000000000004');
select is((select count(*)::int from public.pending_result_proposal_match_ids('a7100000-0000-0000-0000-000000000001')), 0, 'a stranger gets no ids and no error');
select pg_temp.as_postgres();

-- 10-11: the public boolean. Anon sees a pending proposal of a public league, not of a private one
select pg_temp.as_anon();
select is(public.has_pending_result_proposal('a7300000-0000-0000-0000-000000000002'), true, 'anon sees the awaiting flag of a public league');
select is(public.has_pending_result_proposal('a7300000-0000-0000-0000-000000000001'), false, 'anon gets false for a private league match');
select pg_temp.as_postgres();

-- 12-13: the boolean for a match without a pending proposal, and an unknown id
select is(public.has_pending_result_proposal('a7300000-0000-0000-0000-000000000003'), false, 'no proposal, no flag');
select is(public.has_pending_result_proposal('a7300000-0000-0000-0000-00000000ffff'), false, 'an unknown match gives false');

-- 14-15: a stranger on the private league gets false for its match
select pg_temp.as_user('a7000000-0000-0000-0000-000000000004');
select is(public.has_pending_result_proposal('a7300000-0000-0000-0000-000000000001'), false, 'a stranger does not see a private league match');
select pg_temp.as_postgres();
select pg_temp.as_user('a7000000-0000-0000-0000-000000000002');
select is(public.has_pending_result_proposal('a7300000-0000-0000-0000-000000000001'), true, 'a member of the private league sees the flag');
select pg_temp.as_postgres();

-- 16-20: grants
select ok(has_function_privilege('authenticated', 'public.get_result_proposal(uuid)', 'execute')
  and not has_function_privilege('anon', 'public.get_result_proposal(uuid)', 'execute'),
  'get_result_proposal: authenticated only');
select ok(has_function_privilege('anon', 'public.has_pending_result_proposal(uuid)', 'execute')
  and has_function_privilege('authenticated', 'public.has_pending_result_proposal(uuid)', 'execute'),
  'has_pending_result_proposal: anon and authenticated');
select ok(not has_function_privilege('public', 'public.has_pending_result_proposal(uuid)', 'execute'),
  'has_pending_result_proposal: not granted to public by default');
select ok(has_function_privilege('authenticated', 'public.pending_result_proposal_match_ids(uuid)', 'execute')
  and not has_function_privilege('anon', 'public.pending_result_proposal_match_ids(uuid)', 'execute'),
  'pending_result_proposal_match_ids: authenticated only');
select ok(not has_table_privilege('anon', 'public.match_result_proposals', 'select'),
  'anon still cannot read match_result_proposals');

select * from finish();
rollback;
