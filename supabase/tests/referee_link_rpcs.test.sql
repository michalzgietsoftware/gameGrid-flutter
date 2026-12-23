-- referee link RPCs (S86 slice A1b): create_referee_invite, claim_match_referee, start_match,
-- push_match_live, submit_match_result, set_match_stats_status, abort_live_match, and the claim attempts table.
-- Roles are switched with set local role; the caller is the request.jwt.claims sub (auth.uid()).
-- Tokens and expiry times travel between statements in custom settings (test.*), read with current_setting.
begin;
select plan(135);

-- users: O owns L1 (public), X owns L2 (private), S stranger, R and D referees
insert into auth.users (id, email) values
  ('aaaaaaaa-0000-0000-0000-000000000001', 'owner@rpc.test.io'),
  ('bbbbbbbb-0000-0000-0000-000000000002', 'stranger@rpc.test.io'),
  ('cccccccc-0000-0000-0000-000000000003', 'referee@rpc.test.io'),
  ('dddddddd-0000-0000-0000-000000000004', 'referee2@rpc.test.io'),
  ('eeeeeeee-0000-0000-0000-000000000005', 'otherowner@rpc.test.io'),
  ('ffffffff-0000-0000-0000-000000000006', 'refereez@rpc.test.io'),
  ('ffffffff-0000-0000-0000-000000000007', 'refereew@rpc.test.io');

insert into public.leagues (id, name, season_name, user_id, start_date, created_by, updated_by, is_public) values
  ('11111111-1111-1111-1111-111111111111', 'Public Cup', '2026', 'aaaaaaaa-0000-0000-0000-000000000001', now() + interval '30 days', 'aaaaaaaa-0000-0000-0000-000000000001', 'aaaaaaaa-0000-0000-0000-000000000001', true),
  ('22222222-2222-2222-2222-222222222222', 'Private Cup', '2026', 'eeeeeeee-0000-0000-0000-000000000005', now() + interval '30 days', 'eeeeeeee-0000-0000-0000-000000000005', 'eeeeeeee-0000-0000-0000-000000000005', false);

insert into public.teams (id, league_id, name) values
  ('a1000000-0000-0000-0000-000000000001', '11111111-1111-1111-1111-111111111111', 'Alpha'),
  ('a1000000-0000-0000-0000-000000000002', '11111111-1111-1111-1111-111111111111', 'Bravo'),
  ('a1000000-0000-0000-0000-000000000003', '11111111-1111-1111-1111-111111111111', 'Charlie'),
  ('a1000000-0000-0000-0000-000000000004', '11111111-1111-1111-1111-111111111111', 'Delta'),
  ('a2000000-0000-0000-0000-000000000005', '22222222-2222-2222-2222-222222222222', 'Echo'),
  ('a2000000-0000-0000-0000-000000000006', '22222222-2222-2222-2222-222222222222', 'Foxtrot');

-- MA happy path, MB owner-entered reference, MC other league, MD tokens, ME abort, MS TTL 6 h, MP TTL floor
insert into public.matches (id, league_id, home_team_id, away_team_id, scheduled_at) values
  ('c0000000-0000-0000-0000-00000000000a', '11111111-1111-1111-1111-111111111111', 'a1000000-0000-0000-0000-000000000001', 'a1000000-0000-0000-0000-000000000002', now() + interval '1 day'),
  ('c0000000-0000-0000-0000-00000000000b', '11111111-1111-1111-1111-111111111111', 'a1000000-0000-0000-0000-000000000003', 'a1000000-0000-0000-0000-000000000004', now() + interval '1 day'),
  ('c0000000-0000-0000-0000-00000000000c', '22222222-2222-2222-2222-222222222222', 'a2000000-0000-0000-0000-000000000005', 'a2000000-0000-0000-0000-000000000006', now() + interval '1 day'),
  ('c0000000-0000-0000-0000-00000000000d', '11111111-1111-1111-1111-111111111111', 'a1000000-0000-0000-0000-000000000001', 'a1000000-0000-0000-0000-000000000003', now() + interval '1 day'),
  ('c0000000-0000-0000-0000-00000000000e', '11111111-1111-1111-1111-111111111111', 'a1000000-0000-0000-0000-000000000002', 'a1000000-0000-0000-0000-000000000004', now() + interval '1 day'),
  ('c0000000-0000-0000-0000-00000000000f', '11111111-1111-1111-1111-111111111111', 'a1000000-0000-0000-0000-000000000001', 'a1000000-0000-0000-0000-000000000004', now() + interval '2 hours'),
  ('c0000000-0000-0000-0000-000000000010', '11111111-1111-1111-1111-111111111111', 'a1000000-0000-0000-0000-000000000002', 'a1000000-0000-0000-0000-000000000003', now() - interval '6 hours');

-- S63: a claim needs the referee role. R, D, S (token-path checks), and the two later referees hold it here;
-- the no-role refusal and the pending states are tested in referee_assignment_states.test.sql.
insert into public.user_capabilities (user_id, capability) values
  ('cccccccc-0000-0000-0000-000000000003', 'referee'),
  ('dddddddd-0000-0000-0000-000000000004', 'referee'),
  ('bbbbbbbb-0000-0000-0000-000000000002', 'referee'),
  ('ffffffff-0000-0000-0000-000000000006', 'referee'),
  ('ffffffff-0000-0000-0000-000000000007', 'referee');

-- shared test inputs: a valid live payload and the expected generic error
select set_config('test.base', '{"current_set":2,"home_points":10,"away_points":8,"home_sets":1,"away_sets":0,"completed_sets":[{"home":25,"away":20}],"serving":"home"}', true);
select set_config('test.generic', '{"error":"invalid_or_expired_claim"}', true);

-- 1-7: anon is refused by every RPC (execute privilege, SQLSTATE 42501)
set local role anon;
select set_config('request.jwt.claims', '{"role":"anon"}', true);
select throws_ok($$ select public.create_referee_invite('c0000000-0000-0000-0000-00000000000a') $$, '42501', null, 'anon cannot create a referee invite');
select throws_ok($$ select public.claim_match_referee('c0000000-0000-0000-0000-00000000000a', 'token') $$, '42501', null, 'anon cannot claim a match');
select throws_ok($$ select public.start_match('c0000000-0000-0000-0000-00000000000a', true) $$, '42501', null, 'anon cannot start a match');
select throws_ok($$ select public.push_match_live('c0000000-0000-0000-0000-00000000000a', 1, '{}'::jsonb) $$, '42501', null, 'anon cannot push live state');
select throws_ok($$ select public.submit_match_result('c0000000-0000-0000-0000-00000000000a', 3::smallint, 0::smallint, '{}'::jsonb) $$, '42501', null, 'anon cannot submit a result');
select throws_ok($$ select public.set_match_stats_status('c0000000-0000-0000-0000-00000000000a', 'recording') $$, '42501', null, 'anon cannot set the stats status');
select throws_ok($$ select public.abort_live_match('c0000000-0000-0000-0000-00000000000a') $$, '42501', null, 'anon cannot abort a match');
reset role;

-- 8-14: grants, definer settings, attempts table
select ok(not exists (
  select 1 from pg_proc p
  where p.pronamespace = 'public'::regnamespace
    and p.proname in ('create_referee_invite', 'claim_match_referee', 'start_match', 'push_match_live',
                      'submit_match_result', 'set_match_stats_status', 'abort_live_match')
    and has_function_privilege('anon', p.oid, 'execute')
), 'anon has no execute privilege on the seven RPCs');
select is((select count(*)::int from pg_proc p
  where p.pronamespace = 'public'::regnamespace
    and p.proname in ('create_referee_invite', 'claim_match_referee', 'start_match', 'push_match_live',
                      'submit_match_result', 'set_match_stats_status', 'abort_live_match')
    and has_function_privilege('authenticated', p.oid, 'execute')), 7, 'authenticated can execute the seven RPCs');
select is((select count(*)::int from pg_proc p
  where p.pronamespace = 'public'::regnamespace
    and p.proname in ('create_referee_invite', 'claim_match_referee', 'start_match', 'push_match_live',
                      'submit_match_result', 'set_match_stats_status', 'abort_live_match')
    and p.prosecdef and p.proconfig @> array['search_path=public']), 7, 'the seven RPCs are security definer with search_path pinned');
select ok(not has_function_privilege('anon', 'public.referee_json_int_in_range(jsonb,integer,integer)', 'execute')
  and not has_function_privilege('authenticated', 'public.referee_json_int_in_range(jsonb,integer,integer)', 'execute'),
  'the range helper is not executable by clients');
select ok((select relrowsecurity from pg_class where oid = 'public.match_referee_claim_attempts'::regclass),
  'RLS is enabled on match_referee_claim_attempts');
select is((select count(*)::int from pg_policies where schemaname = 'public' and tablename = 'match_referee_claim_attempts'),
  0, 'the attempts table has no policy');
select ok(not has_table_privilege('anon', 'public.match_referee_claim_attempts', 'select')
  and not has_table_privilege('authenticated', 'public.match_referee_claim_attempts', 'select'),
  'clients have no privilege on the attempts table');

-- 15: a signed-in call without a user id is refused
set local role authenticated;
select set_config('request.jwt.claims', '{"role":"authenticated"}', true);
select throws_ok($$ select public.start_match('c0000000-0000-0000-0000-00000000000a', true) $$, '42501', 'not_authenticated', 'a call without a user id is refused');

-- 16-19: owner O issues the invite for MA; MC (other league) is refused
select set_config('request.jwt.claims', '{"sub":"aaaaaaaa-0000-0000-0000-000000000001","role":"authenticated"}', true);
select set_config('test.inv_ma', public.create_referee_invite('c0000000-0000-0000-0000-00000000000a')::text, true);
select ok((current_setting('test.inv_ma')::jsonb ->> 'token') ~ '^[A-Za-z0-9_-]{22}$', 'the invite token is 22 base64url characters');
select ok((current_setting('test.inv_ma')::jsonb ->> 'expires_at')::timestamptz
  between now() + interval '23 hours' and now() + interval '24 hours 1 minute', 'a match a day away gets an invite that expires in 24 hours at most');
select throws_ok($$ select public.create_referee_invite('c0000000-0000-0000-0000-00000000000c') $$, '42501', 'not_league_owner', 'the owner cannot invite a referee to a match of another league');
select throws_ok($$ select public.abort_live_match('c0000000-0000-0000-0000-00000000000a') $$, 'P0001', 'match_not_started', 'abort of a match that is not started is refused');

-- 20-25: stranger S (not owner, not assigned)
select set_config('request.jwt.claims', '{"sub":"bbbbbbbb-0000-0000-0000-000000000002","role":"authenticated"}', true);
select throws_ok($$ select public.create_referee_invite('c0000000-0000-0000-0000-00000000000b') $$, '42501', 'not_league_owner', 'a stranger cannot create an invite');
select is(public.claim_match_referee('c0000000-0000-0000-0000-00000000000a', 'wrongwrongwrongwrongwr'), current_setting('test.generic')::jsonb, 'a wrong token returns the generic error');
select throws_ok($$ select public.start_match('c0000000-0000-0000-0000-00000000000a', true) $$, '42501', 'not_match_referee', 'a stranger cannot start a match');
select throws_ok($$ select public.push_match_live('c0000000-0000-0000-0000-00000000000a', 1, current_setting('test.base')::jsonb) $$, '42501', 'not_match_referee', 'a stranger cannot push live state');
select throws_ok($$ select public.submit_match_result('c0000000-0000-0000-0000-00000000000a', 3::smallint, 0::smallint, '{"sets":[]}'::jsonb) $$, '42501', 'not_match_referee', 'a stranger cannot submit a result');
select throws_ok($$ select public.set_match_stats_status('c0000000-0000-0000-0000-00000000000a', 'recording') $$, '42501', 'not_match_participant', 'a stranger cannot set the stats status');

-- 26-38: referee R claims MA with the owner's token and runs the match
select set_config('request.jwt.claims', '{"sub":"cccccccc-0000-0000-0000-000000000003","role":"authenticated"}', true);
select is(public.claim_match_referee('c0000000-0000-0000-0000-00000000000a', current_setting('test.inv_ma')::jsonb ->> 'token') ->> 'match_id',
  'c0000000-0000-0000-0000-00000000000a', 'the referee claims the match with the token and gets its header');
select is(public.claim_match_referee('c0000000-0000-0000-0000-00000000000a', current_setting('test.inv_ma')::jsonb ->> 'token') ->> 'league_name',
  'Public Cup', 'a repeated claim by the same user is idempotent and returns the header');
select is(public.claim_match_referee('c0000000-0000-0000-0000-00000000000a', current_setting('test.inv_ma')::jsonb ->> 'token') -> 'home' ->> 'name',
  'Alpha', 'the header names the home team');
select is((select status::text from public.match_referees where match_id = 'c0000000-0000-0000-0000-00000000000a' and referee_user_id = 'cccccccc-0000-0000-0000-000000000003'),
  'confirmed', 'a claim creates a confirmed assignment (S63)');
select is((public.start_match('c0000000-0000-0000-0000-00000000000a', true) ->> 'rev')::int, 0, 'the referee starts the match and gets the live row at rev 0');
select is((select started_by from public.matches where id = 'c0000000-0000-0000-0000-00000000000a'), 'cccccccc-0000-0000-0000-000000000003'::uuid, 'started_by is the referee');
select throws_ok($$ select public.start_match('c0000000-0000-0000-0000-00000000000a', true) $$, 'P0001', 'match_already_started', 'a double start is refused');
select throws_ok($$ select public.push_match_live('c0000000-0000-0000-0000-00000000000a', 1, current_setting('test.base')::jsonb || '{"current_set":6}') $$, 'P0001', 'invalid_live_payload', 'current_set above 5 is refused');
select throws_ok($$ select public.push_match_live('c0000000-0000-0000-0000-00000000000a', 1, current_setting('test.base')::jsonb || '{"home_points":100}') $$, 'P0001', 'invalid_live_payload', 'home_points above 99 is refused');
select throws_ok($$ select public.push_match_live('c0000000-0000-0000-0000-00000000000a', 1, current_setting('test.base')::jsonb || '{"home_sets":4}') $$, 'P0001', 'invalid_live_payload', 'home_sets above 3 is refused');
select throws_ok($$ select public.push_match_live('c0000000-0000-0000-0000-00000000000a', 1, current_setting('test.base')::jsonb || '{"away_points":-1}') $$, 'P0001', 'invalid_live_payload', 'a negative score is refused');
select throws_ok($$ select public.push_match_live('c0000000-0000-0000-0000-00000000000a', 1, current_setting('test.base')::jsonb || '{"completed_sets":{"home":25,"away":20}}') $$, 'P0001', 'invalid_live_payload', 'completed_sets must be an array');
select throws_ok($$ select public.push_match_live('c0000000-0000-0000-0000-00000000000a', 1, current_setting('test.base')::jsonb || '{"completed_sets":[{"home":25,"away":20},{"home":25,"away":20},{"home":25,"away":20},{"home":25,"away":20},{"home":25,"away":20},{"home":25,"away":20}]}') $$, 'P0001', 'invalid_live_payload', 'completed_sets holds at most 5 sets');
select throws_ok($$ select public.push_match_live('c0000000-0000-0000-0000-00000000000a', 1, current_setting('test.base')::jsonb || '{"completed_sets":[{"home":100,"away":20}]}') $$, 'P0001', 'invalid_live_payload', 'a completed set score above 99 is refused');
select throws_ok($$ select public.push_match_live('c0000000-0000-0000-0000-00000000000a', 1, current_setting('test.base')::jsonb || '{"completed_sets":[{"home":25,"away":20,"extra":1}]}') $$, 'P0001', 'invalid_live_payload', 'a completed set with an extra key is refused');
select throws_ok($$ select public.push_match_live('c0000000-0000-0000-0000-00000000000a', 1, current_setting('test.base')::jsonb || '{"serving":"left"}') $$, 'P0001', 'invalid_live_payload', 'serving must be home, away or null');
select throws_ok($$ select public.push_match_live('c0000000-0000-0000-0000-00000000000a', 1, current_setting('test.base')::jsonb || '{"home_points":"5"}') $$, 'P0001', 'invalid_live_payload', 'a score sent as a string is refused');
select throws_ok($$ select public.push_match_live('c0000000-0000-0000-0000-00000000000a', 1, current_setting('test.base')::jsonb - 'away_sets') $$, 'P0001', 'invalid_live_payload', 'a missing field is refused');
select throws_ok($$ select public.push_match_live('c0000000-0000-0000-0000-00000000000a', 1, current_setting('test.base')::jsonb || '{"current_set":3}') $$, 'P0001', 'invalid_live_payload', 'completed_sets must hold current_set minus 1 sets');
select throws_ok($$ select public.push_match_live('c0000000-0000-0000-0000-00000000000a', 1000001, current_setting('test.base')::jsonb) $$, 'P0001', 'invalid_live_payload', 'a rev above 1000000 is refused');
select throws_ok($$ select public.push_match_live('c0000000-0000-0000-0000-00000000000a', 1, current_setting('test.base')::jsonb || '{"home_points":1.5}') $$, 'P0001', 'invalid_live_payload', 'a fractional score is refused');
select throws_ok($$ select public.push_match_live('c0000000-0000-0000-0000-00000000000a', -1, current_setting('test.base')::jsonb) $$, 'P0001', 'invalid_live_payload', 'a negative rev is refused');
select is((public.push_match_live('c0000000-0000-0000-0000-00000000000a', 1, current_setting('test.base')::jsonb) ->> 'rev')::int, 1, 'a valid push stores the live state at rev 1');
select is((public.push_match_live('c0000000-0000-0000-0000-00000000000a', 1, current_setting('test.base')::jsonb || '{"home_points":50}') ->> 'home_points')::int, 10, 'a stale rev returns the stored row unchanged');
select is((public.push_match_live('c0000000-0000-0000-0000-00000000000a', 0, current_setting('test.base')::jsonb) ->> 'rev')::int, 1, 'a lower rev is ignored too');
select is((public.push_match_live('c0000000-0000-0000-0000-00000000000a', 2, current_setting('test.base')::jsonb || '{"home_points":12,"serving":"away"}') ->> 'home_points')::int, 12, 'a higher rev updates the live state');
select is((select rev from public.match_live where match_id = 'c0000000-0000-0000-0000-00000000000a'), 2, 'the stored rev is 2');
-- final states before submit: 3-0 (three sets, current_set 3) and 3-2 (five sets, current_set 5) are accepted
select is((public.push_match_live('c0000000-0000-0000-0000-00000000000a', 3, '{"current_set":3,"home_points":25,"away_points":14,"home_sets":3,"away_sets":0,"completed_sets":[{"home":25,"away":10},{"home":25,"away":12},{"home":25,"away":14}],"serving":null}'::jsonb) ->> 'home_sets')::int, 3, 'a 3-0 final state is accepted (completed sets = current_set)');
select is((public.push_match_live('c0000000-0000-0000-0000-00000000000a', 4, '{"current_set":5,"home_points":15,"away_points":13,"home_sets":2,"away_sets":3,"completed_sets":[{"home":25,"away":20},{"home":20,"away":25},{"home":25,"away":20},{"home":20,"away":25},{"home":13,"away":15}],"serving":null}'::jsonb) ->> 'away_sets')::int, 3, 'a 3-2 final state is accepted (five completed sets)');
select throws_ok($$ select public.push_match_live('c0000000-0000-0000-0000-00000000000a', 5, '{"current_set":5,"home_points":10,"away_points":5,"home_sets":3,"away_sets":0,"completed_sets":[{"home":25,"away":10},{"home":25,"away":12},{"home":25,"away":14}]}'::jsonb) $$, 'P0001', 'invalid_live_payload', 'a final state with three completed sets for current_set 5 is refused');

-- 39-41: stats flag while live
select lives_ok($$ select public.set_match_stats_status('c0000000-0000-0000-0000-00000000000a', 'recording') $$, 'the referee flags statistics as recording while the match is live');
select is((select stats_status from public.matches where id = 'c0000000-0000-0000-0000-00000000000a'), 'recording', 'stats_status is recording');
select throws_ok($$ select public.set_match_stats_status('c0000000-0000-0000-0000-00000000000a', 'shared') $$, 'P0001', 'invalid_stats_status', 'only recording or available are accepted');

-- 42-44: the final result (3-0) through the RPC
select lives_ok($$ select public.submit_match_result('c0000000-0000-0000-0000-00000000000a', 3::smallint, 0::smallint,
  '{"sets":[{"home":25,"away":20},{"home":25,"away":22},{"home":25,"away":18}]}'::jsonb) $$, 'the referee submits the final result');
select is((select status::text from public.matches where id = 'c0000000-0000-0000-0000-00000000000a'), 'SCHEDULED', 'the match is not finished until the owner approves (S65)');
select is((select count(*)::int from public.match_live where match_id = 'c0000000-0000-0000-0000-00000000000a'), 1, 'the live row stays until the owner decides');
select set_config('request.jwt.claims', '{"sub":"aaaaaaaa-0000-0000-0000-000000000001","role":"authenticated"}', true);
select lives_ok($$ select public.approve_match_result('c0000000-0000-0000-0000-00000000000a') $$, 'the owner approves the referee result');
select is((select status::text from public.matches where id = 'c0000000-0000-0000-0000-00000000000a'), 'FINISHED', 'the match is finished after approval');
select is((select count(*)::int from public.match_live where match_id = 'c0000000-0000-0000-0000-00000000000a'), 0, 'the live row is removed on approval');
select set_config('request.jwt.claims', '{"sub":"cccccccc-0000-0000-0000-000000000003","role":"authenticated"}', true);

-- 45-50: a finished match takes no more referee writes
select throws_ok($$ select public.submit_match_result('c0000000-0000-0000-0000-00000000000a', 3::smallint, 0::smallint, '{"sets":[{"home":25,"away":20},{"home":25,"away":22},{"home":25,"away":18}]}'::jsonb) $$, 'P0001', 'match_finished', 'a second submit is refused');
select throws_ok($$ select public.push_match_live('c0000000-0000-0000-0000-00000000000a', 3, current_setting('test.base')::jsonb) $$, 'P0001', 'match_finished', 'no push after the finish');
select throws_ok($$ select public.start_match('c0000000-0000-0000-0000-00000000000a', true) $$, 'P0001', 'match_finished', 'a finished match cannot be started');
select lives_ok($$ select public.set_match_stats_status('c0000000-0000-0000-0000-00000000000a', 'available') $$, 'statistics can be flagged available within 24 hours after the finish');
select is((select stats_status from public.matches where id = 'c0000000-0000-0000-0000-00000000000a'), 'available', 'stats_status is available');

-- 51-53: the same end state as an owner entry (checked as postgres for the log, as owner for standings)
reset role;
select is((select count(*)::int from public.match_result_log
  where match_id = 'c0000000-0000-0000-0000-00000000000a' and kind = 'entered' and changed_by = 'aaaaaaaa-0000-0000-0000-000000000001'::uuid
  and source = 'referee_proposal' and referee_user_id = 'cccccccc-0000-0000-0000-000000000003'::uuid),
  1, 'match_result_log records the owner as changed_by of the approval and the referee as the source (S65)');
select set_config('request.jwt.claims', '{"sub":"aaaaaaaa-0000-0000-0000-000000000001","role":"authenticated"}', true);
set local role authenticated;
select lives_ok($$ update public.matches set status = 'FINISHED', home_score = 3, away_score = 0,
  set_scores = '{"sets":[{"home":25,"away":20},{"home":25,"away":22},{"home":25,"away":18}]}'::jsonb
  where id = 'c0000000-0000-0000-0000-00000000000b' $$, 'the owner enters the same 3-0 result for match B directly');
select is(
  (select row(wins, losses, points, sets_won, sets_lost, matches_played) from public.league_standings where team_id = 'a1000000-0000-0000-0000-000000000001'),
  (select row(wins, losses, points, sets_won, sets_lost, matches_played) from public.league_standings where team_id = 'a1000000-0000-0000-0000-000000000003'),
  'standings of the referee-entered match equal the owner-entered one');
reset role;
select is((select status::text from public.leagues where id = '11111111-1111-1111-1111-111111111111'), 'STARTED',
  'the league status is what an owner entry produces (STARTED while matches remain)');

-- 56-60: token lifecycle on MD (R is the referee of MD after the first claim)
set local role authenticated;
select set_config('request.jwt.claims', '{"sub":"aaaaaaaa-0000-0000-0000-000000000001","role":"authenticated"}', true);
select set_config('test.inv_md1', public.create_referee_invite('c0000000-0000-0000-0000-00000000000d')::text, true);
select set_config('request.jwt.claims', '{"sub":"cccccccc-0000-0000-0000-000000000003","role":"authenticated"}', true);
select is(public.claim_match_referee('c0000000-0000-0000-0000-00000000000d', 'wrongwrongwrongwrongwr'), current_setting('test.generic')::jsonb, 'a wrong token for match D returns the generic error');
select set_config('request.jwt.claims', '{"sub":"aaaaaaaa-0000-0000-0000-000000000001","role":"authenticated"}', true);
select set_config('test.inv_md2', public.create_referee_invite('c0000000-0000-0000-0000-00000000000d')::text, true);
reset role;
update public.match_referee_invites set expires_at = now() - interval '1 minute'
  where match_id = 'c0000000-0000-0000-0000-00000000000d' and revoked_at is null;
set local role authenticated;
select set_config('request.jwt.claims', '{"sub":"cccccccc-0000-0000-0000-000000000003","role":"authenticated"}', true);
select is(public.claim_match_referee('c0000000-0000-0000-0000-00000000000d', current_setting('test.inv_md2')::jsonb ->> 'token'), current_setting('test.generic')::jsonb, 'an expired token returns the generic error');
select is(public.claim_match_referee('c0000000-0000-0000-0000-00000000000d', current_setting('test.inv_md1')::jsonb ->> 'token'), current_setting('test.generic')::jsonb, 'a token revoked by a newer invite returns the generic error');
select set_config('request.jwt.claims', '{"sub":"aaaaaaaa-0000-0000-0000-000000000001","role":"authenticated"}', true);
select set_config('test.inv_md3', public.create_referee_invite('c0000000-0000-0000-0000-00000000000d')::text, true);
select set_config('request.jwt.claims', '{"sub":"cccccccc-0000-0000-0000-000000000003","role":"authenticated"}', true);
select is(public.claim_match_referee('c0000000-0000-0000-0000-00000000000d', current_setting('test.inv_md3')::jsonb ->> 'token') ->> 'match_id',
  'c0000000-0000-0000-0000-00000000000d', 'a valid token claims match D');
select is(public.claim_match_referee('c0000000-0000-0000-0000-00000000000d', current_setting('test.inv_md3')::jsonb ->> 'token') ->> 'match_id',
  'c0000000-0000-0000-0000-00000000000d', 'the same user repeats the claim of match D (idempotent)');

-- 61: single use: another user with the claimed token gets the generic error
select set_config('request.jwt.claims', '{"sub":"bbbbbbbb-0000-0000-0000-000000000002","role":"authenticated"}', true);
select is(public.claim_match_referee('c0000000-0000-0000-0000-00000000000d', current_setting('test.inv_md3')::jsonb ->> 'token'), current_setting('test.generic')::jsonb, 'a claimed token cannot be reused by another user');

-- 62-63: second claimant D: one active referee per match
select set_config('request.jwt.claims', '{"sub":"aaaaaaaa-0000-0000-0000-000000000001","role":"authenticated"}', true);
select set_config('test.inv_md4', public.create_referee_invite('c0000000-0000-0000-0000-00000000000d')::text, true);
select set_config('request.jwt.claims', '{"sub":"dddddddd-0000-0000-0000-000000000004","role":"authenticated"}', true);
select throws_ok($$ select public.claim_match_referee('c0000000-0000-0000-0000-00000000000d', current_setting('test.inv_md4')::jsonb ->> 'token') $$, 'P0001', 'match_already_has_referee', 'a second referee cannot claim a match that has one');
select is((select count(*)::int from (select public.claim_match_referee('c0000000-0000-0000-0000-00000000000d', 'nope-' || n) as r from generate_series(1, 5) as g(n)) x
  where x.r = current_setting('test.generic')::jsonb), 5, 'five failed claims by one user each return the generic error');

-- 64-66: rate limit: the sixth attempt is refused even with a valid token, and the token is not consumed
select throws_ok($$ select public.claim_match_referee('c0000000-0000-0000-0000-00000000000d', current_setting('test.inv_md4')::jsonb ->> 'token') $$, 'P0001', 'claim_rate_limited', 'the sixth claim within 10 minutes is rate limited');
reset role;
select is((select count(*)::int from public.match_referee_claim_attempts
  where user_id = 'dddddddd-0000-0000-0000-000000000004' and match_id = 'c0000000-0000-0000-0000-00000000000d'), 5, 'five failed attempts are recorded for that user and match');
select is((select count(*)::int from public.match_referee_invites
  where match_id = 'c0000000-0000-0000-0000-00000000000d' and claimed_at is null and revoked_at is null), 1, 'the rate-limited claim did not consume the open token');

-- 67: the token of match D cannot claim match A
set local role authenticated;
select set_config('request.jwt.claims', '{"sub":"cccccccc-0000-0000-0000-000000000003","role":"authenticated"}', true);
select is(public.claim_match_referee('c0000000-0000-0000-0000-00000000000a', current_setting('test.inv_md3')::jsonb ->> 'token'), current_setting('test.generic')::jsonb, 'a token of match D does not claim match A');

-- the owner cannot lift the lock with a plain set_config: authenticated is not a bypass (current_user check)
select set_config('request.jwt.claims', '{"sub":"aaaaaaaa-0000-0000-0000-000000000001","role":"authenticated"}', true);
select set_config('app.referee_rpc', 'on', true);
select throws_ok($$ update public.matches set started_at = now() where id = 'c0000000-0000-0000-0000-00000000000d' $$, 'P0001', 'match_state_rpc_only', 'a plain set_config as authenticated does not lift the lock on started_at');
select set_config('app.referee_rpc', 'off', true);

-- 68-69: stored tokens are hashes only
reset role;
select is((select count(*)::int from public.match_referee_invites where token_hash = convert_to(current_setting('test.inv_md3')::jsonb ->> 'token', 'UTF8')),
  0, 'no invite row stores the plain token');
select is((select token_hash from public.match_referee_invites where match_id = 'c0000000-0000-0000-0000-00000000000d' and claimed_at is not null),
  extensions.digest(convert_to(current_setting('test.inv_md3')::jsonb ->> 'token', 'UTF8'), 'sha256'), 'the stored value is the sha256 of the token');

-- 70-72: invite TTL (MS is 2 hours away: 6 h rule; MP started 6 hours ago: 30 minute floor)
set local role authenticated;
select set_config('request.jwt.claims', '{"sub":"aaaaaaaa-0000-0000-0000-000000000001","role":"authenticated"}', true);
select set_config('test.inv_ms', public.create_referee_invite('c0000000-0000-0000-0000-00000000000f')::text, true);
select ok((current_setting('test.inv_ms')::jsonb ->> 'expires_at')::timestamptz
  between now() + interval '7 hours 55 minutes' and now() + interval '8 hours 1 minute', 'an invite for a match 2 hours away expires 6 hours after its start');
select set_config('test.inv_mp', public.create_referee_invite('c0000000-0000-0000-0000-000000000010')::text, true);
select ok((current_setting('test.inv_mp')::jsonb ->> 'expires_at')::timestamptz
  between now() + interval '25 minutes' and now() + interval '35 minutes', 'an invite for a match that should have started gets the 30 minute minimum');
select throws_ok($$ select public.create_referee_invite('c0000000-0000-0000-0000-00000000000a') $$, 'P0001', 'match_finished', 'no invite for a finished match');

-- 73-82: match E: abort path and referee of one match fails on another
select set_config('request.jwt.claims', '{"sub":"aaaaaaaa-0000-0000-0000-000000000001","role":"authenticated"}', true);
select set_config('test.inv_me1', public.create_referee_invite('c0000000-0000-0000-0000-00000000000e')::text, true);
select set_config('request.jwt.claims', '{"sub":"dddddddd-0000-0000-0000-000000000004","role":"authenticated"}', true);
select is(public.claim_match_referee('c0000000-0000-0000-0000-00000000000e', current_setting('test.inv_me1')::jsonb ->> 'token') ->> 'match_id',
  'c0000000-0000-0000-0000-00000000000e', 'the second referee claims match E');
select set_config('request.jwt.claims', '{"sub":"aaaaaaaa-0000-0000-0000-000000000001","role":"authenticated"}', true);
select set_config('test.inv_me2', public.create_referee_invite('c0000000-0000-0000-0000-00000000000e')::text, true);
select set_config('request.jwt.claims', '{"sub":"dddddddd-0000-0000-0000-000000000004","role":"authenticated"}', true);
select throws_ok($$ select public.set_match_stats_status('c0000000-0000-0000-0000-00000000000e', 'recording') $$, 'P0001', 'stats_status_window_closed', 'statistics cannot be flagged before the start');
select is((public.start_match('c0000000-0000-0000-0000-00000000000e', false) ->> 'home_is_team_a'), 'false', 'a start takes the home/away mapping from the argument');
select throws_ok($$ select public.start_match('c0000000-0000-0000-0000-00000000000e', false) $$, 'P0001', 'match_already_started', 'the second referee cannot start the match twice');
select lives_ok($$ select public.set_match_stats_status('c0000000-0000-0000-0000-00000000000e', 'recording') $$, 'the second referee flags statistics while live');
select throws_ok($$ select public.abort_live_match('c0000000-0000-0000-0000-00000000000e') $$, '42501', 'not_league_owner', 'a referee cannot abort the match');
select throws_ok($$ select public.start_match('c0000000-0000-0000-0000-00000000000d', true) $$, '42501', 'not_match_referee', 'a referee of match E cannot start match D');
select throws_ok($$ select public.push_match_live('c0000000-0000-0000-0000-00000000000d', 1, current_setting('test.base')::jsonb) $$, '42501', 'not_match_referee', 'a referee of match E cannot push match D');
select throws_ok($$ select public.submit_match_result('c0000000-0000-0000-0000-00000000000d', 3::smallint, 0::smallint, '{"sets":[]}'::jsonb) $$, '42501', 'not_match_referee', 'a referee of match E cannot submit match D');
select throws_ok($$ select public.set_match_stats_status('c0000000-0000-0000-0000-00000000000b', 'recording') $$, '42501', 'not_match_participant', 'a referee of match E cannot flag match B');

-- 83-88: the owner's direct writes are refused while live, then abort restores the scheduled state
select set_config('request.jwt.claims', '{"sub":"aaaaaaaa-0000-0000-0000-000000000001","role":"authenticated"}', true);
select throws_ok($$ select public.create_referee_invite('c0000000-0000-0000-0000-00000000000e') $$, 'P0001', 'match_already_started', 'no invite once the match is live');
select throws_ok($$ update public.matches set status = 'FINISHED', home_score = 3, away_score = 0,
  set_scores = '{"sets":[{"home":25,"away":20},{"home":25,"away":22},{"home":25,"away":18}]}'::jsonb
  where id = 'c0000000-0000-0000-0000-00000000000e' $$, 'P0001', 'match_is_live', 'the owner cannot finish a live match directly');
select throws_ok($$ update public.matches set set_scores = '{"sets":[{"home":25,"away":20},{"home":25,"away":22},{"home":25,"away":18}]}'::jsonb
  where id = 'c0000000-0000-0000-0000-00000000000e' $$, 'P0001', 'match_is_live', 'the owner cannot change set_scores of a live match directly');
select lives_ok($$ select public.abort_live_match('c0000000-0000-0000-0000-00000000000e') $$, 'the owner aborts the live match');
reset role;
select ok((select started_at is null and started_by is null from public.matches where id = 'c0000000-0000-0000-0000-00000000000e'),
  'abort clears started_at and started_by');
select is((select stats_status from public.matches where id = 'c0000000-0000-0000-0000-00000000000e'), 'none', 'abort resets stats_status');
select is((select count(*)::int from public.match_live where match_id = 'c0000000-0000-0000-0000-00000000000e'), 0, 'abort removes the live row');
select is((select count(*)::int from public.match_referees where match_id = 'c0000000-0000-0000-0000-00000000000e'), 0, 'abort removes the referees of the match');
select ok((select revoked_at is not null from public.match_referee_invites
  where match_id = 'c0000000-0000-0000-0000-00000000000e' and token_hash = extensions.digest(convert_to(current_setting('test.inv_me2')::jsonb ->> 'token', 'UTF8'), 'sha256')),
  'abort revokes the open invite of the match');
set local role authenticated;
select set_config('request.jwt.claims', '{"sub":"dddddddd-0000-0000-0000-000000000004","role":"authenticated"}', true);
select throws_ok($$ select public.push_match_live('c0000000-0000-0000-0000-00000000000e', 3, current_setting('test.base')::jsonb) $$, '42501', 'not_match_referee', 'an aborted referee loses write access at once');
select is(public.claim_match_referee('c0000000-0000-0000-0000-00000000000e', current_setting('test.inv_me2')::jsonb ->> 'token'), current_setting('test.generic')::jsonb, 'a revoked invite cannot be claimed');

-- 89: after the abort the owner may write the match directly again
select set_config('request.jwt.claims', '{"sub":"aaaaaaaa-0000-0000-0000-000000000001","role":"authenticated"}', true);
select lives_ok($$ update public.matches set status = 'FINISHED', home_score = 3, away_score = 0,
  set_scores = '{"sets":[{"home":25,"away":20},{"home":25,"away":22},{"home":25,"away":18}]}'::jsonb
  where id = 'c0000000-0000-0000-0000-00000000000e' $$, 'after an abort the owner can enter the result directly');

-- 90-95: no client reads the invites or the attempts table
set local role authenticated;
select set_config('request.jwt.claims', '{"sub":"cccccccc-0000-0000-0000-000000000003","role":"authenticated"}', true);
select throws_ok($$ select count(*) from public.match_referee_invites $$, '42501', null, 'a referee cannot select match_referee_invites');
select set_config('request.jwt.claims', '{"sub":"aaaaaaaa-0000-0000-0000-000000000001","role":"authenticated"}', true);
select throws_ok($$ select count(*) from public.match_referee_invites $$, '42501', null, 'the owner cannot select match_referee_invites');
select throws_ok($$ select count(*) from public.match_referee_claim_attempts $$, '42501', null, 'the owner cannot select the attempts table');
select throws_ok($$ insert into public.match_referee_claim_attempts (user_id, match_id) values
  ('aaaaaaaa-0000-0000-0000-000000000001', 'c0000000-0000-0000-0000-00000000000a') $$, '42501', null, 'a client cannot insert attempts');
reset role;
set local role anon;
select throws_ok($$ select count(*) from public.match_referee_invites $$, '42501', null, 'anon cannot select match_referee_invites');
select throws_ok($$ select count(*) from public.match_referee_claim_attempts $$, '42501', null, 'anon cannot select the attempts table');
reset role;

-- referee deletion after start_match and after submit_match_result (the league keeps the owner as updated_by)
set local role authenticated;
select set_config('request.jwt.claims', '{"sub":"ffffffff-0000-0000-0000-000000000006","role":"authenticated"}', true);
select is(public.claim_match_referee('c0000000-0000-0000-0000-00000000000f', current_setting('test.inv_ms')::jsonb ->> 'token') ->> 'match_id',
  'c0000000-0000-0000-0000-00000000000f', 'a referee claims match S with the owner token');
select lives_ok($$ select public.start_match('c0000000-0000-0000-0000-00000000000f', true) $$, 'the referee starts match S');
select set_config('request.jwt.claims', '{"sub":"aaaaaaaa-0000-0000-0000-000000000001","role":"authenticated"}', true);
select set_config('app.referee_rpc', 'on', true);
select throws_ok($$ update public.matches set status = 'FINISHED', home_score = 3, away_score = 0,
  set_scores = '{"sets":[{"home":25,"away":20},{"home":25,"away":22},{"home":25,"away":18}]}'::jsonb
  where id = 'c0000000-0000-0000-0000-00000000000f' $$, 'P0001', 'match_is_live', 'a plain set_config as authenticated does not lift the lock on a live match');
select set_config('app.referee_rpc', 'off', true);
reset role;
select set_config('request.jwt.claims', '', true);
select lives_ok($$ delete from auth.users where id = 'ffffffff-0000-0000-0000-000000000006' $$, 'deleting the referee after start_match succeeds');

set local role authenticated;
select set_config('request.jwt.claims', '{"sub":"ffffffff-0000-0000-0000-000000000007","role":"authenticated"}', true);
select is(public.claim_match_referee('c0000000-0000-0000-0000-00000000000b', 'wrongwrongwrongwrongwr') ->> 'error', 'invalid_or_expired_claim', 'a wrong token for match B is refused');
select is(public.claim_match_referee('c0000000-0000-0000-0000-000000000010', current_setting('test.inv_mp')::jsonb ->> 'token') ->> 'match_id',
  'c0000000-0000-0000-0000-000000000010', 'a second referee claims match P');
select lives_ok($$ select public.start_match('c0000000-0000-0000-0000-000000000010', true) $$, 'the second referee starts match P');
select lives_ok($$ select public.submit_match_result('c0000000-0000-0000-0000-000000000010', 3::smallint, 0::smallint,
  '{"sets":[{"home":25,"away":20},{"home":25,"away":22},{"home":25,"away":18}]}'::jsonb) $$, 'the second referee submits match P');
reset role;
-- no caller during the cascade (as a service-side deletion): auth.uid() must be null
select set_config('request.jwt.claims', '', true);
select lives_ok($$ delete from auth.users where id = 'ffffffff-0000-0000-0000-000000000007' $$, 'deleting the referee after submit_match_result succeeds');
select is((select updated_by from public.leagues where id = '11111111-1111-1111-1111-111111111111'), 'aaaaaaaa-0000-0000-0000-000000000001'::uuid,
  'the league keeps the owner as updated_by after referee writes');

-- decision 0002 and S69: a FINISHED referee match is write-once for direct updates; the owner corrects it
-- through correct_match_result (logged as corrected). Live matches stay locked.
set local role authenticated;
select set_config('request.jwt.claims', '{"sub":"aaaaaaaa-0000-0000-0000-000000000001","role":"authenticated"}', true);
select throws_ok($$ update public.matches set set_scores = '{"sets":[{"home":25,"away":10},{"home":25,"away":12},{"home":25,"away":14}]}'::jsonb
  where id = 'c0000000-0000-0000-0000-00000000000a' $$, 'P0001', 'result_already_submitted', 'the owner cannot change the set scores of a finished referee match directly (S69)');
select lives_ok($$ select public.correct_match_result('c0000000-0000-0000-0000-00000000000a', 3::smallint, 0::smallint,
  '{"sets":[{"home":25,"away":10},{"home":25,"away":12},{"home":25,"away":14}]}'::jsonb, 'set scores entered wrong by the referee') $$,
  'the owner corrects the set scores of a finished referee match through correct_match_result');
reset role;
select is((select count(*)::int from public.match_result_log
  where match_id = 'c0000000-0000-0000-0000-00000000000a' and kind = 'corrected' and changed_by = 'aaaaaaaa-0000-0000-0000-000000000001'::uuid),
  1, 'the owner correction is logged as corrected');

-- a started FINISHED referee match cannot be reopened by the owner; the referee cannot re-submit it
set local role authenticated;
select set_config('request.jwt.claims', '{"sub":"aaaaaaaa-0000-0000-0000-000000000001","role":"authenticated"}', true);
select throws_ok($$ update public.matches set status = 'SCHEDULED' where id = 'c0000000-0000-0000-0000-00000000000a' $$, 'P0001', 'result_already_submitted', 'the owner cannot reopen a finished referee match (S69 guard fires before the S86 live lock)');
select set_config('request.jwt.claims', '{"sub":"cccccccc-0000-0000-0000-000000000003","role":"authenticated"}', true);
select throws_ok($$ select public.submit_match_result('c0000000-0000-0000-0000-00000000000a', 3::smallint, 0::smallint,
  '{"sets":[{"home":25,"away":20},{"home":25,"away":22},{"home":25,"away":18}]}'::jsonb) $$, 'P0001', 'match_finished', 'the referee cannot re-submit a finished match');
-- S69: a finished match that never started can no longer be reopened by a direct update either
select set_config('request.jwt.claims', '{"sub":"aaaaaaaa-0000-0000-0000-000000000001","role":"authenticated"}', true);
select throws_ok($$ update public.matches set status = 'SCHEDULED', home_score = null, away_score = null, set_scores = null
  where id = 'c0000000-0000-0000-0000-00000000000b' $$, 'P0001', 'result_already_submitted', 'the owner cannot reopen a finished match that never started (S69)');
reset role;

-- finish
select * from finish();
rollback;
