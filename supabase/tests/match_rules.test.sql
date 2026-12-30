-- S158: match rules (migration 20261229140000_match_rules.sql): storage and defaults, valid_match_rules vectors,
-- complete/effective rules (snapshot, stage override, league), the lock (match_rules_locked), validation per rules
-- (owner entry, referee proposal approved by the owner, live ranges), the freeze in start_match, the rules in the
-- claim header, my_assigned_matches and get_match_rules, the standings points, grants and RLS around the column.
-- Actors are switched with pg_temp.as_user (role authenticated, request.jwt.claims sub) and back with pg_temp.as_postgres.
-- Users (15800000-0000-0000-0000-00000000000N): 1 owner O, 2 admin A, 3 viewer V, 4 referee R, 5 referee R2, 6 stranger S.
-- Leagues (15810000-...-00000000000N): 1 default rules (best of 5), 2 best of 3 with 60 s timeouts, 6 substitutions and an
-- unknown key, 3 groups_knockout (best of 5, groups stage override best of 3), 4 groups_knockout without overrides (lock per stage),
-- 5 best of 3 (final scores only, the lock by owner entries, away standings). Teams 15820000-...-0000000L00T (league L).
begin;
create extension if not exists pgtap with schema extensions;
select plan(146);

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
  ('15800000-0000-0000-0000-000000000001', 's158-owner@test.io'),
  ('15800000-0000-0000-0000-000000000002', 's158-admin@test.io'),
  ('15800000-0000-0000-0000-000000000003', 's158-viewer@test.io'),
  ('15800000-0000-0000-0000-000000000004', 's158-referee@test.io'),
  ('15800000-0000-0000-0000-000000000005', 's158-referee2@test.io'),
  ('15800000-0000-0000-0000-000000000006', 's158-stranger@test.io');

insert into public.leagues (id, name, season_name, user_id, start_date, created_by, updated_by, is_public) values
  ('15810000-0000-0000-0000-000000000001', 'Rules Default', '2027', '15800000-0000-0000-0000-000000000001', now() + interval '30 days', '15800000-0000-0000-0000-000000000001', '15800000-0000-0000-0000-000000000001', false);
insert into public.leagues (id, name, season_name, user_id, start_date, created_by, updated_by, is_public, match_rules) values
  ('15810000-0000-0000-0000-000000000002', 'Rules Best Of 3', '2027', '15800000-0000-0000-0000-000000000001', now() + interval '30 days', '15800000-0000-0000-0000-000000000001', '15800000-0000-0000-0000-000000000001', false,
   '{"format_version":1,"sets_to_win":2.0,"timeout_seconds":60,"substitutions_per_set":6,"x_future":{"a":[1,2]}}');
insert into public.leagues (id, name, season_name, user_id, start_date, created_by, updated_by, is_public, format) values
  ('15810000-0000-0000-0000-000000000003', 'Rules Tournament', '2027', '15800000-0000-0000-0000-000000000001', now() + interval '30 days', '15800000-0000-0000-0000-000000000001', '15800000-0000-0000-0000-000000000001', false, 'groups_knockout'),
  ('15810000-0000-0000-0000-000000000004', 'Rules Stage Lock', '2027', '15800000-0000-0000-0000-000000000001', now() + interval '30 days', '15800000-0000-0000-0000-000000000001', '15800000-0000-0000-0000-000000000001', false, 'groups_knockout');
insert into public.leagues (id, name, season_name, user_id, start_date, created_by, updated_by, is_public, match_rules) values
  ('15810000-0000-0000-0000-000000000005', 'Rules Owner Entries', '2027', '15800000-0000-0000-0000-000000000001', now() + interval '30 days', '15800000-0000-0000-0000-000000000001', '15800000-0000-0000-0000-000000000001', false, '{"sets_to_win":2}');

insert into public.league_members (league_id, user_id, role) values
  ('15810000-0000-0000-0000-000000000001', '15800000-0000-0000-0000-000000000002', 'admin'),
  ('15810000-0000-0000-0000-000000000002', '15800000-0000-0000-0000-000000000002', 'admin'),
  ('15810000-0000-0000-0000-000000000002', '15800000-0000-0000-0000-000000000003', 'viewer'),
  ('15810000-0000-0000-0000-000000000003', '15800000-0000-0000-0000-000000000002', 'admin');

-- four teams per league (the league may leave PLANNED once a match is finished)
insert into public.teams (id, league_id, name)
select ('15820000-0000-0000-0000-00000000' || l || '00' || t)::uuid, ('15810000-0000-0000-0000-00000000000' || l)::uuid, 'T' || l || t
from generate_series(1, 5) as l, generate_series(1, 4) as t;

insert into public.user_capabilities (user_id, capability) values
  ('15800000-0000-0000-0000-000000000004', 'referee'),
  ('15800000-0000-0000-0000-000000000005', 'referee');

-- stages of the tournament league: groups with an override (best of 3), knockout without
insert into public.league_stages (id, league_id, kind, position, match_rules) values
  ('15830000-0000-0000-0000-000000000001', '15810000-0000-0000-0000-000000000003', 'groups', 1, '{"sets_to_win":2}'),
  ('15830000-0000-0000-0000-000000000002', '15810000-0000-0000-0000-000000000003', 'knockout', 2, null),
  ('15830000-0000-0000-0000-000000000003', '15810000-0000-0000-0000-000000000004', 'groups', 1, null),
  ('15830000-0000-0000-0000-000000000004', '15810000-0000-0000-0000-000000000004', 'knockout', 2, null);

-- matches (15840000-...-0000000000NN): L1 m1 (referee flow, best of 5), m2 (live ranges, best of 5);
-- L2 m3 (referee flow, best of 3), m4 (owner 2:0), m5 (owner 3:1 refused, 2:1 accepted), m6 (claim and get_match_rules);
-- L3 m7 (groups stage), m8 (knockout stage), m9 (groups stage, owner entry), m10 (knockout stage, owner entry);
-- L4 m11 (groups stage, started), m12 (knockout stage, owner entry); L5 m13 and m14 (owner entries), m15 (stays SCHEDULED)
insert into public.matches (id, league_id, stage_id, home_team_id, away_team_id, scheduled_at) values
  ('15840000-0000-0000-0000-000000000001', '15810000-0000-0000-0000-000000000001', null, '15820000-0000-0000-0000-000000001001', '15820000-0000-0000-0000-000000001002', now() + interval '2 days'),
  ('15840000-0000-0000-0000-000000000002', '15810000-0000-0000-0000-000000000001', null, '15820000-0000-0000-0000-000000001003', '15820000-0000-0000-0000-000000001004', now() + interval '3 days'),
  ('15840000-0000-0000-0000-000000000003', '15810000-0000-0000-0000-000000000002', null, '15820000-0000-0000-0000-000000002001', '15820000-0000-0000-0000-000000002002', now() + interval '2 days'),
  ('15840000-0000-0000-0000-000000000004', '15810000-0000-0000-0000-000000000002', null, '15820000-0000-0000-0000-000000002003', '15820000-0000-0000-0000-000000002004', now() + interval '3 days'),
  ('15840000-0000-0000-0000-000000000005', '15810000-0000-0000-0000-000000000002', null, '15820000-0000-0000-0000-000000002001', '15820000-0000-0000-0000-000000002003', now() + interval '4 days'),
  ('15840000-0000-0000-0000-000000000006', '15810000-0000-0000-0000-000000000002', null, '15820000-0000-0000-0000-000000002002', '15820000-0000-0000-0000-000000002004', now() + interval '5 days'),
  ('15840000-0000-0000-0000-000000000007', '15810000-0000-0000-0000-000000000003', '15830000-0000-0000-0000-000000000001', '15820000-0000-0000-0000-000000003001', '15820000-0000-0000-0000-000000003002', now() + interval '2 days'),
  ('15840000-0000-0000-0000-000000000008', '15810000-0000-0000-0000-000000000003', '15830000-0000-0000-0000-000000000002', '15820000-0000-0000-0000-000000003003', '15820000-0000-0000-0000-000000003004', now() + interval '3 days'),
  ('15840000-0000-0000-0000-000000000009', '15810000-0000-0000-0000-000000000003', '15830000-0000-0000-0000-000000000001', '15820000-0000-0000-0000-000000003001', '15820000-0000-0000-0000-000000003003', now() + interval '4 days'),
  ('15840000-0000-0000-0000-000000000010', '15810000-0000-0000-0000-000000000003', '15830000-0000-0000-0000-000000000002', '15820000-0000-0000-0000-000000003002', '15820000-0000-0000-0000-000000003004', now() + interval '5 days'),
  ('15840000-0000-0000-0000-000000000011', '15810000-0000-0000-0000-000000000004', '15830000-0000-0000-0000-000000000003', '15820000-0000-0000-0000-000000004001', '15820000-0000-0000-0000-000000004002', now() + interval '2 days'),
  ('15840000-0000-0000-0000-000000000012', '15810000-0000-0000-0000-000000000004', '15830000-0000-0000-0000-000000000004', '15820000-0000-0000-0000-000000004003', '15820000-0000-0000-0000-000000004004', now() + interval '3 days'),
  ('15840000-0000-0000-0000-000000000013', '15810000-0000-0000-0000-000000000005', null, '15820000-0000-0000-0000-000000005001', '15820000-0000-0000-0000-000000005002', now() + interval '2 days'),
  ('15840000-0000-0000-0000-000000000014', '15810000-0000-0000-0000-000000000005', null, '15820000-0000-0000-0000-000000005003', '15820000-0000-0000-0000-000000005004', now() + interval '3 days'),
  ('15840000-0000-0000-0000-000000000015', '15810000-0000-0000-0000-000000000005', null, '15820000-0000-0000-0000-000000005001', '15820000-0000-0000-0000-000000005003', now() + interval '4 days');

insert into public.match_referees (match_id, referee_user_id, assigned_by, source, status) values
  ('15840000-0000-0000-0000-000000000001', '15800000-0000-0000-0000-000000000004', '15800000-0000-0000-0000-000000000001', 'owner', 'confirmed'),
  ('15840000-0000-0000-0000-000000000002', '15800000-0000-0000-0000-000000000004', '15800000-0000-0000-0000-000000000001', 'owner', 'confirmed'),
  ('15840000-0000-0000-0000-000000000003', '15800000-0000-0000-0000-000000000004', '15800000-0000-0000-0000-000000000001', 'owner', 'confirmed'),
  ('15840000-0000-0000-0000-000000000007', '15800000-0000-0000-0000-000000000004', '15800000-0000-0000-0000-000000000001', 'owner', 'confirmed'),
  ('15840000-0000-0000-0000-000000000008', '15800000-0000-0000-0000-000000000004', '15800000-0000-0000-0000-000000000001', 'owner', 'confirmed'),
  ('15840000-0000-0000-0000-000000000011', '15800000-0000-0000-0000-000000000004', '15800000-0000-0000-0000-000000000001', 'owner', 'confirmed'),
  ('15840000-0000-0000-0000-000000000005', '15800000-0000-0000-0000-000000000005', '15800000-0000-0000-0000-000000000001', 'owner', 'pending');

select set_config('test.defaults', public.match_rules_defaults()::text, true);

--
-- 1. storage and defaults
--
select is((select match_rules from public.leagues where id = '15810000-0000-0000-0000-000000000001'), '{"format_version":1}'::jsonb,
  'a league without rules gets {"format_version":1}');
select is((select match_rules from public.leagues where id = '15810000-0000-0000-0000-000000000002'),
  '{"format_version":1,"sets_to_win":2,"timeout_seconds":60,"substitutions_per_set":6,"x_future":{"a":[1,2]}}'::jsonb,
  'the stored rules are normalised (2.0 becomes 2) and keep the unknown key');
select is((select match_rules from public.league_stages where id = '15830000-0000-0000-0000-000000000002'), null::jsonb,
  'a stage has no override by default');
select is((select match_rules from public.matches where id = '15840000-0000-0000-0000-000000000001'), null::jsonb,
  'a match has no snapshot before it starts');
select is((select count(*)::int from public.leagues where match_rules is null), 0, 'leagues.match_rules is never null');

--
-- 2. valid_match_rules (the vectors of test/contract/match_rules_v1_vectors.json)
--
select is(public.valid_match_rules('{}'), '{}'::jsonb, 'an empty object is valid');
select is(public.valid_match_rules('{"format_version":1,"sets_to_win":3,"set_points":25,"deciding_set_points":15,"min_lead":2,"timeouts_per_set":2,"timeout_seconds":30,"substitutions_per_set":8,"technical_timeouts":false}'),
  public.match_rules_defaults(), 'the defaults are valid and unchanged');
select is(public.valid_match_rules('{"sets_to_win":2.0}'), '{"sets_to_win":2}'::jsonb, '2.0 is accepted as 2');
select is(public.valid_match_rules('{"sets_to_win":2,"timeout_seconds":60,"substitutions_per_set":6}'), '{"sets_to_win":2,"timeout_seconds":60,"substitutions_per_set":6}'::jsonb,
  'best of 3 with 60 s timeouts and 6 substitutions is valid');
select is(public.valid_match_rules('{"sets_to_win":3,"future_key":{"x":1},"other":[1]}'), '{"sets_to_win":3,"future_key":{"x":1},"other":[1]}'::jsonb,
  'unknown keys are accepted and kept');
select throws_ok($$ select public.valid_match_rules('{"sets_to_win":"2"}') $$, 'P0001', 'invalid_match_rules', 'a string for a number is refused');
select throws_ok($$ select public.valid_match_rules('{"sets_to_win":null}') $$, 'P0001', 'invalid_match_rules', 'null for a known key is refused');
select throws_ok($$ select public.valid_match_rules('{"sets_to_win":true}') $$, 'P0001', 'invalid_match_rules', 'true for a number is refused');
select throws_ok($$ select public.valid_match_rules('{"sets_to_win":2.5}') $$, 'P0001', 'invalid_match_rules', 'a fraction is refused');
select throws_ok($$ select public.valid_match_rules('{"sets_to_win":1}') $$, 'P0001', 'invalid_match_rules', 'sets_to_win 1 is refused');
select throws_ok($$ select public.valid_match_rules('{"sets_to_win":4}') $$, 'P0001', 'invalid_match_rules', 'sets_to_win 4 is refused');
select throws_ok($$ select public.valid_match_rules('{"set_points":21}') $$, 'P0001', 'invalid_match_rules', 'set_points 21 is refused');
select throws_ok($$ select public.valid_match_rules('{"deciding_set_points":25}') $$, 'P0001', 'invalid_match_rules', 'deciding_set_points 25 is refused');
select throws_ok($$ select public.valid_match_rules('{"min_lead":1}') $$, 'P0001', 'invalid_match_rules', 'min_lead 1 is refused');
select throws_ok($$ select public.valid_match_rules('{"timeouts_per_set":3}') $$, 'P0001', 'invalid_match_rules', 'timeouts_per_set 3 is refused');
select throws_ok($$ select public.valid_match_rules('{"timeout_seconds":45}') $$, 'P0001', 'invalid_match_rules', 'timeout_seconds 45 is refused');
select throws_ok($$ select public.valid_match_rules('{"substitutions_per_set":7}') $$, 'P0001', 'invalid_match_rules', 'substitutions_per_set 7 is refused');
select throws_ok($$ select public.valid_match_rules('{"technical_timeouts":true}') $$, 'P0001', 'invalid_match_rules', 'technical_timeouts true is refused');
select throws_ok($$ select public.valid_match_rules('{"technical_timeouts":0}') $$, 'P0001', 'invalid_match_rules', 'technical_timeouts 0 is refused');
select throws_ok($$ select public.valid_match_rules('{"format_version":2}') $$, 'P0001', 'invalid_match_rules', 'a higher MAJOR format_version is refused');
select throws_ok($$ select public.valid_match_rules('[]') $$, 'P0001', 'invalid_match_rules', 'an array is not a rules object');
select throws_ok($$ select public.valid_match_rules('"x"') $$, 'P0001', 'invalid_match_rules', 'a string is not a rules object');
select throws_ok($$ select public.valid_match_rules(null) $$, 'P0001', 'invalid_match_rules', 'null is not a rules object on the write side');

-- the readers: absent, null and non-object rules mean the defaults, keys missing take the defaults
select is(public.complete_match_rules(null), public.match_rules_defaults(), 'null rules complete to the defaults');
select is(public.complete_match_rules('[1]'), public.match_rules_defaults(), 'rules that are not an object complete to the defaults');
select is(public.complete_match_rules('{"sets_to_win":2,"x_future":1}'), public.match_rules_defaults() || '{"sets_to_win":2,"x_future":1}', 'missing keys take the defaults, unknown keys are kept');

-- a client cannot call the internal helpers
select ok(not has_function_privilege('authenticated', 'public.valid_match_rules(jsonb)', 'execute')
  and not has_function_privilege('authenticated', 'public.effective_match_rules(uuid)', 'execute')
  and not has_function_privilege('anon', 'public.complete_match_rules(jsonb)', 'execute')
  and not has_function_privilege('authenticated', 'public.resolve_match_rules(uuid,uuid,jsonb)', 'execute'),
  'the rules helpers are internal (no client execute)');

--
-- 3. effective rules: league, stage override, snapshot
--
select is(public.effective_match_rules('15840000-0000-0000-0000-000000000001'), public.match_rules_defaults(), 'a league without rules is best of 5 with the defaults');
select is(public.effective_match_rules('15840000-0000-0000-0000-000000000003'),
  public.match_rules_defaults() || '{"sets_to_win":2,"timeout_seconds":60,"substitutions_per_set":6,"x_future":{"a":[1,2]}}',
  'the league rules are filled with the defaults and keep the unknown key');
select is(public.effective_match_rules('15840000-0000-0000-0000-000000000007') ->> 'sets_to_win', '2', 'a groups-stage match takes the stage override (best of 3)');
select is(public.effective_match_rules('15840000-0000-0000-0000-000000000008') ->> 'sets_to_win', '3', 'a knockout-stage match takes the league rules (best of 5)');
select is(public.effective_match_rules('15840000-0000-0000-0000-0000000000ff'), null::jsonb, 'an unknown match has no rules');

--
-- 4. rules change and lock (before any match of the league has started)
--
select throws_ok($$ update public.leagues set match_rules = '{"sets_to_win":5}' where id = '15810000-0000-0000-0000-000000000001' $$, 'P0001', 'invalid_match_rules',
  'an invalid league rules update is refused');
select throws_ok($$ update public.leagues set match_rules = null where id = '15810000-0000-0000-0000-000000000001' $$, 'P0001', 'invalid_match_rules', 'league rules cannot be set to null');
select throws_ok($$ update public.league_stages set match_rules = '{"sets_to_win":"2"}' where id = '15830000-0000-0000-0000-000000000002' $$, 'P0001', 'invalid_match_rules',
  'an invalid stage override is refused');
select lives_ok($$ update public.leagues set match_rules = '{"format_version":1,"sets_to_win":2}' where id = '15810000-0000-0000-0000-000000000001' $$, 'the owner rules change is accepted while no match has started');
select lives_ok($$ update public.leagues set match_rules = '{"format_version":1}' where id = '15810000-0000-0000-0000-000000000001' $$, 'and changes back');
select lives_ok($$ update public.league_stages set match_rules = '{"sets_to_win":3}' where id = '15830000-0000-0000-0000-000000000002' $$, 'a stage override is set while no stage match has started');
select lives_ok($$ update public.league_stages set match_rules = null where id = '15830000-0000-0000-0000-000000000002' $$, 'and cleared again');

-- an owner changes the league rules through the API (RLS update policy), and cannot write the snapshot column
select pg_temp.as_user('15800000-0000-0000-0000-000000000001');
select lives_ok($$ update public.leagues set match_rules = '{"format_version":1,"timeout_seconds":60}' where id = '15810000-0000-0000-0000-000000000001' $$, 'the league owner sets the rules as a client');
select lives_ok($$ update public.leagues set match_rules = '{"format_version":1}' where id = '15810000-0000-0000-0000-000000000001' $$, 'and resets them');
select throws_ok($$ update public.matches set match_rules = '{"sets_to_win":2}' where id = '15840000-0000-0000-0000-000000000001' $$, '42501', null,
  'a client cannot write matches.match_rules (no column grant)');
select pg_temp.as_user('15800000-0000-0000-0000-000000000006');
select is((select count(*)::int from public.leagues where id = '15810000-0000-0000-0000-000000000001'), 0, 'a stranger does not see a private league (so not its rules)');
select pg_temp.as_postgres();

--
-- 5. referee flow, best of 5 (league 1): start freezes, ranges, the lock
--
select pg_temp.as_user('15800000-0000-0000-0000-000000000004');
select is((public.start_match('15840000-0000-0000-0000-000000000001', true) ->> 'rev')::int, 0, 'the referee starts a best of 5 match');
select pg_temp.as_postgres();
select is((select match_rules from public.matches where id = '15840000-0000-0000-0000-000000000001'), public.match_rules_defaults(), 'start_match freezes the effective rules with all v1 keys');

-- the lock: league 1 has a started match now
select throws_ok($$ update public.leagues set match_rules = '{"format_version":1,"sets_to_win":2}' where id = '15810000-0000-0000-0000-000000000001' $$, '42501', 'match_rules_locked',
  'changing the league rules after a start is refused');
select lives_ok($$ update public.leagues set match_rules = '{"format_version":1}' where id = '15810000-0000-0000-0000-000000000001' $$, 'writing the same rules is not a change');
select is((select match_rules from public.matches where id = '15840000-0000-0000-0000-000000000001'), public.match_rules_defaults(), 'the frozen snapshot is untouched');
select is(public.effective_match_rules('15840000-0000-0000-0000-000000000002'), public.match_rules_defaults(), 'the other match of the league has the same rules');

select pg_temp.as_user('15800000-0000-0000-0000-000000000004');
select lives_ok($$ select public.push_match_live('15840000-0000-0000-0000-000000000001', 1,
  '{"current_set":5,"home_points":3,"away_points":2,"home_sets":2,"away_sets":2,"completed_sets":[{"home":25,"away":20},{"home":20,"away":25},{"home":25,"away":20},{"home":20,"away":25}],"serving":"home"}'::jsonb) $$,
  'best of 5: the fifth set and 2:2 in sets are accepted');
select throws_ok($$ select public.push_match_live('15840000-0000-0000-0000-000000000001', 2,
  '{"current_set":6,"home_points":3,"away_points":2,"home_sets":2,"away_sets":2,"completed_sets":[],"serving":"home"}'::jsonb) $$, 'P0001', 'invalid_live_payload', 'best of 5: set 6 is refused');
select lives_ok($$ select public.push_match_live('15840000-0000-0000-0000-000000000001', 3,
  '{"current_set":3,"home_points":0,"away_points":0,"home_sets":3,"away_sets":0,"completed_sets":[{"home":25,"away":20},{"home":25,"away":22},{"home":25,"away":18}],"serving":null}'::jsonb) $$,
  'best of 5: the final state with 3 sets won is accepted');
select lives_ok($$ select public.submit_match_result('15840000-0000-0000-0000-000000000001', 3::smallint, 0::smallint,
  '{"sets":[{"home":25,"away":20},{"home":25,"away":22},{"home":25,"away":18}]}'::jsonb) $$, 'best of 5: 3:0 is submitted');
select pg_temp.as_user('15800000-0000-0000-0000-000000000001');
select lives_ok($$ select public.approve_match_result('15840000-0000-0000-0000-000000000001') $$, 'best of 5: the owner approves 3:0');
select pg_temp.as_postgres();
select is((select points::int from public.league_standings where team_id = '15820000-0000-0000-0000-000000001001'), 3, 'standings: best of 5, 3:0 gives 3 points');
select is(coalesce((select points::int from public.league_standings where team_id = '15820000-0000-0000-0000-000000001002'), 0), 0, 'and 0 for the loser');

--
-- 6. referee flow, best of 3 (league 2, match 3): ranges, 2:1 with a third set to 15, approval
--
select pg_temp.as_user('15800000-0000-0000-0000-000000000004');
select is((public.start_match('15840000-0000-0000-0000-000000000003', true) ->> 'rev')::int, 0, 'the referee starts a best of 3 match');
select pg_temp.as_postgres();
select is((select match_rules from public.matches where id = '15840000-0000-0000-0000-000000000003'),
  public.match_rules_defaults() || '{"sets_to_win":2,"timeout_seconds":60,"substitutions_per_set":6,"x_future":{"a":[1,2]}}',
  'start_match froze the rules of the league (best of 3, 60 s, 6 substitutions, the unknown key)');
select pg_temp.as_user('15800000-0000-0000-0000-000000000004');
select throws_ok($$ select public.push_match_live('15840000-0000-0000-0000-000000000003', 1,
  '{"current_set":4,"home_points":0,"away_points":0,"home_sets":1,"away_sets":1,"completed_sets":[{"home":25,"away":20},{"home":20,"away":25},{"home":25,"away":20}],"serving":null}'::jsonb) $$,
  'P0001', 'invalid_live_payload', 'best of 3: set 4 is refused');
select throws_ok($$ select public.push_match_live('15840000-0000-0000-0000-000000000003', 2,
  '{"current_set":3,"home_points":0,"away_points":0,"home_sets":3,"away_sets":0,"completed_sets":[{"home":25,"away":20},{"home":25,"away":22}],"serving":null}'::jsonb) $$,
  'P0001', 'invalid_live_payload', 'best of 3: 3 sets won is refused');
select lives_ok($$ select public.push_match_live('15840000-0000-0000-0000-000000000003', 3,
  '{"current_set":3,"home_points":7,"away_points":5,"home_sets":1,"away_sets":1,"completed_sets":[{"home":25,"away":20},{"home":20,"away":25}],"serving":"away"}'::jsonb) $$,
  'best of 3: the third set at 1:1 is accepted');
select lives_ok($$ select public.push_match_live('15840000-0000-0000-0000-000000000003', 4,
  '{"current_set":3,"home_points":15,"away_points":13,"home_sets":2,"away_sets":1,"completed_sets":[{"home":25,"away":20},{"home":20,"away":25},{"home":15,"away":13}],"serving":null}'::jsonb) $$,
  'best of 3: the final state with 2 sets won is accepted');
select throws_ok($$ select public.submit_match_result('15840000-0000-0000-0000-000000000003', 3::smallint, 1::smallint,
  '{"sets":[{"home":25,"away":20},{"home":25,"away":22},{"home":20,"away":25},{"home":25,"away":18}]}'::jsonb) $$,
  'P0001', 'total sets must be between 2 and 3', 'best of 3: 3:1 is refused with the set-rule message style');
select throws_ok($$ select public.submit_match_result('15840000-0000-0000-0000-000000000003', 2::smallint, 1::smallint,
  '{"sets":[{"home":25,"away":20},{"home":20,"away":25},{"home":25,"away":18}]}'::jsonb) $$,
  'P0001', 'deuce sets must be won by exactly 2 points in set 3', 'best of 3: the third set is the deciding set (to 15): 25-18 is not a legal deciding set');
select lives_ok($$ select public.submit_match_result('15840000-0000-0000-0000-000000000003', 2::smallint, 1::smallint,
  '{"sets":[{"home":25,"away":20},{"home":20,"away":25},{"home":15,"away":13}]}'::jsonb) $$, 'best of 3: 2:1 with a third set to 15 is accepted from the referee');
select pg_temp.as_user('15800000-0000-0000-0000-000000000001');
select lives_ok($$ select public.approve_match_result('15840000-0000-0000-0000-000000000003') $$, 'the owner approves the best of 3 result');
select pg_temp.as_postgres();
select is((select home_score::int || ':' || away_score::int from public.matches where id = '15840000-0000-0000-0000-000000000003'), '2:1', 'the approved result is 2:1');

--
-- 7. owner result entry (league 2): 2:0 and 2:1 accepted, 3:1 refused, snapshot written at entry
--
select pg_temp.as_user('15800000-0000-0000-0000-000000000001');
select lives_ok($$ update public.matches set status = 'FINISHED', home_score = 2, away_score = 0,
  set_scores = '{"sets":[{"home":25,"away":20},{"home":25,"away":22}]}' where id = '15840000-0000-0000-0000-000000000004' $$, 'best of 3: the owner enters 2:0');
select throws_ok($$ update public.matches set status = 'FINISHED', home_score = 3, away_score = 1,
  set_scores = '{"sets":[{"home":25,"away":20},{"home":25,"away":22},{"home":20,"away":25},{"home":25,"away":18}]}' where id = '15840000-0000-0000-0000-000000000005' $$,
  'P0001', 'total sets must be between 2 and 3', 'best of 3: the owner entry of 3:1 is refused');
select throws_ok($$ update public.matches set status = 'FINISHED', home_score = 3, away_score = 0,
  set_scores = '{"sets":[{"home":25,"away":20},{"home":25,"away":22},{"home":25,"away":18}]}' where id = '15840000-0000-0000-0000-000000000005' $$,
  'P0001', 'winner must have 2 sets and loser must have 0-1 sets', 'best of 3: the owner entry of 3:0 is refused');
select throws_ok($$ update public.matches set status = 'FINISHED', home_score = 3, away_score = 1 where id = '15840000-0000-0000-0000-000000000005' $$,
  'P0001', 'winner must have 2 sets and loser must have 0-1 sets', 'best of 3: a final score only of 3:1 is refused');
select throws_ok($$ update public.matches set status = 'FINISHED', home_score = 2, away_score = 1,
  set_scores = '{"sets":[{"home":25,"away":20},{"home":20,"away":25},{"home":14,"away":12}]}' where id = '15840000-0000-0000-0000-000000000005' $$,
  'P0001', 'set winner must score at least 15 points in set 3', 'best of 3: a third set to 14 is refused (it goes to 15)');
select lives_ok($$ update public.matches set status = 'FINISHED', home_score = 2, away_score = 1,
  set_scores = '{"sets":[{"home":25,"away":20},{"home":20,"away":25},{"home":15,"away":13}]}' where id = '15840000-0000-0000-0000-000000000005' $$, 'best of 3: the owner enters 2:1 with a third set to 15');
select pg_temp.as_postgres();
select is((select match_rules ->> 'sets_to_win' from public.matches where id = '15840000-0000-0000-0000-000000000004'), '2', 'the owner entry wrote the snapshot (no start in VolleyRef)');

-- the lock now also covers a league with only finished matches
select throws_ok($$ update public.leagues set match_rules = '{"format_version":1}' where id = '15810000-0000-0000-0000-000000000002' $$, '42501', 'match_rules_locked',
  'league 2: changing the rules after finished matches is refused');

-- standings: best of 3 (T2001 home 2:1 in m3 and m5: 2 + 2, T2002 away 1: 1, T2003 away in m5 gets 1 and home in m4 gets 3, T2004 0)
select is((select points::int from public.league_standings where team_id = '15820000-0000-0000-0000-000000002001'), 4, 'standings: 2:1 twice gives 2 + 2 points');
select is((select points::int from public.league_standings where team_id = '15820000-0000-0000-0000-000000002002'), 1, 'standings: a 1:2 loss gives 1 point');
select is((select points::int from public.league_standings where team_id = '15820000-0000-0000-0000-000000002003'), 4, 'standings: 2:0 gives 3 points, a 1:2 loss 1 point');
select is(coalesce((select points::int from public.league_standings where team_id = '15820000-0000-0000-0000-000000002004'), 0), 0, 'standings: a 0:2 loss gives 0 points');

--
-- 8. claim header, repeat claim, my_assigned_matches, get_match_rules (league 2, match 6)
--
select pg_temp.as_user('15800000-0000-0000-0000-000000000001');
select set_config('test.inv', public.create_referee_invite('15840000-0000-0000-0000-000000000006')::text, true);
select pg_temp.as_user('15800000-0000-0000-0000-000000000005');
select is(public.claim_match_referee('15840000-0000-0000-0000-000000000006', current_setting('test.inv')::jsonb ->> 'token') -> 'rules',
  current_setting('test.defaults')::jsonb || '{"sets_to_win":2,"timeout_seconds":60,"substitutions_per_set":6,"x_future":{"a":[1,2]}}',
  'the claim header carries the effective rules with all v1 keys');
select is(public.claim_match_referee('15840000-0000-0000-0000-000000000006', current_setting('test.inv')::jsonb ->> 'token') -> 'rules' ->> 'timeout_seconds', '60',
  'the repeat claim carries the rules too');
select is((select rules ->> 'sets_to_win' from public.my_assigned_matches() where match_id = '15840000-0000-0000-0000-000000000006'), '2', 'my_assigned_matches returns the rules per row');
select is((select rules from public.my_assigned_matches() where match_id = '15840000-0000-0000-0000-000000000006') ?& array['format_version', 'sets_to_win', 'set_points', 'deciding_set_points', 'min_lead', 'timeouts_per_set', 'timeout_seconds', 'substitutions_per_set', 'technical_timeouts'],
  true, 'my_assigned_matches rules hold all v1 keys');
select is(public.get_match_rules('15840000-0000-0000-0000-000000000006'), current_setting('test.defaults')::jsonb || '{"sets_to_win":2,"timeout_seconds":60,"substitutions_per_set":6,"x_future":{"a":[1,2]}}',
  'get_match_rules returns the rules with the extra keys unchanged for the confirmed referee');
select pg_temp.as_user('15800000-0000-0000-0000-000000000001');
select is(public.get_match_rules('15840000-0000-0000-0000-000000000006') ->> 'sets_to_win', '2', 'the league owner reads the rules');
select pg_temp.as_user('15800000-0000-0000-0000-000000000002');
select is(public.get_match_rules('15840000-0000-0000-0000-000000000006') ->> 'sets_to_win', '2', 'a league admin reads the rules');
select pg_temp.as_user('15800000-0000-0000-0000-000000000003');
select throws_ok($$ select public.get_match_rules('15840000-0000-0000-0000-000000000006') $$, '42501', 'not_match_referee', 'a viewer gets not_match_referee');
select pg_temp.as_user('15800000-0000-0000-0000-000000000006');
select throws_ok($$ select public.get_match_rules('15840000-0000-0000-0000-000000000006') $$, '42501', 'not_match_referee', 'a stranger gets not_match_referee');
select throws_ok($$ select public.get_match_rules('15840000-0000-0000-0000-0000000000ff') $$, '42501', 'not_match_referee', 'an unknown match gets not_match_referee');
select pg_temp.as_user('15800000-0000-0000-0000-000000000005');
select throws_ok($$ select public.get_match_rules('15840000-0000-0000-0000-000000000005') $$, '42501', 'not_match_referee', 'a pending referee gets not_match_referee');
select pg_temp.as_user('15800000-0000-0000-0000-000000000004');
select throws_ok($$ select public.get_match_rules('15840000-0000-0000-0000-000000000006') $$, '42501', 'not_match_referee', 'a referee of another match gets not_match_referee');
select pg_temp.as_anon();
select throws_ok($$ select public.get_match_rules('15840000-0000-0000-0000-000000000006') $$, '42501', null, 'anon cannot call get_match_rules');
select pg_temp.as_postgres();
select ok(has_function_privilege('authenticated', 'public.get_match_rules(uuid)', 'execute')
  and not has_function_privilege('anon', 'public.get_match_rules(uuid)', 'execute'), 'get_match_rules is executable by authenticated only');
select ok((select prosecdef and proconfig @> array['search_path=public'] from pg_proc where oid = 'public.get_match_rules(uuid)'::regprocedure), 'get_match_rules is security definer with search_path public');
select throws_ok($$ select public.get_match_rules('15840000-0000-0000-0000-000000000006') $$, '42501', 'not_authenticated', 'get_match_rules without a user id is refused');

--
-- 9. tournament league: stage override (groups best of 3), league default (knockout best of 5), lock per scope
--
select pg_temp.as_user('15800000-0000-0000-0000-000000000004');
select is((public.start_match('15840000-0000-0000-0000-000000000007', true) ->> 'rev')::int, 0, 'the groups-stage match starts');
select is((public.start_match('15840000-0000-0000-0000-000000000008', true) ->> 'rev')::int, 0, 'the knockout-stage match starts');
select pg_temp.as_postgres();
select is((select match_rules ->> 'sets_to_win' from public.matches where id = '15840000-0000-0000-0000-000000000007'), '2', 'the group match froze best of 3 (stage override)');
select is((select match_rules ->> 'sets_to_win' from public.matches where id = '15840000-0000-0000-0000-000000000008'), '3', 'the knockout match froze best of 5 (league rules)');
select throws_ok($$ update public.league_stages set match_rules = '{"sets_to_win":3}' where id = '15830000-0000-0000-0000-000000000001' $$, '42501', 'match_rules_locked',
  'the groups stage override is locked once a stage match has started');
select throws_ok($$ update public.league_stages set match_rules = null where id = '15830000-0000-0000-0000-000000000001' $$, '42501', 'match_rules_locked',
  'clearing the groups stage override is locked too');
select throws_ok($$ update public.league_stages set match_rules = '{"sets_to_win":2}' where id = '15830000-0000-0000-0000-000000000002' $$, '42501', 'match_rules_locked',
  'the knockout stage override is locked once one of its matches has started');
select throws_ok($$ update public.leagues set match_rules = '{"format_version":1,"sets_to_win":2}' where id = '15810000-0000-0000-0000-000000000003' $$, '42501', 'match_rules_locked',
  'the league rules are locked once any match of the league has started');
select pg_temp.as_user('15800000-0000-0000-0000-000000000001');
select lives_ok($$ update public.matches set status = 'FINISHED', home_score = 2, away_score = 0,
  set_scores = '{"sets":[{"home":25,"away":20},{"home":25,"away":22}]}' where id = '15840000-0000-0000-0000-000000000009' $$, 'group match: the owner enters 2:0 (best of 3)');
select throws_ok($$ update public.matches set status = 'FINISHED', home_score = 2, away_score = 0,
  set_scores = '{"sets":[{"home":25,"away":20},{"home":25,"away":22}]}' where id = '15840000-0000-0000-0000-000000000010' $$,
  'P0001', 'total sets must be between 3 and 5', 'knockout match: 2:0 is refused (best of 5)');
select throws_ok($$ update public.matches set status = 'FINISHED', home_score = 2, away_score = 0 where id = '15840000-0000-0000-0000-000000000010' $$,
  'P0001', 'winner must have 3 sets and loser must have 0-2 sets', 'knockout match: a final score only of 2:0 is refused (best of 5)');
select lives_ok($$ update public.matches set status = 'FINISHED', home_score = 3, away_score = 0,
  set_scores = '{"sets":[{"home":25,"away":20},{"home":25,"away":22},{"home":25,"away":19}]}' where id = '15840000-0000-0000-0000-000000000010' $$, 'knockout match: 3:0 is accepted');
select pg_temp.as_postgres();

--
-- 10. abort clears the snapshot (league 3, groups stage match m7); the effective rules fall back to the stage override
--
select pg_temp.as_user('15800000-0000-0000-0000-000000000001');
select lives_ok($$ select public.abort_live_match('15840000-0000-0000-0000-000000000007') $$, 'the owner aborts the started group match');
select pg_temp.as_postgres();
select is((select match_rules from public.matches where id = '15840000-0000-0000-0000-000000000007'), null::jsonb, 'abort_live_match clears the frozen rules');
select is(public.effective_match_rules('15840000-0000-0000-0000-000000000007') ->> 'sets_to_win', '2', 'and the effective rules fall back to the stage override');

--
-- 10b. final scores only, snapshot at FINISHED, locks by owner entries only, away standings (league 5 best of 3, league 4)
--
-- set_scores on a SCHEDULED match write no snapshot and do not lock the league
update public.matches set set_scores = '{"sets":[{"home":25,"away":20},{"home":25,"away":22}]}' where id = '15840000-0000-0000-0000-000000000015';
update public.matches set set_scores = null where id = '15840000-0000-0000-0000-000000000015';
select is((select match_rules from public.matches where id = '15840000-0000-0000-0000-000000000015'), null::jsonb, 'set_scores on a SCHEDULED match write no snapshot');
select lives_ok($$ update public.leagues set match_rules = '{"sets_to_win":2,"timeout_seconds":60}' where id = '15810000-0000-0000-0000-000000000005' $$,
  'and the league rules still change (nothing has started or finished)');
select pg_temp.as_user('15800000-0000-0000-0000-000000000001');
select lives_ok($$ update public.matches set status = 'FINISHED', home_score = 0, away_score = 2 where id = '15840000-0000-0000-0000-000000000013' $$, 'best of 3: a final score only of 0:2 is accepted');
select lives_ok($$ update public.matches set status = 'FINISHED', home_score = 1, away_score = 2 where id = '15840000-0000-0000-0000-000000000014' $$, 'best of 3: a final score only of 1:2 is accepted');
-- the loser bound and the winner bound of the score-only rule, on the home and the away side (m15, still SCHEDULED)
select throws_ok($$ update public.matches set status = 'FINISHED', home_score = 2, away_score = 2 where id = '15840000-0000-0000-0000-000000000015' $$,
  'P0001', 'winner must have 2 sets and loser must have 0-1 sets', 'best of 3: a final score only of 2:2 is refused (the loser stays below sets_to_win)');
select throws_ok($$ update public.matches set status = 'FINISHED', home_score = 0, away_score = 3 where id = '15840000-0000-0000-0000-000000000015' $$,
  'P0001', 'winner must have 2 sets and loser must have 0-1 sets', 'best of 3: a final score only of 0:3 is refused (the winner has exactly sets_to_win)');
-- a two-step entry: scores on a SCHEDULED match are not checked, the move to FINISHED checks them
select lives_ok($$ update public.matches set home_score = 3, away_score = 1 where id = '15840000-0000-0000-0000-000000000015' $$, 'scores of 3:1 on a SCHEDULED match are stored (nothing is finished yet)');
select throws_ok($$ update public.matches set status = 'FINISHED' where id = '15840000-0000-0000-0000-000000000015' $$,
  'P0001', 'winner must have 2 sets and loser must have 0-1 sets', 'best of 3: moving that match to FINISHED checks the stored 3:1 and refuses it');
-- standings count FINISHED matches only: the stored 3:1 gives T5001 no win and no points (its finished 0:2 loss gives none)
select is((select points::int from public.league_standings where team_id = '15820000-0000-0000-0000-000000005001'), 0, 'standings: scores on an unfinished match give no points');
select is((select wins::int from public.league_standings where team_id = '15820000-0000-0000-0000-000000005001'), 0, 'standings: scores on an unfinished match give no win');
update public.matches set home_score = null, away_score = null where id = '15840000-0000-0000-0000-000000000015';
select pg_temp.as_postgres();
-- legacy: a FINISHED 1:1 stored before S158 (triggers off) passes an unrelated update and gets no snapshot
set local session_replication_role = replica;
update public.matches set status = 'FINISHED', home_score = 1, away_score = 1 where id = '15840000-0000-0000-0000-000000000015';
set local session_replication_role = origin;
select lives_ok($$ update public.matches set scheduled_at = scheduled_at + interval '1 hour' where id = '15840000-0000-0000-0000-000000000015' $$,
  'an unrelated update of a legacy FINISHED row is not checked again');
select is((select match_rules from public.matches where id = '15840000-0000-0000-0000-000000000015'), null::jsonb, 'and writes no snapshot (the snapshot is written when the match becomes FINISHED)');
-- the refused messages of match_rules_v1_vectors.json (result_cases), compared exactly with check_set_scores
select throws_ok($$ select public.check_set_scores('{"sets":[{"home":25,"away":20},{"home":20,"away":25},{"home":14,"away":12}]}'::jsonb, 2::smallint, 1::smallint, '{"sets_to_win":2}'::jsonb) $$,
  'P0001', 'set winner must score at least 15 points in set 3', 'vector: best of 3, a third set to 14');
select throws_ok($$ select public.check_set_scores('{"sets":[{"home":25,"away":20},{"home":25,"away":22},{"home":20,"away":25},{"home":25,"away":18}]}'::jsonb, 3::smallint, 1::smallint, '{"sets_to_win":2}'::jsonb) $$,
  'P0001', 'total sets must be between 2 and 3', 'vector: best of 3, 3:1');
select throws_ok($$ select public.check_set_scores('{"sets":[{"home":25,"away":20},{"home":25,"away":22},{"home":25,"away":19}]}'::jsonb, 3::smallint, 0::smallint, '{"sets_to_win":2}'::jsonb) $$,
  'P0001', 'winner must have 2 sets and loser must have 0-1 sets', 'vector: best of 3, 3:0');
select throws_ok($$ select public.check_set_scores('{"sets":[{"home":25,"away":20},{"home":20,"away":25},{"home":15,"away":13}]}'::jsonb, 2::smallint, 1::smallint, '{"sets_to_win":3}'::jsonb) $$,
  'P0001', 'winner must have 3 sets and loser must have 0-2 sets', 'vector: best of 5, 2:1');
select is((select match_rules ->> 'sets_to_win' from public.matches where id = '15840000-0000-0000-0000-000000000013'), '2', 'a final score only writes the snapshot');
select throws_ok($$ update public.leagues set match_rules = '{"sets_to_win":3}' where id = '15810000-0000-0000-0000-000000000005' $$, '42501', 'match_rules_locked',
  'a league whose only results are owner entries (never started) is locked');
select is((select points::int from public.league_standings where team_id = '15820000-0000-0000-0000-000000005002'), 3, 'standings: an away 2:0 win gives 3 points');
select is((select points::int from public.league_standings where team_id = '15820000-0000-0000-0000-000000005004'), 2, 'standings: an away 2:1 win gives 2 points');
select is((select points::int from public.league_standings where team_id = '15820000-0000-0000-0000-000000005003'), 1, 'standings: a home 1:2 loss gives 1 point');

-- league 4: only the groups match starts, the knockout stage override still changes; after an owner entry it is locked
select pg_temp.as_user('15800000-0000-0000-0000-000000000004');
select is((public.start_match('15840000-0000-0000-0000-000000000011', true) ->> 'rev')::int, 0, 'league 4: the groups stage match starts');
select pg_temp.as_postgres();
select lives_ok($$ update public.league_stages set match_rules = '{"sets_to_win":2}' where id = '15830000-0000-0000-0000-000000000004' $$,
  'the knockout stage override changes while only a groups stage match has started');
select pg_temp.as_user('15800000-0000-0000-0000-000000000001');
select lives_ok($$ update public.matches set status = 'FINISHED', home_score = 2, away_score = 0 where id = '15840000-0000-0000-0000-000000000012' $$, 'league 4: the owner enters a final score only in the knockout stage');
select pg_temp.as_postgres();
select throws_ok($$ update public.league_stages set match_rules = '{"sets_to_win":3}' where id = '15830000-0000-0000-0000-000000000004' $$, '42501', 'match_rules_locked',
  'a stage whose only match was finished by the owner (never started) is locked');
select throws_ok($$ update public.league_stages set match_rules = null where id = '15830000-0000-0000-0000-000000000004' $$, '42501', 'match_rules_locked',
  'and clearing its override is locked too');

--
-- 11. RLS and grants around the new columns
--
create function pg_temp.anon_rules_update_count()
returns integer
language plpgsql
as $f$
declare
  v_count integer;
begin
  update public.leagues set match_rules = '{"format_version":1}';
  get diagnostics v_count = row_count;
  return v_count;
end;
$f$;
select pg_temp.as_anon();
select is((select count(*)::int from public.league_stages where match_rules is not null), 0, 'anon sees no stage of a private league (rules included)');
select is(pg_temp.anon_rules_update_count(), 0, 'an anon update of the rules touches no row (RLS)');
select pg_temp.as_user('15800000-0000-0000-0000-000000000002');
select is((select count(*)::int from public.leagues where id = '15810000-0000-0000-0000-000000000002' and match_rules ->> 'sets_to_win' = '2'), 1, 'a league member reads the league rules');
select throws_ok($$ update public.leagues set match_rules = '{"format_version":1,"sets_to_win":3}' where id = '15810000-0000-0000-0000-000000000002' $$, '42501', 'match_rules_locked', 'an admin rules change in a league with finished matches is refused by the lock');
select pg_temp.as_postgres();
select is((select match_rules ->> 'sets_to_win' from public.leagues where id = '15810000-0000-0000-0000-000000000002'), '2', 'the refused and the anon updates changed nothing');

select * from finish();
rollback;
