-- S110: VolleyRef match access, statistics storage and the statistics read matrix (owner requirement C, 2026-12-09).
-- Catalogue (RLS, grants, definer settings, policy), my_match_access, the statistics window (started, 24 h after the
-- proposal, FINISHED without a start point), submit_match_statistics (refusals, stale rev, payload rules), the read
-- matrix (team statisticians, team owner and managers, team-wide and match grants, other teams, league owner, referee,
-- stranger, anon), grants (who may grant or revoke, user_not_found, already_has_access, match_not_for_team), list and
-- my_statistician_matches, set_match_stats_status (widened callers), manager removal, account deletion of a grantee
-- and the removal of the statistician role.
-- Users (uuid suffix): 01 owner of Alpha, 02 manager of Alpha, 03 stranger, 04 statistician of Alpha, 05 statistician
-- of Beta, 06 confirmed referee of M1, 07 pending referee of M2, 08 league owner, 09 team-wide grantee of Alpha,
-- 10 grantee of M1 (Alpha), 11 owner of Beta, 12 unconfirmed e-mail, 13 banned account.
-- Entries: TA (Alpha), TB (Beta), TX (unlinked). Matches: M1 TA-TB live, M2 TB-TX not started (pending referee),
-- M3 TA-TX finished with an approved proposal 25 h ago (window closed), M4 TX-TA finished with an approved proposal
-- 1 h ago (window open), M5 TB-TX finished without a proposal or a log (window closed).
begin;
create extension if not exists pgtap with schema extensions;
select plan(141);

--
-- 0. catalogue
--
select ok((select relrowsecurity from pg_class where oid = 'public.match_statistics'::regclass)
  and (select relrowsecurity from pg_class where oid = 'public.team_statistics_grants'::regclass),
  'RLS is enabled on match_statistics and team_statistics_grants');
select is((select count(*)::int from pg_policies where schemaname = 'public' and tablename = 'team_statistics_grants'), 0,
  'team_statistics_grants has no policy (RPC only)');
select ok(exists (select 1 from pg_policies where schemaname = 'public' and tablename = 'match_statistics'
  and policyname = 'match_statistics_select' and cmd = 'SELECT' and roles = '{authenticated}'),
  'match_statistics has one select policy for authenticated');
select is((select count(*)::int from pg_policies where schemaname = 'public' and tablename = 'match_statistics'), 1,
  'match_statistics has exactly one policy');
select ok(not exists (
    select 1
    from unnest(array['anon', 'authenticated']) as r(rol),
         unnest(array['INSERT', 'UPDATE', 'DELETE', 'TRUNCATE', 'REFERENCES', 'TRIGGER']) as p(priv)
    where has_table_privilege(r.rol, 'public.match_statistics', p.priv)
       or has_table_privilege(r.rol, 'public.team_statistics_grants', p.priv)),
  'no client write, truncate, references or trigger privilege on the two tables (S120)');
select ok(not has_table_privilege('anon', 'public.match_statistics', 'SELECT')
  and has_table_privilege('authenticated', 'public.match_statistics', 'SELECT')
  and not has_table_privilege('anon', 'public.team_statistics_grants', 'SELECT')
  and not has_table_privilege('authenticated', 'public.team_statistics_grants', 'SELECT'),
  'anon reads nothing; authenticated reads match_statistics through RLS only and never the grants table');
select ok(not exists (
    select 1
    from pg_proc p
    join pg_namespace n on n.oid = p.pronamespace,
         aclexplode(p.proacl) a
    where n.nspname = 'public'
      and p.proname in ('is_team_statistician', 'match_stats_window_open', 'can_view_team_statistics',
                        'my_match_access', 'get_match_statistics', 'submit_match_statistics',
                        'grant_statistics_access', 'revoke_statistics_access', 'list_statistics_access',
                        'my_statistician_matches', 'set_match_stats_status')
      and a.grantee = 0),
  'no S110 function is executable by PUBLIC');
select ok(has_function_privilege('authenticated', 'public.my_match_access(uuid)', 'execute')
  and has_function_privilege('authenticated', 'public.get_match_statistics(uuid, uuid)', 'execute')
  and has_function_privilege('authenticated', 'public.submit_match_statistics(uuid, uuid, smallint, integer, jsonb)', 'execute')
  and has_function_privilege('authenticated', 'public.grant_statistics_access(uuid, text, uuid)', 'execute')
  and has_function_privilege('authenticated', 'public.revoke_statistics_access(uuid)', 'execute')
  and has_function_privilege('authenticated', 'public.list_statistics_access(uuid)', 'execute')
  and has_function_privilege('authenticated', 'public.my_statistician_matches()', 'execute')
  and has_function_privilege('authenticated', 'public.set_match_stats_status(uuid, text)', 'execute')
  and has_function_privilege('authenticated', 'public.can_view_team_statistics(uuid, uuid)', 'execute'),
  'the RPCs and the read rule are executable by authenticated');
select ok(not has_function_privilege('anon', 'public.my_match_access(uuid)', 'execute')
  and not has_function_privilege('anon', 'public.get_match_statistics(uuid, uuid)', 'execute')
  and not has_function_privilege('anon', 'public.submit_match_statistics(uuid, uuid, smallint, integer, jsonb)', 'execute')
  and not has_function_privilege('anon', 'public.grant_statistics_access(uuid, text, uuid)', 'execute')
  and not has_function_privilege('anon', 'public.revoke_statistics_access(uuid)', 'execute')
  and not has_function_privilege('anon', 'public.list_statistics_access(uuid)', 'execute')
  and not has_function_privilege('anon', 'public.my_statistician_matches()', 'execute')
  and not has_function_privilege('anon', 'public.set_match_stats_status(uuid, text)', 'execute')
  and not has_function_privilege('anon', 'public.can_view_team_statistics(uuid, uuid)', 'execute'),
  'anon cannot execute any S110 RPC or the read rule');
select ok(not has_function_privilege('authenticated', 'public.is_team_statistician(uuid, uuid)', 'execute')
  and not has_function_privilege('authenticated', 'public.match_stats_window_open(public.matches)', 'execute')
  and not has_function_privilege('anon', 'public.is_team_statistician(uuid, uuid)', 'execute'),
  'the internal helpers have no API execute');
select is((select count(*)::int from pg_proc p join pg_namespace n on n.oid = p.pronamespace
  where n.nspname = 'public'
    and p.proname in ('is_team_statistician', 'match_stats_window_open', 'can_view_team_statistics',
                      'my_match_access', 'get_match_statistics', 'submit_match_statistics',
                      'grant_statistics_access', 'revoke_statistics_access', 'list_statistics_access',
                      'my_statistician_matches')
    and p.prosecdef and coalesce(p.proconfig, '{}') @> array['search_path=""']), 10,
  'the ten new functions are security definer with an empty search_path');
select ok(exists (select 1 from pg_indexes where schemaname = 'public'
  and indexname = 'team_statistics_grants_unique_idx'), 'the grant uniqueness index exists (per team, user and match or team-wide)');

--
-- 1. fixtures (as postgres: rows and constraints are under test here, not RLS). The guard on matches is bypassed for
--    the fixture rows only (app.referee_rpc = on, postgres is not an API role).
--
select set_config('app.referee_rpc', 'on', true);

insert into auth.users (id, email, email_confirmed_at) values
  ('c1100000-0000-0000-0000-000000000001', 'st-01@test.io', now()),
  ('c1100000-0000-0000-0000-000000000002', 'st-02@test.io', now()),
  ('c1100000-0000-0000-0000-000000000003', 'st-03@test.io', now()),
  ('c1100000-0000-0000-0000-000000000004', 'st-04@test.io', now()),
  ('c1100000-0000-0000-0000-000000000005', 'st-05@test.io', now()),
  ('c1100000-0000-0000-0000-000000000006', 'st-06@test.io', now()),
  ('c1100000-0000-0000-0000-000000000007', 'st-07@test.io', now()),
  ('c1100000-0000-0000-0000-000000000008', 'st-08@test.io', now()),
  ('c1100000-0000-0000-0000-000000000009', 'st-09@test.io', now()),
  ('c1100000-0000-0000-0000-000000000010', 'st-10@test.io', now()),
  ('c1100000-0000-0000-0000-000000000011', 'st-11@test.io', now()),
  ('c1100000-0000-0000-0000-000000000012', 'st-12@test.io', null),
  ('c1100000-0000-0000-0000-000000000013', 'st-13@test.io', now());
update auth.users set banned_until = now() + interval '1 day' where id = 'c1100000-0000-0000-0000-000000000013';
update public.profiles set full_name = 'Stan Stat' where id = 'c1100000-0000-0000-0000-000000000004';

insert into public.team_profiles (id, name, declaration_version, created_by) values
  ('c1101000-0000-0000-0000-000000000001', 'Stats Alpha', 'team-declaration-2027-01', 'c1100000-0000-0000-0000-000000000001'),
  ('c1101000-0000-0000-0000-000000000002', 'Stats Beta', 'team-declaration-2027-01', 'c1100000-0000-0000-0000-000000000011');

insert into public.team_managers (team_profile_id, user_id, role) values
  ('c1101000-0000-0000-0000-000000000001', 'c1100000-0000-0000-0000-000000000002', 'manager');

insert into public.team_people (id, team_profile_id, first_name, last_name, roles, user_id, user_linked_at, user_declaration_version) values
  ('c1105000-0000-0000-0000-000000000004', 'c1101000-0000-0000-0000-000000000001', 'Stan', 'Stat', '{statistician}',
   'c1100000-0000-0000-0000-000000000004', now(), 'team-statement-2027-01'),
  ('c1105000-0000-0000-0000-000000000005', 'c1101000-0000-0000-0000-000000000002', 'Sam', 'Stat', '{statistician}',
   'c1100000-0000-0000-0000-000000000005', now(), 'team-statement-2027-01');

insert into public.leagues (id, name, season_name, user_id, start_date, created_by, updated_by, is_public, status) values
  ('c1103000-0000-0000-0000-000000000001', 'Stats league', '2027', 'c1100000-0000-0000-0000-000000000008',
   now() + interval '30 days', 'c1100000-0000-0000-0000-000000000008', 'c1100000-0000-0000-0000-000000000008', false, 'PLANNED');

insert into public.teams (id, league_id, name, team_profile_id) values
  ('c1102000-0000-0000-0000-000000000001', 'c1103000-0000-0000-0000-000000000001', 'Stats A', 'c1101000-0000-0000-0000-000000000001'),
  ('c1102000-0000-0000-0000-000000000002', 'c1103000-0000-0000-0000-000000000001', 'Stats B', 'c1101000-0000-0000-0000-000000000002'),
  ('c1102000-0000-0000-0000-000000000003', 'c1103000-0000-0000-0000-000000000001', 'Stats X', null);

insert into public.matches (id, league_id, home_team_id, away_team_id, scheduled_at, status, started_at, started_by, home_score, away_score) values
  ('c1104000-0000-0000-0000-000000000001', 'c1103000-0000-0000-0000-000000000001', 'c1102000-0000-0000-0000-000000000001', 'c1102000-0000-0000-0000-000000000002', now() - interval '1 hour', 'SCHEDULED', now() - interval '1 hour', 'c1100000-0000-0000-0000-000000000006', null, null),
  ('c1104000-0000-0000-0000-000000000002', 'c1103000-0000-0000-0000-000000000001', 'c1102000-0000-0000-0000-000000000002', 'c1102000-0000-0000-0000-000000000003', now() + interval '2 days', 'SCHEDULED', null, null, null, null),
  ('c1104000-0000-0000-0000-000000000003', 'c1103000-0000-0000-0000-000000000001', 'c1102000-0000-0000-0000-000000000001', 'c1102000-0000-0000-0000-000000000003', now() - interval '30 hours', 'FINISHED', now() - interval '30 hours', 'c1100000-0000-0000-0000-000000000006', 3, 0),
  ('c1104000-0000-0000-0000-000000000004', 'c1103000-0000-0000-0000-000000000001', 'c1102000-0000-0000-0000-000000000003', 'c1102000-0000-0000-0000-000000000001', now() - interval '5 hours', 'FINISHED', now() - interval '5 hours', 'c1100000-0000-0000-0000-000000000006', 0, 3),
  ('c1104000-0000-0000-0000-000000000005', 'c1103000-0000-0000-0000-000000000001', 'c1102000-0000-0000-0000-000000000002', 'c1102000-0000-0000-0000-000000000003', now() - interval '30 hours', 'FINISHED', now() - interval '30 hours', 'c1100000-0000-0000-0000-000000000006', 3, 1);

insert into public.match_referees (match_id, referee_user_id, status, assigned_by) values
  ('c1104000-0000-0000-0000-000000000001', 'c1100000-0000-0000-0000-000000000006', 'confirmed', 'c1100000-0000-0000-0000-000000000008'),
  ('c1104000-0000-0000-0000-000000000002', 'c1100000-0000-0000-0000-000000000007', 'pending', 'c1100000-0000-0000-0000-000000000008');

-- approved proposals: M3 submitted 25 hours ago (window closed), M4 1 hour ago (window open); M5 has none and no log
insert into public.match_result_proposals (match_id, home_score, away_score, set_scores, submitted_by, submitted_at, status, decided_by, decided_at) values
  ('c1104000-0000-0000-0000-000000000003', 3, 0, '{"sets":[]}', 'c1100000-0000-0000-0000-000000000006', now() - interval '25 hours', 'approved', 'c1100000-0000-0000-0000-000000000008', now() - interval '25 hours'),
  ('c1104000-0000-0000-0000-000000000004', 0, 3, '{"sets":[]}', 'c1100000-0000-0000-0000-000000000006', now() - interval '1 hour', 'approved', 'c1100000-0000-0000-0000-000000000008', now() - interval '1 hour');

select set_config('app.referee_rpc', 'off', true);

--
-- 2. grants (grant_statistics_access, revoke_statistics_access): who may grant, the refusals, the answers
--
set local role authenticated;
select set_config('request.jwt.claims', '{"sub":"c1100000-0000-0000-0000-000000000004","role":"authenticated"}', true);
select lives_ok($$ select set_config('test.g09', (public.grant_statistics_access('c1101000-0000-0000-0000-000000000001', 'st-09@test.io', null)->>'id'), true) $$,
  'a statistician of the team grants a team-wide read access to a confirmed account');
select is(current_setting('test.g09') is not null and current_setting('test.g09') <> '', true, 'the grant returns its id');
select is((public.grant_statistics_access('c1101000-0000-0000-0000-000000000001', 'st-09@test.io', null)->>'error'), 'already_has_access',
  'the same grant again is already_has_access (no second row)');
select is((public.grant_statistics_access('c1101000-0000-0000-0000-000000000001', 'st-02@test.io', null)->>'error'), 'already_has_access',
  'a manager of the team needs no grant (already_has_access)');
select is((public.grant_statistics_access('c1101000-0000-0000-0000-000000000001', 'st-04@test.io', null)->>'error'), 'already_has_access',
  'a statistician of the team needs no grant (already_has_access)');
select is((public.grant_statistics_access('c1101000-0000-0000-0000-000000000001', 'nobody@test.io', null)->>'error'), 'user_not_found',
  'an unknown e-mail is user_not_found');
select is((public.grant_statistics_access('c1101000-0000-0000-0000-000000000001', 'st-12@test.io', null)->>'error'), 'user_not_found',
  'an unconfirmed account is user_not_found');
select is((public.grant_statistics_access('c1101000-0000-0000-0000-000000000001', 'st-13@test.io', null)->>'error'), 'user_not_found',
  'a banned account is user_not_found');
select lives_ok($$ select set_config('test.g03', (public.grant_statistics_access('c1101000-0000-0000-0000-000000000001', '  ST-03@TEST.IO ', null)->>'id'), true) $$,
  'the e-mail is trimmed and matched case-insensitively');
select throws_ok($$ select public.grant_statistics_access('c1101000-0000-0000-0000-000000000001', '  ', null) $$,
  '22023', 'email_required', 'a blank e-mail is refused');
select throws_ok($$ select public.grant_statistics_access('c1101000-0000-0000-0000-000000000002', 'st-03@test.io', null) $$,
  '42501', 'not_allowed', 'a statistician of Alpha cannot grant on Beta (not_allowed)');
select throws_ok($$ select public.grant_statistics_access('c1101000-0000-0000-0000-000000000001', 'st-03@test.io', 'c1104000-0000-0000-0000-000000000002') $$,
  'P0001', 'match_not_for_team', 'a match that does not involve the team is refused');
select throws_ok($$ select public.grant_statistics_access('c1101000-0000-0000-0000-0000000000ff', 'st-03@test.io', null) $$,
  'P0002', 'team_profile_not_found', 'an unknown team profile is refused');
reset role;

set local role authenticated;
select set_config('request.jwt.claims', '{"sub":"c1100000-0000-0000-0000-000000000001","role":"authenticated"}', true);
select lives_ok($$ select set_config('test.g10', (public.grant_statistics_access('c1101000-0000-0000-0000-000000000001', 'st-10@test.io', 'c1104000-0000-0000-0000-000000000001')->>'id'), true) $$,
  'the owner grants read access to one match of the team');
select is((public.grant_statistics_access('c1101000-0000-0000-0000-000000000001', 'st-02@test.io', null)->>'error'), 'already_has_access',
  'the owner gets already_has_access for a manager too');
reset role;

set local role authenticated;
select set_config('request.jwt.claims', '{"sub":"c1100000-0000-0000-0000-000000000002","role":"authenticated"}', true);
select throws_ok($$ select public.grant_statistics_access('c1101000-0000-0000-0000-000000000001', 'st-03@test.io', null) $$,
  '42501', 'not_allowed', 'a plain manager reads but cannot grant (not_allowed)');
select throws_ok($$ select public.revoke_statistics_access(current_setting('test.g09')::uuid) $$,
  '42501', 'not_allowed', 'a plain manager cannot revoke a grant of the team');
reset role;

set local role authenticated;
select set_config('request.jwt.claims', '{"sub":"c1100000-0000-0000-0000-000000000003","role":"authenticated"}', true);
select throws_ok($$ select public.revoke_statistics_access(current_setting('test.g09')::uuid) $$,
  '42501', 'not_allowed', 'a stranger cannot revoke a grant');
reset role;

--
-- 3. read matrix: can_view_team_statistics per user (statistics of Alpha in M1 and of Beta in M1, match grant in M4)
--
set local role authenticated;
select set_config('request.jwt.claims', '{"sub":"c1100000-0000-0000-0000-000000000001","role":"authenticated"}', true);
select is(public.can_view_team_statistics('c1104000-0000-0000-0000-000000000001', 'c1102000-0000-0000-0000-000000000001'), true,
  'the team owner reads the statistics of the team');
reset role;

set local role authenticated;
select set_config('request.jwt.claims', '{"sub":"c1100000-0000-0000-0000-000000000002","role":"authenticated"}', true);
select is(public.can_view_team_statistics('c1104000-0000-0000-0000-000000000001', 'c1102000-0000-0000-0000-000000000001'), true,
  'a manager (role manager) reads the statistics of the team');
reset role;

set local role authenticated;
select set_config('request.jwt.claims', '{"sub":"c1100000-0000-0000-0000-000000000004","role":"authenticated"}', true);
select is(public.can_view_team_statistics('c1104000-0000-0000-0000-000000000001', 'c1102000-0000-0000-0000-000000000001'), true,
  'the team statistician reads the statistics of the team');
select is(public.can_view_team_statistics('c1104000-0000-0000-0000-000000000001', 'c1102000-0000-0000-0000-000000000002'), false,
  'the statistician of Alpha does not read the statistics of Beta');
reset role;

set local role authenticated;
select set_config('request.jwt.claims', '{"sub":"c1100000-0000-0000-0000-000000000005","role":"authenticated"}', true);
select is(public.can_view_team_statistics('c1104000-0000-0000-0000-000000000001', 'c1102000-0000-0000-0000-000000000001'), false,
  'a statistician of the other team does not read the statistics of Alpha');
select is(public.can_view_team_statistics('c1104000-0000-0000-0000-000000000001', 'c1102000-0000-0000-0000-000000000002'), true,
  'the statistician of Beta reads the statistics of Beta');
reset role;

set local role authenticated;
select set_config('request.jwt.claims', '{"sub":"c1100000-0000-0000-0000-000000000011","role":"authenticated"}', true);
select is(public.can_view_team_statistics('c1104000-0000-0000-0000-000000000001', 'c1102000-0000-0000-0000-000000000001'), false,
  'the owner of Beta does not read the statistics of Alpha');
select is(public.can_view_team_statistics('c1104000-0000-0000-0000-000000000001', 'c1102000-0000-0000-0000-000000000002'), true,
  'the owner of Beta reads the statistics of Beta');
reset role;

set local role authenticated;
select set_config('request.jwt.claims', '{"sub":"c1100000-0000-0000-0000-000000000006","role":"authenticated"}', true);
select is(public.can_view_team_statistics('c1104000-0000-0000-0000-000000000001', 'c1102000-0000-0000-0000-000000000001'), false,
  'the confirmed referee of the match does not read its statistics');
reset role;

set local role authenticated;
select set_config('request.jwt.claims', '{"sub":"c1100000-0000-0000-0000-000000000007","role":"authenticated"}', true);
select is(public.can_view_team_statistics('c1104000-0000-0000-0000-000000000002', 'c1102000-0000-0000-0000-000000000002'), false,
  'a pending referee does not read the statistics');
reset role;

set local role authenticated;
select set_config('request.jwt.claims', '{"sub":"c1100000-0000-0000-0000-000000000008","role":"authenticated"}', true);
select is(public.can_view_team_statistics('c1104000-0000-0000-0000-000000000001', 'c1102000-0000-0000-0000-000000000001'), false,
  'the league owner gets no automatic access');
reset role;

set local role authenticated;
select set_config('request.jwt.claims', '{"sub":"c1100000-0000-0000-0000-000000000012","role":"authenticated"}', true);
select is(public.can_view_team_statistics('c1104000-0000-0000-0000-000000000001', 'c1102000-0000-0000-0000-000000000001'), false,
  'a stranger (no grant, no role, user 12) does not read the statistics');
select throws_ok($$ select public.get_match_statistics('c1104000-0000-0000-0000-000000000001', 'c1102000-0000-0000-0000-000000000001') $$,
  '42501', 'not_authorised_for_statistics', 'get_match_statistics refuses a stranger');
reset role;

set local role authenticated;
select set_config('request.jwt.claims', '{"sub":"c1100000-0000-0000-0000-000000000009","role":"authenticated"}', true);
select is(public.can_view_team_statistics('c1104000-0000-0000-0000-000000000001', 'c1102000-0000-0000-0000-000000000001'), true,
  'a team-wide grantee reads the statistics of the team');
select is(public.can_view_team_statistics('c1104000-0000-0000-0000-000000000004', 'c1102000-0000-0000-0000-000000000001'), true,
  'a team-wide grantee reads the team in every match of the team');
select is(public.can_view_team_statistics('c1104000-0000-0000-0000-000000000001', 'c1102000-0000-0000-0000-000000000002'), false,
  'a team grant does not read the other team');
reset role;

set local role authenticated;
select set_config('request.jwt.claims', '{"sub":"c1100000-0000-0000-0000-000000000010","role":"authenticated"}', true);
select is(public.can_view_team_statistics('c1104000-0000-0000-0000-000000000001', 'c1102000-0000-0000-0000-000000000001'), true,
  'a match grantee reads the statistics of its match');
select is(public.can_view_team_statistics('c1104000-0000-0000-0000-000000000004', 'c1102000-0000-0000-0000-000000000001'), false,
  'a match grantee cannot read the statistics of another match of the team');
reset role;

select set_config('request.jwt.claims', '', true);
select is(public.can_view_team_statistics('c1104000-0000-0000-0000-000000000001', 'c1102000-0000-0000-0000-000000000001'), false,
  'without a caller the read rule is false');

--
-- 4. my_match_access (the VolleyRef tabs)
--
set local role authenticated;
select set_config('request.jwt.claims', '{"sub":"c1100000-0000-0000-0000-000000000006","role":"authenticated"}', true);
select is(public.my_match_access('c1104000-0000-0000-0000-000000000001')->>'can_referee', 'true', 'a confirmed referee may referee');
select is(public.my_match_access('c1104000-0000-0000-0000-000000000001')->>'referee_status', 'confirmed', 'the confirmed referee sees status confirmed');
select is(public.my_match_access('c1104000-0000-0000-0000-000000000001')->>'can_record_stats', 'false', 'a referee who is not a statistician cannot record statistics');
select is(public.my_match_access('c1104000-0000-0000-0000-000000000001')->'can_view_stats_team_ids', '[]'::jsonb, 'a referee reads no statistics');
reset role;

set local role authenticated;
select set_config('request.jwt.claims', '{"sub":"c1100000-0000-0000-0000-000000000007","role":"authenticated"}', true);
select is(public.my_match_access('c1104000-0000-0000-0000-000000000002')->>'can_referee', 'false', 'a pending referee may not referee yet');
select is(public.my_match_access('c1104000-0000-0000-0000-000000000002')->>'referee_status', 'pending', 'the pending referee sees status pending');
reset role;

set local role authenticated;
select set_config('request.jwt.claims', '{"sub":"c1100000-0000-0000-0000-000000000004","role":"authenticated"}', true);
select is(public.my_match_access('c1104000-0000-0000-0000-000000000001')->>'can_record_stats', 'true', 'the statistician of the home team may record statistics');
select is(public.my_match_access('c1104000-0000-0000-0000-000000000001')->'can_view_stats_team_ids', jsonb_build_array('c1102000-0000-0000-0000-000000000001'::text),
  'the statistician of the home team reads the home entry only');
select is(public.my_match_access('c1104000-0000-0000-0000-000000000004')->>'can_record_stats', 'true', 'the statistician of the away team (match M4) may record statistics');
select is(public.my_match_access('c1104000-0000-0000-0000-000000000001')->>'can_referee', 'false', 'a statistician is not a referee');
reset role;

set local role authenticated;
select set_config('request.jwt.claims', '{"sub":"c1100000-0000-0000-0000-000000000005","role":"authenticated"}', true);
select is(public.my_match_access('c1104000-0000-0000-0000-000000000001')->>'can_record_stats', 'true', 'the statistician of the away team may record statistics');
select is(public.my_match_access('c1104000-0000-0000-0000-000000000001')->'can_view_stats_team_ids', jsonb_build_array('c1102000-0000-0000-0000-000000000002'::text),
  'the statistician of the away team reads the away entry only');
select is(public.my_match_access('c1104000-0000-0000-0000-000000000004')->>'can_record_stats', 'false', 'a statistician of another team does not record statistics of the match');
reset role;

set local role authenticated;
select set_config('request.jwt.claims', '{"sub":"c1100000-0000-0000-0000-000000000001","role":"authenticated"}', true);
select is(public.my_match_access('c1104000-0000-0000-0000-000000000001')->>'can_record_stats', 'false', 'the team owner is not a statistician');
select is(public.my_match_access('c1104000-0000-0000-0000-000000000001')->'can_view_stats_team_ids', jsonb_build_array('c1102000-0000-0000-0000-000000000001'::text),
  'the team owner reads the statistics of its entry');
reset role;

set local role authenticated;
select set_config('request.jwt.claims', '{"sub":"c1100000-0000-0000-0000-000000000008","role":"authenticated"}', true);
select is(public.my_match_access('c1104000-0000-0000-0000-000000000001')->'can_view_stats_team_ids', '[]'::jsonb,
  'the league owner reads no statistics');
select is(public.my_match_access('c1104000-0000-0000-0000-000000000001')->>'can_referee', 'false', 'the league owner is not a referee');
reset role;

set local role authenticated;
select set_config('request.jwt.claims', '{"sub":"c1100000-0000-0000-0000-000000000012","role":"authenticated"}', true);
select is(public.my_match_access('c1104000-0000-0000-0000-000000000001'),
  '{"can_referee": false, "can_record_stats": false, "referee_status": null, "can_view_stats_team_ids": []}'::jsonb,
  'a stranger (user 12) gets all false and empty');
select is(public.my_match_access('c1109999-0000-0000-0000-000000000099'),
  '{"can_referee": false, "can_record_stats": false, "referee_status": null, "can_view_stats_team_ids": []}'::jsonb,
  'an unknown match gets all false and empty');
reset role;

set local role authenticated;
select set_config('request.jwt.claims', '{"sub":"c1100000-0000-0000-0000-000000000009","role":"authenticated"}', true);
select is(public.my_match_access('c1104000-0000-0000-0000-000000000001')->'can_view_stats_team_ids', jsonb_build_array('c1102000-0000-0000-0000-000000000001'::text),
  'the team-wide grantee sees the Alpha entry in its view list');
reset role;

set local role authenticated;
select set_config('request.jwt.claims', '{"sub":"c1100000-0000-0000-0000-000000000010","role":"authenticated"}', true);
select is(public.my_match_access('c1104000-0000-0000-0000-000000000004')->'can_view_stats_team_ids', '[]'::jsonb,
  'the match grantee sees no entry of another match');
reset role;

--
-- 5. submit_match_statistics (M1 live, M2 not started, M3 window closed, M4 window open, M5 closed)
--
set local role authenticated;
select set_config('request.jwt.claims', '{"sub":"c1100000-0000-0000-0000-000000000006","role":"authenticated"}', true);
select throws_ok($$ select public.submit_match_statistics('c1104000-0000-0000-0000-000000000001', 'c1102000-0000-0000-0000-000000000001', 1::smallint, 1, '{"sets":[]}'::jsonb) $$,
  '42501', 'not_match_statistician', 'a referee who is not a statistician cannot send statistics');
reset role;

set local role authenticated;
select set_config('request.jwt.claims', '{"sub":"c1100000-0000-0000-0000-000000000001","role":"authenticated"}', true);
select throws_ok($$ select public.submit_match_statistics('c1104000-0000-0000-0000-000000000001', 'c1102000-0000-0000-0000-000000000001', 1::smallint, 1, '{"sets":[]}'::jsonb) $$,
  '42501', 'not_match_statistician', 'the team owner cannot send statistics (only statisticians)');
reset role;

set local role authenticated;
select set_config('request.jwt.claims', '{"sub":"c1100000-0000-0000-0000-000000000004","role":"authenticated"}', true);
select throws_ok($$ select public.submit_match_statistics('c1104000-0000-0000-0000-000000000001', 'c1102000-0000-0000-0000-000000000002', 1::smallint, 1, '{"sets":[]}'::jsonb) $$,
  '42501', 'not_match_statistician', 'a statistician of Alpha cannot send for the other team (Beta)');
select throws_ok($$ select public.submit_match_statistics('c1104000-0000-0000-0000-000000000002', 'c1102000-0000-0000-0000-000000000001', 1::smallint, 1, '{"sets":[]}'::jsonb) $$,
  'P0001', 'invalid_statistics_payload', 'an entry that is not part of the match is refused');
select is((public.submit_match_statistics('c1104000-0000-0000-0000-000000000001', 'c1102000-0000-0000-0000-000000000001', 1::smallint, 1, '{"sets":[{"home":25,"away":20}]}'::jsonb))->>'rev',
  '1', 'the Alpha statistician stores the statistics of the live match (rev 1)');
select is((public.submit_match_statistics('c1104000-0000-0000-0000-000000000001', 'c1102000-0000-0000-0000-000000000001', 1::smallint, 1, '{"stale":true}'::jsonb))->'payload',
  '{"sets":[{"home":25,"away":20}]}'::jsonb, 'a stale rev (equal) changes nothing and returns the stored row');
select is((public.submit_match_statistics('c1104000-0000-0000-0000-000000000001', 'c1102000-0000-0000-0000-000000000001', 1::smallint, 0, '{"stale":true}'::jsonb))->>'rev',
  '1', 'a lower rev returns the stored row');
select is((public.submit_match_statistics('c1104000-0000-0000-0000-000000000001', 'c1102000-0000-0000-0000-000000000001', 1::smallint, 2, '{"v":2}'::jsonb))->'payload',
  '{"v":2}'::jsonb, 'a higher rev replaces the stored document');
select throws_ok($$ select public.submit_match_statistics('c1104000-0000-0000-0000-000000000001', 'c1102000-0000-0000-0000-000000000001', 1::smallint, 3, '[1]'::jsonb) $$,
  'P0001', 'invalid_statistics_payload', 'a payload that is not an object is refused (array)');
select throws_ok($$ select public.submit_match_statistics('c1104000-0000-0000-0000-000000000001', 'c1102000-0000-0000-0000-000000000001', 1::smallint, 3, '"text"'::jsonb) $$,
  'P0001', 'invalid_statistics_payload', 'a payload that is not an object is refused (string)');
select throws_ok($$ select public.submit_match_statistics('c1104000-0000-0000-0000-000000000001', 'c1102000-0000-0000-0000-000000000001', 1::smallint, 3, jsonb_build_object('x', repeat('a', 300000))) $$,
  'P0001', 'invalid_statistics_payload', 'a payload over 256 KB is refused');
select throws_ok($$ select public.submit_match_statistics('c1104000-0000-0000-0000-000000000001', 'c1102000-0000-0000-0000-000000000001', 0::smallint, 3, '{}'::jsonb) $$,
  'P0001', 'invalid_statistics_payload', 'format_version 0 is refused');
select throws_ok($$ select public.submit_match_statistics('c1104000-0000-0000-0000-000000000001', 'c1102000-0000-0000-0000-000000000001', 1::smallint, -1, '{}'::jsonb) $$,
  'P0001', 'invalid_statistics_payload', 'a negative rev is refused');
select throws_ok($$ select public.submit_match_statistics('c1104000-0000-0000-0000-000000000001', 'c1102000-0000-0000-0000-000000000001', 1::smallint, 1000001, '{}'::jsonb) $$,
  'P0001', 'invalid_statistics_payload', 'a rev above the cap is refused');
reset role;

set local role authenticated;
select set_config('request.jwt.claims', '{"sub":"c1100000-0000-0000-0000-000000000005","role":"authenticated"}', true);
select throws_ok($$ select public.submit_match_statistics('c1104000-0000-0000-0000-000000000002', 'c1102000-0000-0000-0000-000000000002', 1::smallint, 1, '{}'::jsonb) $$,
  'P0001', 'match_not_started', 'no statistics before the start');
select is((public.submit_match_statistics('c1104000-0000-0000-0000-000000000001', 'c1102000-0000-0000-0000-000000000002', 1::smallint, 1, '{"away":true}'::jsonb))->>'rev',
  '1', 'the Beta statistician stores the away entry of the live match');
select throws_ok($$ select public.submit_match_statistics('c1104000-0000-0000-0000-000000000005', 'c1102000-0000-0000-0000-000000000002', 1::smallint, 1, '{}'::jsonb) $$,
  'P0001', 'stats_window_closed', 'a finished match without a proposal or a log has no open window (M5)');
reset role;

set local role authenticated;
select set_config('request.jwt.claims', '{"sub":"c1100000-0000-0000-0000-000000000004","role":"authenticated"}', true);
select throws_ok($$ select public.submit_match_statistics('c1104000-0000-0000-0000-000000000003', 'c1102000-0000-0000-0000-000000000001', 1::smallint, 1, '{}'::jsonb) $$,
  'P0001', 'stats_window_closed', 'the Alpha statistician cannot send 25 hours after the proposal (M3)');
select is((public.submit_match_statistics('c1104000-0000-0000-0000-000000000004', 'c1102000-0000-0000-0000-000000000001', 1::smallint, 1, '{"after":"finish"}'::jsonb))->>'rev',
  '1', 'within 24 hours of the proposal the statistician may send (M4, finished)');
reset role;

--
-- 6. RLS reads of match_statistics (through the policy, as each caller)
--
set local role authenticated;
select set_config('request.jwt.claims', '{"sub":"c1100000-0000-0000-0000-000000000009","role":"authenticated"}', true);
select is((select count(*)::int from public.match_statistics where match_id = 'c1104000-0000-0000-0000-000000000001'), 1,
  'the team-wide grantee sees the row of the Alpha entry through RLS (the Beta row stays hidden)');
reset role;

set local role authenticated;
select set_config('request.jwt.claims', '{"sub":"c1100000-0000-0000-0000-000000000012","role":"authenticated"}', true);
select is((select count(*)::int from public.match_statistics), 0, 'a stranger (user 12) sees no row through RLS');
reset role;

set local role authenticated;
select set_config('request.jwt.claims', '{"sub":"c1100000-0000-0000-0000-000000000010","role":"authenticated"}', true);
select is((select count(*)::int from public.match_statistics where match_id = 'c1104000-0000-0000-0000-000000000001'), 1,
  'the match grantee sees the row of its match through RLS');
reset role;

set local role authenticated;
select set_config('request.jwt.claims', '{"sub":"c1100000-0000-0000-0000-000000000011","role":"authenticated"}', true);
select is((select count(*)::int from public.match_statistics), 1, 'the owner of Beta sees only the Beta row');
reset role;

set local role authenticated;
select set_config('request.jwt.claims', '{"sub":"c1100000-0000-0000-0000-000000000004","role":"authenticated"}', true);
select is((public.get_match_statistics('c1104000-0000-0000-0000-000000000001', 'c1102000-0000-0000-0000-000000000001'))->>'rev',
  '2', 'get_match_statistics returns the stored rev');
select is((public.get_match_statistics('c1104000-0000-0000-0000-000000000001', 'c1102000-0000-0000-0000-000000000001'))->'payload',
  '{"v":2}'::jsonb, 'get_match_statistics returns the stored payload');
select is(public.get_match_statistics('c1104000-0000-0000-0000-000000000003', 'c1102000-0000-0000-0000-000000000001') is null, true,
  'no stored row gives null');
reset role;

set local role authenticated;
select throws_ok($$ insert into public.match_statistics (match_id, team_id, format_version, payload, rev) values
  ('c1104000-0000-0000-0000-000000000001', 'c1102000-0000-0000-0000-000000000001', 1, '{}', 9) $$,
  '42501', null, 'clients cannot write match_statistics directly');
reset role;

--
-- 7. set_match_stats_status (the confirmed referee or a statistician of either team)
--
set local role authenticated;
select set_config('request.jwt.claims', '{"sub":"c1100000-0000-0000-0000-000000000006","role":"authenticated"}', true);
select lives_ok($$ select public.set_match_stats_status('c1104000-0000-0000-0000-000000000001', 'recording') $$,
  'the confirmed referee flags statistics as recording');
reset role;

set local role authenticated;
select set_config('request.jwt.claims', '{"sub":"c1100000-0000-0000-0000-000000000004","role":"authenticated"}', true);
select lives_ok($$ select public.set_match_stats_status('c1104000-0000-0000-0000-000000000001', 'available') $$,
  'the statistician of the home team flags statistics as available');
select lives_ok($$ select public.set_match_stats_status('c1104000-0000-0000-0000-000000000004', 'recording') $$,
  'the statistician of the away team flags statistics within the window (M4)');
select throws_ok($$ select public.set_match_stats_status('c1104000-0000-0000-0000-000000000001', 'shared') $$,
  'P0001', 'invalid_stats_status', 'only recording or available are accepted');
select throws_ok($$ select public.set_match_stats_status('c1104000-0000-0000-0000-000000000003', 'recording') $$,
  'P0001', 'stats_status_window_closed', 'the window of M3 is closed 25 hours after the proposal');
select throws_ok($$ select public.set_match_stats_status('c1104000-0000-0000-0000-000000000002', 'recording') $$,
  '42501', 'not_match_participant', 'a statistician of Alpha is not a participant of M2 (not_match_participant)');
reset role;

set local role authenticated;
select set_config('request.jwt.claims', '{"sub":"c1100000-0000-0000-0000-000000000005","role":"authenticated"}', true);
select throws_ok($$ select public.set_match_stats_status('c1104000-0000-0000-0000-000000000004', 'recording') $$,
  '42501', 'not_match_participant', 'a statistician of the other team (Beta) is not a participant of M4');
reset role;

set local role authenticated;
select set_config('request.jwt.claims', '{"sub":"c1100000-0000-0000-0000-000000000007","role":"authenticated"}', true);
select throws_ok($$ select public.set_match_stats_status('c1104000-0000-0000-0000-000000000002', 'recording') $$,
  '42501', 'not_match_participant', 'a pending referee cannot flag statistics (not_match_participant)');
reset role;

set local role authenticated;
select set_config('request.jwt.claims', '{"sub":"c1100000-0000-0000-0000-000000000003","role":"authenticated"}', true);
select throws_ok($$ select public.set_match_stats_status('c1104000-0000-0000-0000-000000000001', 'recording') $$,
  '42501', 'not_match_participant', 'a stranger cannot flag statistics (not_match_participant)');
reset role;

set local role authenticated;
select set_config('request.jwt.claims', '{"sub":"c1100000-0000-0000-0000-000000000001","role":"authenticated"}', true);
select throws_ok($$ select public.set_match_stats_status('c1104000-0000-0000-0000-000000000001', 'recording') $$,
  '42501', 'not_match_participant', 'the team owner is not a participant (not_match_participant)');
reset role;

--
-- 8. list_statistics_access and my_statistician_matches
--
set local role authenticated;
select set_config('request.jwt.claims', '{"sub":"c1100000-0000-0000-0000-000000000004","role":"authenticated"}', true);
select is((select count(*)::int from public.list_statistics_access('c1101000-0000-0000-0000-000000000001') where via_role = 'owner'), 1,
  'the list shows the owner as an implicit reader');
select is((select count(*)::int from public.list_statistics_access('c1101000-0000-0000-0000-000000000001') where via_role = 'manager'), 1,
  'the list shows the manager as an implicit reader');
select is((select count(*)::int from public.list_statistics_access('c1101000-0000-0000-0000-000000000001') where via_role = 'statistician'), 1,
  'the list shows the statistician as an implicit reader');
select is((select count(*)::int from public.list_statistics_access('c1101000-0000-0000-0000-000000000001') where grant_id is not null), 3,
  'the list shows the grants (team-wide, match and the e-mail grant)');
select is((select count(*)::int from public.list_statistics_access('c1101000-0000-0000-0000-000000000001') where display_name like '%@%'), 0,
  'the list never shows an e-mail');
select is((select display_name from public.list_statistics_access('c1101000-0000-0000-0000-000000000001') where via_role = 'statistician'), 'Stan Stat',
  'the list shows the display name of the statistician');
select is((select match_id from public.list_statistics_access('c1101000-0000-0000-0000-000000000001') where grant_id = current_setting('test.g10')::uuid),
  'c1104000-0000-0000-0000-000000000001'::uuid, 'the match grant is listed with its match');
reset role;

set local role authenticated;
select set_config('request.jwt.claims', '{"sub":"c1100000-0000-0000-0000-000000000002","role":"authenticated"}', true);
select is((select count(*)::int from public.list_statistics_access('c1101000-0000-0000-0000-000000000001')), 6,
  'a plain manager may list the access (owner, manager, statistician and three grants)');
reset role;

set local role authenticated;
select set_config('request.jwt.claims', '{"sub":"c1100000-0000-0000-0000-000000000003","role":"authenticated"}', true);
select throws_ok($$ select * from public.list_statistics_access('c1101000-0000-0000-0000-000000000001') $$,
  '42501', 'not_allowed', 'a stranger cannot list the access of the team');
reset role;

set local role authenticated;
select set_config('request.jwt.claims', '{"sub":"c1100000-0000-0000-0000-000000000004","role":"authenticated"}', true);
select is((select count(*)::int from public.my_statistician_matches()), 1,
  'the Alpha statistician sees its one not FINISHED match');
select is((select my_team_id from public.my_statistician_matches()), 'c1102000-0000-0000-0000-000000000001'::uuid,
  'the row names the caller team entry');
reset role;

set local role authenticated;
select set_config('request.jwt.claims', '{"sub":"c1100000-0000-0000-0000-000000000005","role":"authenticated"}', true);
select is((select count(*)::int from public.my_statistician_matches()), 2,
  'the Beta statistician sees its two not FINISHED matches');
reset role;

set local role authenticated;
select set_config('request.jwt.claims', '{"sub":"c1100000-0000-0000-0000-000000000001","role":"authenticated"}', true);
select is((select count(*)::int from public.my_statistician_matches()), 0,
  'the team owner is not a statistician: no rows');
reset role;

--
-- 9. revocation: the owner revokes a statistician's grant, a statistician revokes an owner's grant, grantees remove their own
--
set local role authenticated;
select set_config('request.jwt.claims', '{"sub":"c1100000-0000-0000-0000-000000000001","role":"authenticated"}', true);
select lives_ok($$ select public.revoke_statistics_access(current_setting('test.g09')::uuid) $$,
  'the owner revokes the team-wide grant granted by a statistician');
select throws_ok($$ select public.revoke_statistics_access(current_setting('test.g09')::uuid) $$,
  'P0002', 'grant_not_found', 'a revoked grant is gone');
select lives_ok($$ select set_config('test.g09c', (public.grant_statistics_access('c1101000-0000-0000-0000-000000000001', 'st-09@test.io', null)->>'id'), true) $$,
  'the owner grants the team-wide access again');
reset role;

set local role authenticated;
select set_config('request.jwt.claims', '{"sub":"c1100000-0000-0000-0000-000000000004","role":"authenticated"}', true);
select lives_ok($$ select public.revoke_statistics_access(current_setting('test.g09c')::uuid) $$,
  'a statistician revokes a grant made by the owner');
reset role;

set local role authenticated;
select set_config('request.jwt.claims', '{"sub":"c1100000-0000-0000-0000-000000000009","role":"authenticated"}', true);
select is(public.can_view_team_statistics('c1104000-0000-0000-0000-000000000001', 'c1102000-0000-0000-0000-000000000001'), false,
  'a team-wide grantee whose grant was revoked loses the read at once');
reset role;

set local role authenticated;
select set_config('request.jwt.claims', '{"sub":"c1100000-0000-0000-0000-000000000010","role":"authenticated"}', true);
select lives_ok($$ select public.revoke_statistics_access(current_setting('test.g10')::uuid) $$,
  'a grantee removes its own match grant');
select is(public.can_view_team_statistics('c1104000-0000-0000-0000-000000000001', 'c1102000-0000-0000-0000-000000000001'), false,
  'the grantee loses the read access at once');
reset role;

set local role authenticated;
select set_config('request.jwt.claims', '{"sub":"c1100000-0000-0000-0000-000000000003","role":"authenticated"}', true);
select lives_ok($$ select public.revoke_statistics_access(current_setting('test.g03')::uuid) $$,
  'the e-mail grantee removes its own grant');
reset role;

--
-- 10. a manager removed from team_managers loses the read access at once
--
set local role authenticated;
select set_config('request.jwt.claims', '{"sub":"c1100000-0000-0000-0000-000000000002","role":"authenticated"}', true);
select is(public.can_view_team_statistics('c1104000-0000-0000-0000-000000000001', 'c1102000-0000-0000-0000-000000000001'), true,
  'the manager reads before removal');
reset role;
delete from public.team_managers where team_profile_id = 'c1101000-0000-0000-0000-000000000001' and user_id = 'c1100000-0000-0000-0000-000000000002';
set local role authenticated;
select set_config('request.jwt.claims', '{"sub":"c1100000-0000-0000-0000-000000000002","role":"authenticated"}', true);
select is(public.can_view_team_statistics('c1104000-0000-0000-0000-000000000001', 'c1102000-0000-0000-0000-000000000001'), false,
  'a manager removed from team_managers loses the read access at once');
reset role;
insert into public.team_managers (team_profile_id, user_id, role) values
  ('c1101000-0000-0000-0000-000000000001', 'c1100000-0000-0000-0000-000000000002', 'manager');

--
-- 11. account deletion of a grantee removes the grant (cascade)
--
set local role authenticated;
select set_config('request.jwt.claims', '{"sub":"c1100000-0000-0000-0000-000000000004","role":"authenticated"}', true);
select set_config('test.g06', (public.grant_statistics_access('c1101000-0000-0000-0000-000000000001', 'st-06@test.io', null)->>'id'), true);
reset role;
delete from auth.users where id = 'c1100000-0000-0000-0000-000000000006';
select is((select count(*)::int from public.team_statistics_grants where user_id = 'c1100000-0000-0000-0000-000000000006'), 0,
  'deleting the grantee account removes its grant');

--
-- 12. removing the statistician role blocks the next submission at once (S108 trigger clears the link)
--
update public.team_people set roles = '{assistant_coach}' where id = 'c1105000-0000-0000-0000-000000000004';
set local role authenticated;
select set_config('request.jwt.claims', '{"sub":"c1100000-0000-0000-0000-000000000004","role":"authenticated"}', true);
select throws_ok($$ select public.submit_match_statistics('c1104000-0000-0000-0000-000000000001', 'c1102000-0000-0000-0000-000000000001', 1::smallint, 9, '{"after":"role"}'::jsonb) $$,
  '42501', 'not_match_statistician', 'the removed statistician cannot send the next statistics');
select is(public.can_view_team_statistics('c1104000-0000-0000-0000-000000000001', 'c1102000-0000-0000-0000-000000000001'), false,
  'the removed statistician loses the read access at once');
reset role;

--
-- 13. anon: no RPC, no table read
--
set local role anon;
select set_config('request.jwt.claims', '{"role":"anon"}', true);
select throws_ok($$ select public.my_match_access('c1104000-0000-0000-0000-000000000001') $$, '42501', null, 'anon cannot call my_match_access');
select throws_ok($$ select public.get_match_statistics('c1104000-0000-0000-0000-000000000001', 'c1102000-0000-0000-0000-000000000001') $$, '42501', null, 'anon cannot call get_match_statistics');
select throws_ok($$ select public.submit_match_statistics('c1104000-0000-0000-0000-000000000001', 'c1102000-0000-0000-0000-000000000001', 1::smallint, 9, '{}'::jsonb) $$, '42501', null, 'anon cannot call submit_match_statistics');
select throws_ok($$ select public.grant_statistics_access('c1101000-0000-0000-0000-000000000001', 'st-03@test.io', null) $$, '42501', null, 'anon cannot call grant_statistics_access');
select throws_ok($$ select public.list_statistics_access('c1101000-0000-0000-0000-000000000001') $$, '42501', null, 'anon cannot call list_statistics_access');
select throws_ok($$ select public.my_statistician_matches() $$, '42501', null, 'anon cannot call my_statistician_matches');
select throws_ok($$ select public.set_match_stats_status('c1104000-0000-0000-0000-000000000001', 'recording') $$, '42501', null, 'anon cannot call set_match_stats_status');
select throws_ok($$ select * from public.match_statistics $$, '42501', null, 'anon cannot read match_statistics');
reset role;

select finish();
rollback;
