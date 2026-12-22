-- referee result proposals (S65): the confirmed referee submits a proposal, the match stays unfinished, the owner or
-- admin approves (normal write path: standings, league status, match_result_log with source referee_proposal) or
-- rejects (live lock released, owner enters the result). Refusals, the shared set rules, RLS and the mails.
-- Migration 20261222140000_referee_result_proposals.sql. Actors are switched with pg_temp.as_user (role authenticated,
-- request.jwt.claims sub) and back with pg_temp.as_postgres.
-- Users: O league owner, A admin, R confirmed referee (matches M1 and M3), P pending referee then confirmed (M2),
--        S stranger. Fixed ids: league a5100000..., teams a5200000..., matches a5300000..., users a5000000....
begin;
create extension if not exists pgtap with schema extensions;
select plan(79);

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
  ('a5000000-0000-0000-0000-000000000001', 'owner@proposal.test.io'),
  ('a5000000-0000-0000-0000-000000000002', 'admin@proposal.test.io'),
  ('a5000000-0000-0000-0000-000000000003', 'referee@proposal.test.io'),
  ('a5000000-0000-0000-0000-000000000004', 'pending@proposal.test.io'),
  ('a5000000-0000-0000-0000-000000000005', 'stranger@proposal.test.io');

insert into public.leagues (id, name, season_name, user_id, start_date, created_by, updated_by, is_public) values
  ('a5100000-0000-0000-0000-000000000001', 'Proposal Cup', '2027', 'a5000000-0000-0000-0000-000000000001', now() + interval '30 days', 'a5000000-0000-0000-0000-000000000001', 'a5000000-0000-0000-0000-000000000001', false);

insert into public.league_members (league_id, user_id, role) values
  ('a5100000-0000-0000-0000-000000000001', 'a5000000-0000-0000-0000-000000000002', 'admin');

-- four teams: the league may leave PLANNED once a match is finished (start conditions, S132)
insert into public.teams (id, league_id, name) values
  ('a5200000-0000-0000-0000-000000000001', 'a5100000-0000-0000-0000-000000000001', 'Alpha'),
  ('a5200000-0000-0000-0000-000000000002', 'a5100000-0000-0000-0000-000000000001', 'Bravo'),
  ('a5200000-0000-0000-0000-000000000003', 'a5100000-0000-0000-0000-000000000001', 'Charlie'),
  ('a5200000-0000-0000-0000-000000000004', 'a5100000-0000-0000-0000-000000000001', 'Delta');

insert into public.matches (id, league_id, home_team_id, away_team_id, scheduled_at) values
  ('a5300000-0000-0000-0000-000000000001', 'a5100000-0000-0000-0000-000000000001', 'a5200000-0000-0000-0000-000000000001', 'a5200000-0000-0000-0000-000000000002', now() + interval '2 days'),
  ('a5300000-0000-0000-0000-000000000002', 'a5100000-0000-0000-0000-000000000001', 'a5200000-0000-0000-0000-000000000003', 'a5200000-0000-0000-0000-000000000004', now() + interval '3 days'),
  ('a5300000-0000-0000-0000-000000000003', 'a5100000-0000-0000-0000-000000000001', 'a5200000-0000-0000-0000-000000000001', 'a5200000-0000-0000-0000-000000000003', now() + interval '4 days');

insert into public.user_capabilities (user_id, capability) values
  ('a5000000-0000-0000-0000-000000000003', 'referee'),
  ('a5000000-0000-0000-0000-000000000004', 'referee');

-- M1 and M3: R confirmed; M2: P pending (P accepts below)
insert into public.match_referees (match_id, referee_user_id, assigned_by, source, status) values
  ('a5300000-0000-0000-0000-000000000001', 'a5000000-0000-0000-0000-000000000003', 'a5000000-0000-0000-0000-000000000001', 'owner', 'confirmed'),
  ('a5300000-0000-0000-0000-000000000002', 'a5000000-0000-0000-0000-000000000004', 'a5000000-0000-0000-0000-000000000001', 'owner', 'pending'),
  ('a5300000-0000-0000-0000-000000000003', 'a5000000-0000-0000-0000-000000000003', 'a5000000-0000-0000-0000-000000000001', 'owner', 'confirmed');

-- 1-6: grants and table privileges
select ok(has_function_privilege('authenticated', 'public.submit_match_result(uuid,smallint,smallint,jsonb)', 'execute')
  and not has_function_privilege('anon', 'public.submit_match_result(uuid,smallint,smallint,jsonb)', 'execute'),
  'submit_match_result is executable by authenticated only');
select ok(has_function_privilege('authenticated', 'public.approve_match_result(uuid)', 'execute')
  and not has_function_privilege('anon', 'public.approve_match_result(uuid)', 'execute'),
  'approve_match_result is executable by authenticated only');
select ok(has_function_privilege('authenticated', 'public.reject_match_result(uuid,text)', 'execute')
  and not has_function_privilege('anon', 'public.reject_match_result(uuid,text)', 'execute'),
  'reject_match_result is executable by authenticated only');
select ok(not has_function_privilege('authenticated', 'public.check_set_scores(jsonb,smallint,smallint)', 'execute')
  and not has_function_privilege('anon', 'public.check_set_scores(jsonb,smallint,smallint)', 'execute'),
  'check_set_scores is internal (no client execute)');
select ok((select relrowsecurity from pg_class where oid = 'public.match_result_proposals'::regclass),
  'RLS is on for match_result_proposals');
select ok(not has_table_privilege('authenticated', 'public.match_result_proposals', 'insert')
  and not has_table_privilege('authenticated', 'public.match_result_proposals', 'update')
  and not has_table_privilege('authenticated', 'public.match_result_proposals', 'delete')
  and not has_table_privilege('anon', 'public.match_result_proposals', 'select'),
  'no client write privilege on the proposals, and anon reads nothing');

-- 7-12: the shared rules as the trigger reports them (postgres, M3 not started yet, so the live lock is not in play)
select pg_temp.as_postgres();
select throws_ok($$ update public.matches set home_score = 3, away_score = 0,
  set_scores = '{"sets":[{"home":25,"away":20},{"home":25,"away":22}]}'::jsonb where id = 'a5300000-0000-0000-0000-000000000003' $$,
  'P0001', 'total sets must be between 3 and 5', 'the trigger refuses two sets');
select throws_ok($$ update public.matches set home_score = 3, away_score = 0,
  set_scores = '{"sets":[{"home":25,"away":24},{"home":25,"away":22},{"home":25,"away":18}]}'::jsonb where id = 'a5300000-0000-0000-0000-000000000003' $$,
  'P0001', 'set must be won by at least 2 points in set 1', 'the trigger refuses a one point set');
select throws_ok($$ select public.check_set_scores('{"sets":[{"home":25,"away":20},{"home":25,"away":22}]}'::jsonb, 3::smallint, 0::smallint) $$,
  'P0001', 'total sets must be between 3 and 5', 'check_set_scores gives the trigger message for two sets');
select throws_ok($$ select public.check_set_scores('{"sets":[{"home":25,"away":24},{"home":25,"away":22},{"home":25,"away":18}]}'::jsonb, 3::smallint, 0::smallint) $$,
  'P0001', 'set must be won by at least 2 points in set 1', 'check_set_scores gives the trigger message for a one point set');
select throws_ok($$ select public.check_set_scores('{"sets":[{"home":25,"away":20},{"home":25,"away":22},{"home":25,"away":18}]}'::jsonb, 2::smallint, 3::smallint) $$,
  'P0001', 'set_scores must match final home_score (3) and away_score (0)', 'check_set_scores refuses scores that do not match the sets');
select lives_ok($$ select public.check_set_scores('{"sets":[{"home":25,"away":20},{"home":25,"away":22},{"home":25,"away":18}]}'::jsonb, 3::smallint, 0::smallint) $$,
  'check_set_scores accepts a valid 3-0');

-- 13-15: the stranger and the pending referee are refused, nothing is written
select pg_temp.as_user('a5000000-0000-0000-0000-000000000005');
select throws_ok($$ select public.submit_match_result('a5300000-0000-0000-0000-000000000001', 3::smallint, 0::smallint,
  '{"sets":[{"home":25,"away":20},{"home":25,"away":22},{"home":25,"away":18}]}'::jsonb) $$, '42501', 'not_match_referee', 'a stranger cannot submit a result');
select pg_temp.as_user('a5000000-0000-0000-0000-000000000004');
select throws_ok($$ select public.submit_match_result('a5300000-0000-0000-0000-000000000002', 3::smallint, 0::smallint,
  '{"sets":[{"home":25,"away":20},{"home":25,"away":22},{"home":25,"away":18}]}'::jsonb) $$, '42501', 'not_match_referee', 'a pending referee cannot submit a result');
select pg_temp.as_postgres();
select is((select count(*)::int from public.match_result_proposals), 0, 'the refusals wrote no proposal');

-- 16-22: the confirmed referee starts M1, a refused submit before the start, invalid sets, then the valid proposal
select pg_temp.as_user('a5000000-0000-0000-0000-000000000003');
select throws_ok($$ select public.submit_match_result('a5300000-0000-0000-0000-000000000001', 3::smallint, 0::smallint,
  '{"sets":[{"home":25,"away":20},{"home":25,"away":22},{"home":25,"away":18}]}'::jsonb) $$, 'P0001', 'match_not_started', 'a referee cannot submit before the start');
select lives_ok($$ select public.start_match('a5300000-0000-0000-0000-000000000001', true) $$, 'the referee starts M1');
select throws_ok($$ select public.submit_match_result('a5300000-0000-0000-0000-000000000001', 3::smallint, 0::smallint,
  '{"sets":[{"home":25,"away":20},{"home":25,"away":22}]}'::jsonb) $$, 'P0001', 'total sets must be between 3 and 5', 'the RPC refuses two sets with the trigger message');
select throws_ok($$ select public.submit_match_result('a5300000-0000-0000-0000-000000000001', 2::smallint, 3::smallint,
  '{"sets":[{"home":25,"away":20},{"home":25,"away":22},{"home":25,"away":18}]}'::jsonb) $$, 'P0001', 'set_scores must match final home_score (3) and away_score (0)', 'the RPC refuses scores that do not match the sets');
select throws_ok($$ select public.submit_match_result('a5300000-0000-0000-0000-000000000001', 3::smallint, 0::smallint,
  '{"sets":[{"home":25,"away":24},{"home":25,"away":22},{"home":25,"away":18}]}'::jsonb) $$, 'P0001', 'set must be won by at least 2 points in set 1', 'the RPC refuses a one point set with the trigger message');
select is(public.submit_match_result('a5300000-0000-0000-0000-000000000001', 3::smallint, 0::smallint,
  '{"sets":[{"home":25,"away":20},{"home":25,"away":22},{"home":25,"away":18}]}'::jsonb) ->> 'status', 'pending_approval', 'the valid submit returns pending_approval');
select pg_temp.as_postgres();
select is((select status::text from public.matches where id = 'a5300000-0000-0000-0000-000000000001'), 'SCHEDULED', 'the match stays unfinished');
select is((select count(*)::int from public.match_result_proposals where match_id = 'a5300000-0000-0000-0000-000000000001'
  and status = 'pending' and submitted_by = 'a5000000-0000-0000-0000-000000000003'), 1, 'one pending proposal from the referee');
select is((select count(*)::int from public.email_outbox where template = 'result_awaiting_approval'
  and payload ->> 'matchId' = 'a5300000-0000-0000-0000-000000000001'), 2, 'one mail to the owner and one to the admin');

-- 23-26: a second submit and a push are refused while pending; the owner cannot write the match directly
select pg_temp.as_user('a5000000-0000-0000-0000-000000000003');
select throws_ok($$ select public.submit_match_result('a5300000-0000-0000-0000-000000000001', 3::smallint, 0::smallint,
  '{"sets":[{"home":25,"away":20},{"home":25,"away":22},{"home":25,"away":18}]}'::jsonb) $$, 'P0001', 'result_pending', 'a second submit while pending is refused');
select throws_ok($$ select public.submit_match_result('a5300000-0000-0000-0000-000000000001', 3::smallint, 0::smallint,
  '{"sets":[{"home":25,"away":20},{"home":25,"away":22}]}'::jsonb) $$, 'P0001', 'result_pending', 'a second submit with an invalid payload while pending gets result_pending, not the validation message');
select throws_ok($$ select public.push_match_live('a5300000-0000-0000-0000-000000000001', 5, '{"current_set":1,"home_points":3,"away_points":0,"home_sets":0,"away_sets":0,"completed_sets":[],"serving":null}'::jsonb) $$,
  'P0001', 'result_pending', 'a push while pending is refused');
select is((select count(*)::int from public.match_live where match_id = 'a5300000-0000-0000-0000-000000000001'), 1, 'the live row stays while pending');
select lives_ok($$ select public.set_match_stats_status('a5300000-0000-0000-0000-000000000001', 'recording') $$, 'statistics can be flagged while the proposal is pending (window from its submission)');
select pg_temp.as_user('a5000000-0000-0000-0000-000000000001');
select throws_ok($$ update public.matches set status = 'FINISHED', home_score = 3, away_score = 0,
  set_scores = '{"sets":[{"home":25,"away":20},{"home":25,"away":22},{"home":25,"away":18}]}'::jsonb
  where id = 'a5300000-0000-0000-0000-000000000001' $$, 'P0001', 'match_is_live', 'the owner cannot write the match directly while the proposal is pending');

-- 27-32: RLS on the proposal: owner, admin and the submitter read it; the stranger and the pending referee do not
select is((select count(*)::int from public.match_result_proposals), 1, 'the owner reads the proposal');
select pg_temp.as_user('a5000000-0000-0000-0000-000000000002');
select is((select count(*)::int from public.match_result_proposals), 1, 'the admin reads the proposal');
select pg_temp.as_user('a5000000-0000-0000-0000-000000000003');
select is((select count(*)::int from public.match_result_proposals), 1, 'the submitting referee reads the proposal');
select pg_temp.as_user('a5000000-0000-0000-0000-000000000005');
select is((select count(*)::int from public.match_result_proposals), 0, 'a stranger reads no proposal');
select pg_temp.as_anon();
select throws_ok($$ select count(*) from public.match_result_proposals $$, '42501', null, 'anon cannot read the proposals');
select pg_temp.as_user('a5000000-0000-0000-0000-000000000001');
select throws_ok($$ insert into public.match_result_proposals (match_id, home_score, away_score, set_scores)
  values ('a5300000-0000-0000-0000-000000000003', 3, 0, '{}'::jsonb) $$, '42501', null, 'the owner cannot insert a proposal');
select throws_ok($$ update public.match_result_proposals set status = 'approved' where match_id = 'a5300000-0000-0000-0000-000000000001' $$,
  '42501', null, 'the owner cannot approve by a direct update');

-- 33-36: refusals of approve and reject; the stranger and the referee are not owner or admin
select pg_temp.as_user('a5000000-0000-0000-0000-000000000005');
select throws_ok($$ select public.approve_match_result('a5300000-0000-0000-0000-000000000001') $$, '42501', 'not_league_admin', 'a stranger cannot approve');
select pg_temp.as_user('a5000000-0000-0000-0000-000000000003');
select throws_ok($$ select public.approve_match_result('a5300000-0000-0000-0000-000000000001') $$, '42501', 'not_league_admin', 'the referee cannot approve its own result');
select throws_ok($$ select public.reject_match_result('a5300000-0000-0000-0000-000000000001', 'mine') $$, '42501', 'not_league_admin', 'the referee cannot reject');

-- 37-45: approval by the admin: match FINISHED, league STARTED, the log row names the approver and the referee
select pg_temp.as_user('a5000000-0000-0000-0000-000000000002');
select lives_ok($$ select public.approve_match_result('a5300000-0000-0000-0000-000000000001') $$, 'the admin approves the referee result');
select pg_temp.as_postgres();
select is((select status::text from public.matches where id = 'a5300000-0000-0000-0000-000000000001'), 'FINISHED', 'the match is finished after approval');
select is((select (home_score, away_score)::text from public.matches where id = 'a5300000-0000-0000-0000-000000000001'), '(3,0)', 'the approved scores are stored');
select is((select count(*)::int from public.match_live where match_id = 'a5300000-0000-0000-0000-000000000001'), 0, 'the live row is removed on approval');
select is((select status::text from public.leagues where id = 'a5100000-0000-0000-0000-000000000001'), 'STARTED', 'the league status follows the finished match');
select is((select status::text from public.match_result_proposals where match_id = 'a5300000-0000-0000-0000-000000000001'), 'approved', 'the proposal is approved');
select is((select decided_by from public.match_result_proposals where match_id = 'a5300000-0000-0000-0000-000000000001'), 'a5000000-0000-0000-0000-000000000002'::uuid, 'the proposal names the approver');
select is((select count(*)::int from public.match_result_log where match_id = 'a5300000-0000-0000-0000-000000000001'
  and new_status = 'FINISHED' and kind = 'entered' and changed_by = 'a5000000-0000-0000-0000-000000000002'::uuid
  and source = 'referee_proposal' and referee_user_id = 'a5000000-0000-0000-0000-000000000003'::uuid), 1,
  'the log row has the approver, the source and the referee');
select is((select count(*)::int from public.match_result_log where match_id = 'a5300000-0000-0000-0000-000000000001'), 1,
  'the approval wrote one log row through the normal trigger');
select pg_temp.as_user('a5000000-0000-0000-0000-000000000002');
select throws_ok($$ select public.approve_match_result('a5300000-0000-0000-0000-000000000001') $$, 'P0001', 'result_not_pending', 'a second approval is refused');
select pg_temp.as_user('a5000000-0000-0000-0000-000000000003');
select throws_ok($$ select public.submit_match_result('a5300000-0000-0000-0000-000000000001', 3::smallint, 0::smallint,
  '{"sets":[{"home":25,"away":20},{"home":25,"away":22},{"home":25,"away":18}]}'::jsonb) $$, 'P0001', 'match_finished', 'a submit after approval is refused');
select throws_ok($$ select public.push_match_live('a5300000-0000-0000-0000-000000000001', 6, '{}'::jsonb) $$, 'P0001', 'match_finished', 'no push after approval');
select lives_ok($$ select public.set_match_stats_status('a5300000-0000-0000-0000-000000000001', 'available') $$, 'statistics can be flagged available within 24 hours of the submission');
select pg_temp.as_postgres();
update public.match_result_proposals set submitted_at = now() - interval '25 hours' where match_id = 'a5300000-0000-0000-0000-000000000001';
select pg_temp.as_user('a5000000-0000-0000-0000-000000000003');
select throws_ok($$ select public.set_match_stats_status('a5300000-0000-0000-0000-000000000001', 'recording') $$, 'P0001', 'stats_status_window_closed', 'the window closes 24 hours after the proposal submission, not after the approval');

-- 46-52: rejection on M2 (the pending referee accepts, starts and submits)
select pg_temp.as_user('a5000000-0000-0000-0000-000000000004');
select is(public.respond_match_referee('a5300000-0000-0000-0000-000000000002', true) ->> 'status', 'confirmed', 'the pending referee accepts M2');
select lives_ok($$ select public.start_match('a5300000-0000-0000-0000-000000000002', true) $$, 'the referee starts M2');
select is(public.submit_match_result('a5300000-0000-0000-0000-000000000002', 3::smallint, 1::smallint,
  '{"sets":[{"home":25,"away":20},{"home":20,"away":25},{"home":25,"away":20},{"home":25,"away":22}]}'::jsonb) ->> 'status', 'pending_approval', 'the referee submits M2 (3-1)');
select pg_temp.as_user('a5000000-0000-0000-0000-000000000005');
select throws_ok($$ select public.reject_match_result('a5300000-0000-0000-0000-000000000002', 'x') $$, '42501', 'not_league_admin', 'a stranger cannot reject');
select pg_temp.as_user('a5000000-0000-0000-0000-000000000001');
select lives_ok($$ select public.reject_match_result('a5300000-0000-0000-0000-000000000002', 'score in the wrong order') $$, 'the owner rejects the M2 proposal');
select pg_temp.as_postgres();
select is((select status::text from public.match_result_proposals where match_id = 'a5300000-0000-0000-0000-000000000002'), 'rejected', 'the proposal is rejected');
select is((select reject_reason from public.match_result_proposals where match_id = 'a5300000-0000-0000-0000-000000000002'), 'score in the wrong order', 'the reason is stored');
select is((select count(*)::int from public.match_live where match_id = 'a5300000-0000-0000-0000-000000000002'), 0, 'the live lock is released on rejection');
select is((select status::text from public.matches where id = 'a5300000-0000-0000-0000-000000000002'), 'SCHEDULED', 'the match stays unfinished after rejection');
select pg_temp.as_user('a5000000-0000-0000-0000-000000000004');
select throws_ok($$ select public.submit_match_result('a5300000-0000-0000-0000-000000000002', 3::smallint, 1::smallint,
  '{"sets":[{"home":25,"away":20},{"home":20,"away":25},{"home":25,"away":20},{"home":25,"away":22}]}'::jsonb) $$, 'P0001', 'result_rejected', 'the referee may not resubmit after a rejection');
select throws_ok($$ select public.push_match_live('a5300000-0000-0000-0000-000000000002', 1, '{}'::jsonb) $$, 'P0001', 'result_rejected', 'no live push after a rejection');
select pg_temp.as_user('a5000000-0000-0000-0000-000000000001');
select lives_ok($$ update public.matches set status = 'FINISHED', home_score = 3, away_score = 1,
  set_scores = '{"sets":[{"home":25,"away":20},{"home":20,"away":25},{"home":25,"away":20},{"home":25,"away":22}]}'::jsonb
  where id = 'a5300000-0000-0000-0000-000000000002' $$, 'the owner enters the M2 result after the rejection');
select throws_ok($$ select public.reject_match_result('a5300000-0000-0000-0000-000000000002', 'again') $$, 'P0001', 'result_not_pending', 'a second rejection is refused');
select pg_temp.as_postgres();
select is((select count(*)::int from public.match_result_log where match_id = 'a5300000-0000-0000-0000-000000000002'
  and kind = 'entered' and source is null and changed_by = 'a5000000-0000-0000-0000-000000000001'::uuid), 1,
  'the owner entry after the rejection is logged as a direct entry');
select pg_temp.as_user('a5000000-0000-0000-0000-000000000004');
select lives_ok($$ select public.set_match_stats_status('a5300000-0000-0000-0000-000000000002', 'available') $$, 'a match finished by the owner after a rejection keeps the S63 window from the finish');

-- 54-56: the owner cannot abort a match while its result is pending
select pg_temp.as_user('a5000000-0000-0000-0000-000000000003');
select lives_ok($$ select public.start_match('a5300000-0000-0000-0000-000000000003', true) $$, 'the referee starts M3');
select is(public.submit_match_result('a5300000-0000-0000-0000-000000000003', 3::smallint, 0::smallint,
  '{"sets":[{"home":25,"away":20},{"home":25,"away":22},{"home":25,"away":18}]}'::jsonb) ->> 'status', 'pending_approval', 'the referee submits M3');
select pg_temp.as_user('a5000000-0000-0000-0000-000000000001');
select throws_ok($$ select public.abort_live_match('a5300000-0000-0000-0000-000000000003') $$, 'P0001', 'result_pending', 'the owner cannot abort a match with a pending result');

-- 57-58: the referee account can be deleted; the proposal stays for the league without its submitter
select pg_temp.as_postgres();
select lives_ok($$ delete from auth.users where id = 'a5000000-0000-0000-0000-000000000003' $$, 'deleting the referee account is not blocked by its proposals');
select is((select count(*)::int from public.match_result_proposals where match_id = 'a5300000-0000-0000-0000-000000000003' and submitted_by is null and status = 'pending'), 1,
  'the pending proposal stays with no submitter after the account is deleted');

-- 59-63: stats window for a finished match depends on the approved submission; the result is visible to the owner
select is((select count(*)::int from public.match_result_proposals where status = 'approved'), 1, 'one approved proposal is kept');
select is((select count(*)::int from public.match_result_proposals where status = 'rejected'), 1, 'one rejected proposal is kept');
select is((select count(*)::int from public.match_result_proposals), 3, 'three proposals exist, one per match');
select is((select count(*)::int from public.match_result_log where source = 'referee_proposal'), 1, 'only the approved proposal is tagged in the log');
select is((select referee_user_id from public.match_result_log where source = 'referee_proposal'), null::uuid, 'the tagged log row keeps no referee after the account is deleted');

-- finish
select * from finish();
rollback;
