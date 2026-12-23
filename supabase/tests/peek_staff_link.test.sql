-- S109 iteration 2: peek_staff_link (read-only preview of a statistician link, migration 20261222180000).
-- Covers: a valid token returns the team name and does not claim (the claim still works afterwards), an expired,
-- a claimed, a revoked and a wrong token are invalid_or_expired_claim (each a recorded failure), the five-failure
-- limit is shared with claim_staff_link, grants (authenticated only), not_authenticated, and the answer carries the
-- team name only.
-- Users (uuid suffix): 01 manager of Peek Alpha, 02 invitee, 03 another account that claims token D.
begin;
create extension if not exists pgtap with schema extensions;
select plan(18);

insert into auth.users (id, email, email_confirmed_at) values
  ('d1090000-0000-0000-0000-000000000001', 'peek-01@test.io', now()),
  ('d1090000-0000-0000-0000-000000000002', 'peek-02@test.io', now()),
  ('d1090000-0000-0000-0000-000000000003', 'peek-03@test.io', now());

insert into public.team_profiles (id, name, declaration_version, created_by) values
  ('d1081000-0000-0000-0000-000000000001', 'Peek Alpha', 'team-declaration-2027-01', 'd1090000-0000-0000-0000-000000000001');

insert into public.team_people (id, team_profile_id, first_name, last_name, roles) values
  ('d1082000-0000-0000-0000-00000000000a', 'd1081000-0000-0000-0000-000000000001', 'Ann', 'A', array['statistician']::public.team_role[]),
  ('d1082000-0000-0000-0000-00000000000c', 'd1081000-0000-0000-0000-000000000001', 'Cid', 'C', array['statistician']::public.team_role[]),
  ('d1082000-0000-0000-0000-00000000000d', 'd1081000-0000-0000-0000-000000000001', 'Dan', 'D', array['statistician']::public.team_role[]),
  ('d1082000-0000-0000-0000-00000000000e', 'd1081000-0000-0000-0000-000000000001', 'Eve', 'E', array['statistician']::public.team_role[]);

-- the manager creates the links (as the manager)
select set_config('request.jwt.claims', '{"sub":"d1090000-0000-0000-0000-000000000001","role":"authenticated"}', true);
select set_config('pk.tA', public.create_staff_link('d1082000-0000-0000-0000-00000000000a')->>'token', true);
select set_config('pk.tC', public.create_staff_link('d1082000-0000-0000-0000-00000000000c')->>'token', true);
select set_config('pk.tD', public.create_staff_link('d1082000-0000-0000-0000-00000000000d')->>'token', true);
select set_config('pk.tE1', public.create_staff_link('d1082000-0000-0000-0000-00000000000e')->>'token', true);
select set_config('pk.tE2', public.create_staff_link('d1082000-0000-0000-0000-00000000000e')->>'token', true);

-- C expires: created eight days ago, so it ended yesterday (the table keeps expires_at = created_at + 7 days)
update public.team_staff_links
  set created_at = now() - interval '8 days', expires_at = now() - interval '1 day'
  where person_id = 'd1082000-0000-0000-0000-00000000000c';

-- D is claimed by account 03 before the peek
select set_config('request.jwt.claims', '{"sub":"d1090000-0000-0000-0000-000000000003","role":"authenticated"}', true);
select public.claim_staff_link(current_setting('pk.tD'), 'statistician-declaration-2027-01');

-- the invitee (02): a valid token previews the team, the preview is repeatable and claims nothing
select set_config('request.jwt.claims', '{"sub":"d1090000-0000-0000-0000-000000000002","role":"authenticated"}', true);
select is(public.peek_staff_link(current_setting('pk.tA'))->>'team_name', 'Peek Alpha',
  'a valid token returns the team name');
select is(public.peek_staff_link(current_setting('pk.tA'))->>'team_name', 'Peek Alpha',
  'the same token can be previewed again');
select is((select user_id from public.team_people where id = 'd1082000-0000-0000-0000-00000000000a'), null::uuid,
  'a preview links nothing');
select is(public.claim_staff_link(current_setting('pk.tA'), 'statistician-declaration-2027-01')->>'team_name', 'Peek Alpha',
  'the token is still claimable after a preview');

-- five failures in a row: wrong token, claimed, expired, revoked, wrong token again
select is(public.peek_staff_link('nope-token-000000000001')->>'error', 'invalid_or_expired_claim',
  'a wrong token is invalid_or_expired_claim');
select is(public.peek_staff_link(current_setting('pk.tD'))->>'error', 'invalid_or_expired_claim',
  'a token that is already claimed is invalid_or_expired_claim');
select is(public.peek_staff_link(current_setting('pk.tC'))->>'error', 'invalid_or_expired_claim',
  'an expired token is invalid_or_expired_claim');
select is(public.peek_staff_link(current_setting('pk.tE1'))->>'error', 'invalid_or_expired_claim',
  'a revoked token (replaced by a new link) is invalid_or_expired_claim');
select is(public.peek_staff_link('nope-token-000000000002')->>'error', 'invalid_or_expired_claim',
  'the fifth failure is recorded too');

-- the limit is shared with claim_staff_link: a valid token is rate_limited by both
select is(public.peek_staff_link(current_setting('pk.tE2'))->>'error', 'rate_limited',
  'after five failures a valid token is rate_limited by the preview');
select is(public.claim_staff_link(current_setting('pk.tE2'), 'statistician-declaration-2027-01')->>'error', 'rate_limited',
  'the claim shares the same five-failure limit');
select is((select count(*)::int from public.team_staff_link_attempts where user_id = 'd1090000-0000-0000-0000-000000000002'),
  5, 'exactly the five failures are recorded (rate-limited answers record nothing)');
select ok((select claimed_at is null from public.team_staff_links
  where token_hash = extensions.digest(convert_to(current_setting('pk.tE2'), 'UTF8'), 'sha256')),
  'the rate-limited token stays unclaimed');

-- the answer carries the team name only
select is((select count(*)::int from jsonb_object_keys(public.peek_staff_link(current_setting('pk.tE2')))), 1,
  'the answer has one key (no personal data)');

-- grants: authenticated only
select ok(has_function_privilege('authenticated', 'public.peek_staff_link(text)', 'execute'),
  'authenticated may execute peek_staff_link');
select ok(not has_function_privilege('anon', 'public.peek_staff_link(text)', 'execute'),
  'anon may not execute peek_staff_link');
select ok(not exists (
    select 1 from pg_proc p join pg_namespace n on n.oid = p.pronamespace, aclexplode(p.proacl) a
    where n.nspname = 'public' and p.proname = 'peek_staff_link' and a.grantee = 0),
  'PUBLIC may not execute peek_staff_link');

-- no session
select set_config('request.jwt.claims', '', true);
select throws_ok($$ select public.peek_staff_link('nope') $$, '42501', 'not_authenticated',
  'a preview without a session is not_authenticated');

select finish();
rollback;
