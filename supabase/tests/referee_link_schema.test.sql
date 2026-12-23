-- referee link schema (S86 slice A1a): new tables and columns, RLS and grants of match_referees,
-- match_referee_invites and match_live, assigned-referee read of a private match, the live lock trigger on matches,
-- and cascades. Writes through RPCs are tested in slice A1b.
begin;
create extension if not exists pgtap with schema extensions;
select plan(54);

-- users: A owns both leagues, B is a stranger, R and D are referees (R of m2 and m4, D of m4)
insert into auth.users (id, email) values
  ('aaaaaaaa-0000-0000-0000-000000000001', 'owner@test.io'),
  ('bbbbbbbb-0000-0000-0000-000000000002', 'stranger@test.io'),
  ('cccccccc-0000-0000-0000-000000000003', 'referee@test.io'),
  ('dddddddd-0000-0000-0000-000000000004', 'referee2@test.io'),
  ('55555555-0000-0000-0000-000000000005', 'issuer@test.io'),
  ('66666666-0000-0000-0000-000000000006', 'started@test.io');

-- L_PUB is public, L_PRIV is private (owner A)
insert into public.leagues (id, name, season_name, user_id, start_date, created_by, updated_by, is_public) values
  ('11111111-1111-1111-1111-111111111111', 'Public', '2026', 'aaaaaaaa-0000-0000-0000-000000000001', now() + interval '30 days', 'aaaaaaaa-0000-0000-0000-000000000001', 'aaaaaaaa-0000-0000-0000-000000000001', true),
  ('22222222-2222-2222-2222-222222222222', 'Private', '2026', 'aaaaaaaa-0000-0000-0000-000000000001', now() + interval '30 days', 'aaaaaaaa-0000-0000-0000-000000000001', 'aaaaaaaa-0000-0000-0000-000000000001', false);
insert into public.teams (id, league_id, name) values
  ('a1111111-1111-1111-1111-111111111111', '11111111-1111-1111-1111-111111111111', 'U1'),
  ('a1111111-1111-1111-1111-222222222222', '11111111-1111-1111-1111-111111111111', 'U2'),
  ('a2222222-2222-2222-2222-111111111111', '22222222-2222-2222-2222-222222222222', 'P1'),
  ('a2222222-2222-2222-2222-222222222222', '22222222-2222-2222-2222-222222222222', 'P2');
-- m1 public league, m2 private league (R assigned), m4 private league (R and D assigned, invite, live row)
insert into public.matches (id, league_id, home_team_id, away_team_id, scheduled_at) values
  ('c1111111-1111-1111-1111-111111111111', '11111111-1111-1111-1111-111111111111', 'a1111111-1111-1111-1111-111111111111', 'a1111111-1111-1111-1111-222222222222', now() + interval '31 days'),
  ('c2222222-2222-2222-2222-222222222222', '22222222-2222-2222-2222-222222222222', 'a2222222-2222-2222-2222-111111111111', 'a2222222-2222-2222-2222-222222222222', now() + interval '31 days'),
  ('c4444444-4444-4444-4444-444444444444', '22222222-2222-2222-2222-222222222222', 'a2222222-2222-2222-2222-111111111111', 'a2222222-2222-2222-2222-222222222222', now() + interval '32 days'),
  ('55555555-5555-5555-5555-555555555555', '22222222-2222-2222-2222-222222222222', 'a2222222-2222-2222-2222-111111111111', 'a2222222-2222-2222-2222-222222222222', now() + interval '33 days');

-- status is set explicitly: the column default is pending since S63 (these assignments are confirmed)
insert into public.match_referees (match_id, referee_user_id, assigned_by, source, status) values
  ('c2222222-2222-2222-2222-222222222222', 'cccccccc-0000-0000-0000-000000000003', 'aaaaaaaa-0000-0000-0000-000000000001', 'owner', 'confirmed'),
  ('c4444444-4444-4444-4444-444444444444', 'cccccccc-0000-0000-0000-000000000003', 'aaaaaaaa-0000-0000-0000-000000000001', 'owner', 'confirmed'),
  ('c4444444-4444-4444-4444-444444444444', 'dddddddd-0000-0000-0000-000000000004', 'aaaaaaaa-0000-0000-0000-000000000001', 'owner', 'declined');
insert into public.match_referee_invites (match_id, token_hash, created_by, expires_at) values
  ('c4444444-4444-4444-4444-444444444444', decode(repeat('ab', 32), 'hex'), 'aaaaaaaa-0000-0000-0000-000000000001', now() + interval '1 hour');
insert into public.match_live (match_id, rev, home_is_team_a, current_set, home_points, away_points, home_sets, away_sets) values
  ('c1111111-1111-1111-1111-111111111111', 0, true, 1, 0, 0, 0, 0),
  ('c2222222-2222-2222-2222-222222222222', 0, true, 1, 0, 0, 0, 0),
  ('c4444444-4444-4444-4444-444444444444', 0, true, 1, 0, 0, 0, 0);

-- invite on m1: created by E (issuer), claimed by D (referee); E and D are deleted later
insert into public.match_referee_invites (match_id, token_hash, created_by, claimed_by, claimed_at, expires_at) values
  ('c1111111-1111-1111-1111-111111111111', decode(repeat('cd', 32), 'hex'), '55555555-0000-0000-0000-000000000005', 'dddddddd-0000-0000-0000-000000000004', now(), now() + interval '1 hour');

-- m1 is live: start it through the RPC setting, then switch the setting off again (transaction-local)
select set_config('app.referee_rpc', 'on', true);
update public.matches set started_at = now(), started_by = 'aaaaaaaa-0000-0000-0000-000000000001'
  where id = 'c1111111-1111-1111-1111-111111111111';
select set_config('app.referee_rpc', 'off', true);

-- m5 is live, started by G (deleted later)
select set_config('app.referee_rpc', 'on', true);
update public.matches set started_at = now(), started_by = '66666666-0000-0000-0000-000000000006'
  where id = '55555555-5555-5555-5555-555555555555';
select set_config('app.referee_rpc', 'off', true);

-- 1-5: schema
select ok((select relrowsecurity from pg_class where oid = 'public.match_referees'::regclass), 'RLS is enabled on match_referees');
select ok((select relrowsecurity from pg_class where oid = 'public.match_referee_invites'::regclass), 'RLS is enabled on match_referee_invites');
select ok((select relrowsecurity from pg_class where oid = 'public.match_live'::regclass), 'RLS is enabled on match_live');
select has_column('public', 'matches', 'started_at', 'matches has started_at');
select is((select count(*)::int from pg_policies where schemaname = 'public' and tablename = 'match_referee_invites'),
  0, 'match_referee_invites has no policy (no client access)');

-- 6-10: anon
set local role anon;
select set_config('request.jwt.claims', '{"role":"anon"}', true);
select throws_ok($$ select count(*) from public.match_referees $$, '42501', null, 'anon cannot select match_referees');
select throws_ok($$ select count(*) from public.match_referee_invites $$, '42501', null, 'anon cannot select match_referee_invites');
select throws_ok($$ insert into public.match_live (match_id, rev, home_is_team_a, current_set, home_points, away_points, home_sets, away_sets)
  values ('c1111111-1111-1111-1111-111111111111', 1, true, 1, 0, 0, 0, 0) $$, '42501', null, 'anon cannot insert match_live');
select is((select count(*)::int from public.match_live where match_id = 'c1111111-1111-1111-1111-111111111111'),
  1, 'anon reads match_live of a live match in a public league');
select is((select count(*)::int from public.match_live where match_id = 'c2222222-2222-2222-2222-222222222222'),
  0, 'anon cannot read match_live of a match in a private league');

-- 11-18: stranger (authenticated, no membership)
set local role authenticated;
select set_config('request.jwt.claims', '{"sub":"bbbbbbbb-0000-0000-0000-000000000002","role":"authenticated"}', true);
select throws_ok($$ select count(*) from public.match_referee_invites $$, '42501', null, 'stranger cannot select match_referee_invites');
select is((select count(*)::int from public.match_referees where match_id = 'c2222222-2222-2222-2222-222222222222'),
  0, 'stranger cannot see referees of a private match');
select throws_ok($$ insert into public.match_live (match_id, rev, home_is_team_a, current_set, home_points, away_points, home_sets, away_sets)
  values ('c1111111-1111-1111-1111-111111111111', 1, true, 1, 0, 0, 0, 0) $$, '42501', null, 'stranger cannot insert match_live');
select throws_ok($$ update public.match_live set rev = 5 where match_id = 'c1111111-1111-1111-1111-111111111111' $$, '42501', null, 'stranger cannot update match_live');
select throws_ok($$ delete from public.match_live where match_id = 'c1111111-1111-1111-1111-111111111111' $$, '42501', null, 'stranger cannot delete match_live');
select is((select count(*)::int from public.matches where id = 'c2222222-2222-2222-2222-222222222222'),
  0, 'unassigned user cannot read a match of a private league');
select is((select count(*)::int from public.match_live where match_id = 'c2222222-2222-2222-2222-222222222222'),
  0, 'unassigned user cannot read match_live of a private league');
select throws_ok($$ delete from public.match_referees where match_id = 'c2222222-2222-2222-2222-222222222222' $$, '42501', null,
  'stranger cannot delete referees of a private match (no delete privilege since S63)');

-- 19-29: owner (A)
select set_config('request.jwt.claims', '{"sub":"aaaaaaaa-0000-0000-0000-000000000001","role":"authenticated"}', true);
select throws_ok($$ select count(*) from public.match_referee_invites $$, '42501', null, 'owner cannot select match_referee_invites (hash is never read by clients)');
select throws_ok($$ insert into public.match_referees (match_id, referee_user_id) values
  ('c2222222-2222-2222-2222-222222222222', 'bbbbbbbb-0000-0000-0000-000000000002') $$, '42501', null, 'owner cannot insert match_referees directly');
select is((select count(*)::int from public.match_referees where match_id = 'c2222222-2222-2222-2222-222222222222'),
  1, 'owner reads the referees of own match');
select throws_ok($$ update public.matches set started_at = now() where id = 'c2222222-2222-2222-2222-222222222222' $$,
  'P0001', 'match_state_rpc_only', 'owner cannot set started_at directly');
select throws_ok($$ update public.matches set stats_status = 'recording' where id = 'c2222222-2222-2222-2222-222222222222' $$,
  'P0001', 'match_state_rpc_only', 'owner cannot set stats_status directly');
select throws_ok($$ update public.matches set status = 'FINISHED', home_score = 3, away_score = 0
  where id = 'c1111111-1111-1111-1111-111111111111' $$, 'P0001', 'match_is_live', 'owner cannot finish a live match directly');
select throws_ok($$ update public.matches set home_score = 3 where id = 'c1111111-1111-1111-1111-111111111111' $$,
  'P0001', 'match_is_live', 'owner cannot change the score of a live match directly');
select lives_ok($$ update public.matches set scheduled_at = now() + interval '40 days' where id = 'c1111111-1111-1111-1111-111111111111' $$,
  'owner can still update unrelated columns of a live match');
select throws_ok($$ update public.match_live set rev = 9 where match_id = 'c1111111-1111-1111-1111-111111111111' $$, '42501', null, 'owner cannot update match_live');
select throws_ok($$ delete from public.match_referees where match_id = 'c4444444-4444-4444-4444-444444444444'
  and referee_user_id = 'cccccccc-0000-0000-0000-000000000003' $$, '42501', null, 'owner cannot delete a referee row (S63: unassign is revoked)');
select is((select count(*)::int from public.match_referees where match_id = 'c4444444-4444-4444-4444-444444444444'),
  2, 'both referees of that match stay in the table');

-- 30-32: owner cannot insert a started match, nor change set_scores or status alone of a live match
select throws_ok($$ insert into public.matches (league_id, home_team_id, away_team_id, scheduled_at, started_at) values
  ('22222222-2222-2222-2222-222222222222', 'a2222222-2222-2222-2222-111111111111', 'a2222222-2222-2222-2222-222222222222', now(), now()) $$,
  'P0001', 'match_state_rpc_only', 'owner cannot insert a match with started_at set');
select throws_ok($$ update public.matches set set_scores = '{"sets":[{"home":25,"away":20}]}' where id = 'c1111111-1111-1111-1111-111111111111' $$,
  'P0001', 'match_is_live', 'owner cannot change set_scores alone of a live match');
select throws_ok($$ update public.matches set status = 'FINISHED' where id = 'c1111111-1111-1111-1111-111111111111' $$,
  'P0001', 'match_is_live', 'owner cannot change status alone of a live match');

-- 30-34: assigned referee R (private match m2 and m4, cannot write, reads own assignments)
select set_config('request.jwt.claims', '{"sub":"cccccccc-0000-0000-0000-000000000003","role":"authenticated"}', true);
select is((select count(*)::int from public.matches where id = 'c2222222-2222-2222-2222-222222222222'),
  1, 'assigned referee reads the match of a private league');
select is((select count(*)::int from public.match_live where match_id = 'c2222222-2222-2222-2222-222222222222'),
  1, 'assigned referee reads match_live of its private match');
select is((select count(*)::int from public.match_referees where referee_user_id = 'cccccccc-0000-0000-0000-000000000003'),
  2, 'referee reads own assignments only (m2 and m4; no row is deleted since S63)');
select is_empty($$ update public.matches set home_score = 2 where id = 'c2222222-2222-2222-2222-222222222222' returning 1 $$,
  'assigned referee cannot write matches directly');
select is_empty($$ update public.matches set home_score = 2 where id = 'c1111111-1111-1111-1111-111111111111' returning 1 $$,
  'referee of one match cannot write a match it is not assigned to');

-- 35: the RPC setting lets the live match change (what the A1b RPCs rely on)
reset role;
select set_config('app.referee_rpc', 'on', true);
select lives_ok($$ update public.matches set home_score = 2 where id = 'c1111111-1111-1111-1111-111111111111' $$,
  'with app.referee_rpc = on a live match can be written');
select set_config('app.referee_rpc', 'off', true);

-- 36-39: cascade. Owner deletes m4 (with two referees, an invite and a live row); all of them go.
set local role authenticated;
select set_config('request.jwt.claims', '{"sub":"aaaaaaaa-0000-0000-0000-000000000001","role":"authenticated"}', true);
select lives_ok($$ delete from public.matches where id = 'c4444444-4444-4444-4444-444444444444' $$, 'owner deletes a match with referees, invite and live row');

reset role;
select is((select count(*)::int from public.match_referees where match_id = 'c4444444-4444-4444-4444-444444444444'),
  0, 'deleting a match removes its referees');
select is((select count(*)::int from public.match_referee_invites where match_id = 'c4444444-4444-4444-4444-444444444444'),
  0, 'deleting a match removes its invites');
select is((select count(*)::int from public.match_live where match_id = 'c4444444-4444-4444-4444-444444444444'),
  0, 'deleting a match removes its live row');

-- 40-43: the guard and the policy helpers are not executable by anon or authenticated
select ok(not has_function_privilege('anon', 'public.guard_live_match()', 'execute'), 'anon cannot execute guard_live_match');
select ok(not has_function_privilege('authenticated', 'public.guard_live_match()', 'execute'), 'authenticated cannot execute guard_live_match');
select ok(not has_function_privilege('anon', 'public.is_match_referee(uuid)', 'execute'), 'anon cannot execute is_match_referee');
select ok(not has_function_privilege('anon', 'public.is_match_owner(uuid)', 'execute'), 'anon cannot execute is_match_owner');

-- 44-46: deleting the referee who started a live match succeeds; the FK clears started_by only
select lives_ok($$ delete from auth.users where id = '66666666-0000-0000-0000-000000000006' $$, 'deleting a referee who started a match succeeds');
select is((select started_by from public.matches where id = '55555555-5555-5555-5555-555555555555'), null::uuid,
  'started_by is cleared when its user is deleted');
select ok((select started_at is not null from public.matches where id = '55555555-5555-5555-5555-555555555555'),
  'the live start survives the deletion of its user');

-- 47-50: deleting the issuer and the claimer of an invite succeeds; the invite keeps its row
select lives_ok($$ delete from auth.users where id = '55555555-0000-0000-0000-000000000005' $$, 'deleting the owner who issued an invite succeeds');
select lives_ok($$ delete from auth.users where id = 'dddddddd-0000-0000-0000-000000000004' $$, 'deleting the referee who claimed an invite succeeds');
select is((select created_by from public.match_referee_invites where match_id = 'c1111111-1111-1111-1111-111111111111' and token_hash = decode(repeat('cd', 32), 'hex')),
  null::uuid, 'invite keeps its row with created_by cleared');
select is((select claimed_by from public.match_referee_invites where match_id = 'c1111111-1111-1111-1111-111111111111' and token_hash = decode(repeat('cd', 32), 'hex')),
  null::uuid, 'invite keeps its row with claimed_by cleared');

-- 51: a token hash identifies one invite
select throws_ok($$ insert into public.match_referee_invites (match_id, token_hash, created_by, expires_at) values
  ('c1111111-1111-1111-1111-111111111111', decode(repeat('cd', 32), 'hex'), 'aaaaaaaa-0000-0000-0000-000000000001', now() + interval '1 hour') $$,
  '23505', null, 'duplicate token hash is rejected');

select * from finish();
rollback;
