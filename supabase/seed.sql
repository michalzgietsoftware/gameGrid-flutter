-- seed.sql: DEV ONLY demo and test data.
-- Runs ONLY on `supabase db reset` against the local Supabase stack (config.toml [db.seed]).
-- It NEVER runs on hosted projects: `supabase db push` does not execute seed files, and no
-- deploy workflow references this file. Do not copy these credentials anywhere else.
-- Test users (local only, password for both: devpassword123):
--   dev-owner@example.com   owns three leagues, one per status (PLANNED, STARTED, FINISHED)
--   dev-second@example.com  owns one PLANNED league (isolation checks)
-- All seed leagues are private (is_public = false). The pgTAP suite counts public rows
-- globally, so public demo leagues would break it.
-- System and archive users are NOT created here: they live in migration 20260101000400.

-- auth users (password login works locally through GoTrue)
-- GoTrue scans its token columns as non-null strings, so they are set to '' (not NULL).
insert into auth.users (id, instance_id, aud, role, email, encrypted_password, email_confirmed_at, created_at, updated_at, raw_app_meta_data, raw_user_meta_data,
  confirmation_token, recovery_token, email_change_token_new, email_change, email_change_token_current, phone_change, phone_change_token, reauthentication_token)
values
  ('5eed0000-0000-0000-0000-000000000101', '00000000-0000-0000-0000-000000000000', 'authenticated', 'authenticated',
   'dev-owner@example.com', extensions.crypt('devpassword123', extensions.gen_salt('bf')), now(), now(), now(),
   '{"provider":"email","providers":["email"]}', '{"full_name":"Dev Owner"}', '', '', '', '', '', '', '', ''),
  ('5eed0000-0000-0000-0000-000000000102', '00000000-0000-0000-0000-000000000000', 'authenticated', 'authenticated',
   'dev-second@example.com', extensions.crypt('devpassword123', extensions.gen_salt('bf')), now(), now(), now(),
   '{"provider":"email","providers":["email"]}', '{"full_name":"Dev Second"}', '', '', '', '', '', '', '', '')
on conflict (id) do nothing;

insert into auth.identities (id, user_id, identity_data, provider, provider_id, last_sign_in_at, created_at, updated_at)
values
  (gen_random_uuid(), '5eed0000-0000-0000-0000-000000000101',
   jsonb_build_object('sub', '5eed0000-0000-0000-0000-000000000101', 'email', 'dev-owner@example.com', 'email_verified', true),
   'email', '5eed0000-0000-0000-0000-000000000101', now(), now(), now()),
  (gen_random_uuid(), '5eed0000-0000-0000-0000-000000000102',
   jsonb_build_object('sub', '5eed0000-0000-0000-0000-000000000102', 'email', 'dev-second@example.com', 'email_verified', true),
   'email', '5eed0000-0000-0000-0000-000000000102', now(), now(), now())
on conflict do nothing;

-- leagues: the signup trigger created the profiles. Audit columns are supplied explicitly
-- because seeding runs without auth.uid().
-- Lifecycle triggers decide the status: inserting a finished match moves a league to STARTED,
-- and a league with no SCHEDULED match left becomes FINISHED. So PLANNED needs no matches,
-- and STARTED/FINISHED are reached by inserting matches in the order below.
-- account roles (S137, decision 0023): the dev owner creates leagues and teams in the app (granted, as the owner would)
insert into user_capabilities (user_id, capability, source) values
  ('5eed0000-0000-0000-0000-000000000101', 'organizer', 'granted'),
  ('5eed0000-0000-0000-0000-000000000101', 'team_owner', 'granted')
on conflict (user_id, capability) do nothing;

insert into leagues (id, name, season_name, user_id, start_date, finished_at, is_public, created_by, updated_by)
values
  ('a0000000-0000-0000-0000-000000000001', 'Dev Planned League', '2027', '5eed0000-0000-0000-0000-000000000101',
   now() + interval '30 days', null, false, '5eed0000-0000-0000-0000-000000000101', '5eed0000-0000-0000-0000-000000000101'),
  ('a0000000-0000-0000-0000-000000000002', 'Dev Started League', '2026', '5eed0000-0000-0000-0000-000000000101',
   now() - interval '14 days', null, false, '5eed0000-0000-0000-0000-000000000101', '5eed0000-0000-0000-0000-000000000101'),
  ('a0000000-0000-0000-0000-000000000003', 'Dev Finished League', '2025', '5eed0000-0000-0000-0000-000000000101',
   now() - interval '60 days', now() - interval '1 day', false, '5eed0000-0000-0000-0000-000000000101', '5eed0000-0000-0000-0000-000000000101'),
  ('a0000000-0000-0000-0000-000000000004', 'Second User League', '2027', '5eed0000-0000-0000-0000-000000000102',
   now() + interval '45 days', null, false, '5eed0000-0000-0000-0000-000000000102', '5eed0000-0000-0000-0000-000000000102')
on conflict (id) do nothing;

-- teams: four per league (round robin = 6 matches)
insert into teams (id, league_id, name)
select
  ('b0000000-0000-0000-0000-' || lpad((l.n * 10 + t.n)::text, 12, '0'))::uuid,
  ('a0000000-0000-0000-0000-' || lpad(l.n::text, 12, '0'))::uuid,
  'Team ' || t.n
from (values (1), (2), (3), (4)) as l(n)
cross join (values (1), (2), (3), (4)) as t(n)

on conflict (id) do nothing;

-- matches: the STARTED league gets SCHEDULED matches first, then FINISHED ones
-- ids: c0000000-...-0000000000NN, NN = running match number
-- set_scores (validate_set_scores_trigger) is consistent with home_score / away_score: set points 25:20,
-- 25:23, 27:25, 25:21 and 15:12 in a 5th set, the side that won the set gets the first number.
insert into matches (id, league_id, home_team_id, away_team_id, scheduled_at, status, home_score, away_score, set_scores)
values
  -- STARTED league (league 2): 3 finished, 3 scheduled
  ('c0000000-0000-0000-0000-000000000026', 'a0000000-0000-0000-0000-000000000002', 'b0000000-0000-0000-0000-000000000021', 'b0000000-0000-0000-0000-000000000024', now() + interval '1 day', 'SCHEDULED', null, null, null),
  ('c0000000-0000-0000-0000-000000000027', 'a0000000-0000-0000-0000-000000000002', 'b0000000-0000-0000-0000-000000000022', 'b0000000-0000-0000-0000-000000000023', now() + interval '2 days', 'SCHEDULED', null, null, null),
  ('c0000000-0000-0000-0000-000000000028', 'a0000000-0000-0000-0000-000000000002', 'b0000000-0000-0000-0000-000000000023', 'b0000000-0000-0000-0000-000000000021', now() + interval '3 days', 'SCHEDULED', null, null, null),
  ('c0000000-0000-0000-0000-000000000029', 'a0000000-0000-0000-0000-000000000002', 'b0000000-0000-0000-0000-000000000024', 'b0000000-0000-0000-0000-000000000022', now() + interval '4 days', 'SCHEDULED', null, null, null),
  ('c0000000-0000-0000-0000-000000000030', 'a0000000-0000-0000-0000-000000000002', 'b0000000-0000-0000-0000-000000000021', 'b0000000-0000-0000-0000-000000000022', now() - interval '7 days', 'FINISHED', 3, 1,
    '{"sets": [{"home": 25, "away": 20}, {"home": 25, "away": 23}, {"home": 25, "away": 27}, {"home": 25, "away": 21}]}'::jsonb),
  ('c0000000-0000-0000-0000-000000000031', 'a0000000-0000-0000-0000-000000000002', 'b0000000-0000-0000-0000-000000000023', 'b0000000-0000-0000-0000-000000000024', now() - interval '6 days', 'FINISHED', 2, 3,
    '{"sets": [{"home": 25, "away": 20}, {"home": 23, "away": 25}, {"home": 25, "away": 27}, {"home": 25, "away": 21}, {"home": 12, "away": 15}]}'::jsonb),
  -- FINISHED league (league 3): 6 finished matches, 3-0 / 3-1 / 3-2 results
  ('c0000000-0000-0000-0000-000000000040', 'a0000000-0000-0000-0000-000000000003', 'b0000000-0000-0000-0000-000000000031', 'b0000000-0000-0000-0000-000000000032', now() - interval '50 days', 'FINISHED', 3, 0,
    '{"sets": [{"home": 25, "away": 20}, {"home": 25, "away": 23}, {"home": 27, "away": 25}]}'::jsonb),
  ('c0000000-0000-0000-0000-000000000041', 'a0000000-0000-0000-0000-000000000003', 'b0000000-0000-0000-0000-000000000033', 'b0000000-0000-0000-0000-000000000034', now() - interval '49 days', 'FINISHED', 3, 1,
    '{"sets": [{"home": 25, "away": 20}, {"home": 25, "away": 23}, {"home": 25, "away": 27}, {"home": 25, "away": 21}]}'::jsonb),
  ('c0000000-0000-0000-0000-000000000042', 'a0000000-0000-0000-0000-000000000003', 'b0000000-0000-0000-0000-000000000031', 'b0000000-0000-0000-0000-000000000033', now() - interval '48 days', 'FINISHED', 2, 3,
    '{"sets": [{"home": 25, "away": 20}, {"home": 23, "away": 25}, {"home": 25, "away": 27}, {"home": 25, "away": 21}, {"home": 12, "away": 15}]}'::jsonb),
  ('c0000000-0000-0000-0000-000000000043', 'a0000000-0000-0000-0000-000000000003', 'b0000000-0000-0000-0000-000000000032', 'b0000000-0000-0000-0000-000000000034', now() - interval '47 days', 'FINISHED', 3, 2,
    '{"sets": [{"home": 25, "away": 20}, {"home": 23, "away": 25}, {"home": 27, "away": 25}, {"home": 21, "away": 25}, {"home": 15, "away": 12}]}'::jsonb),
  ('c0000000-0000-0000-0000-000000000044', 'a0000000-0000-0000-0000-000000000003', 'b0000000-0000-0000-0000-000000000031', 'b0000000-0000-0000-0000-000000000034', now() - interval '46 days', 'FINISHED', 3, 0,
    '{"sets": [{"home": 25, "away": 20}, {"home": 25, "away": 23}, {"home": 27, "away": 25}]}'::jsonb),
  ('c0000000-0000-0000-0000-000000000045', 'a0000000-0000-0000-0000-000000000003', 'b0000000-0000-0000-0000-000000000032', 'b0000000-0000-0000-0000-000000000033', now() - interval '45 days', 'FINISHED', 1, 3,
    '{"sets": [{"home": 20, "away": 25}, {"home": 25, "away": 23}, {"home": 25, "away": 27}, {"home": 21, "away": 25}]}'::jsonb)
on conflict (id) do nothing;

-- Email worker (S104), LOCAL ONLY. pg_cron reads these Vault secrets; the values are the dev values of
-- config.toml [edge_runtime.secrets] (not secrets). The URL is the Kong gateway alias (kong) on the local Docker network.
select vault.create_secret('http://kong:8000/functions/v1/email-worker', 'email_worker_url', 'Local email worker URL (S104)');
select vault.create_secret('local-dev-email-worker-secret', 'email_worker_secret', 'Local dev shared secret for the email worker (S104)');
