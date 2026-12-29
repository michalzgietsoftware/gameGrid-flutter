-- match_result_log (S70): the trigger logs every result change, RLS lets only the league owner read,
-- clients cannot write, the log follows the match and league deletes (cascade), and the schedule RPC never logs.
begin;
create extension if not exists pgtap with schema extensions;
select plan(26);

insert into auth.users (id, email) values
  ('aaaaaaaa-0000-0000-0000-000000000001', 'owner@test.io'),
  ('bbbbbbbb-0000-0000-0000-000000000002', 'other@test.io');
-- account roles (S137): granted by the owner, never by the app; the fixture creates leagues or teams as authenticated
insert into public.user_capabilities (user_id, capability, source) values
  ('aaaaaaaa-0000-0000-0000-000000000001', 'organizer', 'granted');

set local role authenticated;
select set_config('request.jwt.claims', '{"sub":"aaaaaaaa-0000-0000-0000-000000000001","role":"authenticated"}', true);
-- L is PUBLIC on purpose: the non-owner still must not read its result log
insert into public.leagues (id, name, season_name, user_id, start_date, created_by, updated_by, is_public) values
  ('11111111-1111-1111-1111-111111111111', 'Public', '2026', 'aaaaaaaa-0000-0000-0000-000000000001', now() + interval '30 days', 'aaaaaaaa-0000-0000-0000-000000000001', 'aaaaaaaa-0000-0000-0000-000000000001', true),
  ('22222222-2222-2222-2222-222222222222', 'Second', '2026', 'aaaaaaaa-0000-0000-0000-000000000001', now() + interval '30 days', 'aaaaaaaa-0000-0000-0000-000000000001', 'aaaaaaaa-0000-0000-0000-000000000001', false);
insert into public.teams (id, league_id, name) values
  ('a1111111-1111-1111-1111-111111111111', '11111111-1111-1111-1111-111111111111', 'A'),
  ('a1111111-1111-1111-1111-222222222222', '11111111-1111-1111-1111-111111111111', 'B'),
  ('a2222222-2222-2222-2222-111111111111', '22222222-2222-2222-2222-222222222222', 'C'),
  ('a2222222-2222-2222-2222-222222222222', '22222222-2222-2222-2222-222222222222', 'D');
insert into public.matches (id, league_id, home_team_id, away_team_id, scheduled_at) values
  ('c1111111-1111-1111-1111-111111111111', '11111111-1111-1111-1111-111111111111', 'a1111111-1111-1111-1111-111111111111', 'a1111111-1111-1111-1111-222222222222', now() + interval '31 days'),
  ('c1111111-1111-1111-1111-222222222222', '11111111-1111-1111-1111-111111111111', 'a1111111-1111-1111-1111-111111111111', 'a1111111-1111-1111-1111-222222222222', now() + interval '32 days'),
  ('c2222222-2222-2222-2222-222222222222', '22222222-2222-2222-2222-222222222222', 'a2222222-2222-2222-2222-111111111111', 'a2222222-2222-2222-2222-222222222222', now() + interval '31 days');

-- 1-4: first result is logged as entered, by the caller
select lives_ok($$ update public.matches set status = 'FINISHED', home_score = 3, away_score = 1
  where id = 'c1111111-1111-1111-1111-111111111111' $$, 'owner enters the first result');
select is((select count(*)::int from public.match_result_log where match_id = 'c1111111-1111-1111-1111-111111111111' and kind = 'entered'),
  1, 'first result writes one entered row');
select is((select changed_by from public.match_result_log where match_id = 'c1111111-1111-1111-1111-111111111111'),
  'aaaaaaaa-0000-0000-0000-000000000001'::uuid, 'entered row records changed_by = auth.uid()');
select is((select count(*)::int from public.match_result_log where match_id = 'c1111111-1111-1111-1111-111111111111'
  and new_status = 'FINISHED' and new_home_score = 3 and new_away_score = 1),
  1, 'entered row carries the new result');

-- 5-6: S69, a direct overwrite of a FINISHED result is refused and writes no log row
select throws_ok($$ update public.matches set away_score = 2
  where id = 'c1111111-1111-1111-1111-111111111111' $$, 'P0001', 'result_already_submitted', 'a direct overwrite of a FINISHED result is refused');
select is((select count(*)::int from public.match_result_log where match_id = 'c1111111-1111-1111-1111-111111111111'
  and kind = 'overwritten'),
  0, 'a refused overwrite writes no overwritten row');

-- 7-8: writes that do not change result columns are accepted and log nothing
select lives_ok($$ update public.matches set scheduled_at = now() + interval '40 days', home_score = home_score
  where id = 'c1111111-1111-1111-1111-111111111111' $$, 'update without result change is accepted');
select is((select count(*)::int from public.match_result_log where match_id = 'c1111111-1111-1111-1111-111111111111'),
  1, 'update without result change writes no row');

-- 9-11: a direct set_scores change is refused; the owner correction (S69 RPC) logs kind corrected with the reason
select throws_ok($$ update public.matches set set_scores = '{"sets":[{"home":25,"away":20},{"home":20,"away":25},{"home":25,"away":20},{"home":20,"away":25},{"home":15,"away":10}]}'
  where id = 'c1111111-1111-1111-1111-111111111111' $$, 'P0001', 'result_already_submitted', 'a direct set_scores change of a FINISHED match is refused');
select lives_ok($$ select public.correct_match_result('c1111111-1111-1111-1111-111111111111', 3::smallint, 2::smallint,
  '{"sets":[{"home":25,"away":20},{"home":20,"away":25},{"home":25,"away":20},{"home":20,"away":25},{"home":15,"away":10}]}'::jsonb, 'wrong away score') $$,
  'owner corrects the result through correct_match_result');
select is((select count(*)::int from public.match_result_log where match_id = 'c1111111-1111-1111-1111-111111111111'
  and kind = 'corrected' and changed_by = 'aaaaaaaa-0000-0000-0000-000000000001'::uuid
  and reason = 'wrong away score' and old_away_score = 1 and new_away_score = 2 and new_set_scores is not null),
  1, 'corrected row keeps changed_by, the reason, old and new values');

-- 12-13: the schedule RPC deletes and inserts SCHEDULED matches and never logs
select is((select success from public.generate_league_schedule('11111111-1111-1111-1111-111111111111',
  '[{"home_team_id":"a1111111-1111-1111-1111-111111111111","away_team_id":"a1111111-1111-1111-1111-222222222222","scheduled_at":"2027-03-01T10:00:00Z"}]'::jsonb)),
  true, 'schedule regeneration succeeds');
select is((select count(*)::int from public.match_result_log where league_id = '11111111-1111-1111-1111-111111111111'),
  2, 'schedule regeneration writes no log rows');

-- 13-14: a non-owner cannot read the log of a public league and cannot write it
select set_config('request.jwt.claims', '{"sub":"bbbbbbbb-0000-0000-0000-000000000002","role":"authenticated"}', true);
select is((select count(*)::int from public.match_result_log where league_id = '11111111-1111-1111-1111-111111111111'),
  0, 'non-owner cannot read the result log of a public league');
select throws_ok($$ insert into public.match_result_log (match_id, league_id, kind, new_status) values
  ('c1111111-1111-1111-1111-111111111111', '11111111-1111-1111-1111-111111111111', 'entered', 'FINISHED') $$,
  '42501', null, 'non-owner cannot insert log rows');

-- 15-17: the owner cannot write the log either (no insert, update or delete for clients)
select set_config('request.jwt.claims', '{"sub":"aaaaaaaa-0000-0000-0000-000000000001","role":"authenticated"}', true);
select throws_ok($$ insert into public.match_result_log (match_id, league_id, kind, new_status) values
  ('c1111111-1111-1111-1111-111111111111', '11111111-1111-1111-1111-111111111111', 'entered', 'FINISHED') $$,
  '42501', null, 'owner cannot insert log rows');
select throws_ok($$ update public.match_result_log set kind = 'entered' $$, '42501', null, 'owner cannot update log rows');
select throws_ok($$ delete from public.match_result_log $$, '42501', null, 'owner cannot delete log rows');

-- 18-19: anon can neither read nor write the log
set local role anon;
select set_config('request.jwt.claims', '{"role":"anon"}', true);
select throws_ok($$ select count(*) from public.match_result_log $$, '42501', null, 'anon cannot read the result log');
select throws_ok($$ insert into public.match_result_log (match_id, league_id, kind, new_status) values
  ('c1111111-1111-1111-1111-111111111111', '11111111-1111-1111-1111-111111111111', 'entered', 'FINISHED') $$,
  '42501', null, 'anon cannot insert log rows');

-- 20: a FINISHED match cannot be deleted by the owner (S124), so its log stays
set local role authenticated;
select set_config('request.jwt.claims', '{"sub":"aaaaaaaa-0000-0000-0000-000000000001","role":"authenticated"}', true);
select throws_ok($$ delete from public.matches where id = 'c1111111-1111-1111-1111-111111111111' $$, 'P0001', 'finished_match_protected', 'owner cannot delete a FINISHED match with a log');

-- 21-22: deleting a league removes its log (cascade through matches and directly)
select lives_ok($$ update public.matches set status = 'FINISHED', home_score = 3, away_score = 0
  where id = 'c2222222-2222-2222-2222-222222222222' $$, 'owner enters a result in the second league');
select is((select count(*)::int from public.match_result_log where league_id = '22222222-2222-2222-2222-222222222222'),
  1, 'second league has a log row before deletion');
select lives_ok($$ delete from public.leagues where id = '22222222-2222-2222-2222-222222222222' $$, 'owner deletes the league');

-- cascade checks run as a privileged role, so they do not depend on the owner's RLS view
reset role;
select is((select count(*)::int from public.match_result_log where match_id = 'c1111111-1111-1111-1111-111111111111'),
  2, 'the refused delete of a FINISHED match leaves its log rows (privileged check, S124)');
select is((select count(*)::int from public.match_result_log where league_id = '22222222-2222-2222-2222-222222222222'),
  0, 'deleting a league removes its log rows (privileged check)');

select * from finish();
rollback;
