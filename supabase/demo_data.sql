-- demo_data.sql: DEV ONLY demo data for UI review (S82, S135).
-- Applied by scripts/demo_data.sh (mise run db-demo / db-reset-demo) to the local Supabase stack, and by
-- .github/workflows/test-demo-data.yml (manual, S135) to the TEST project only. NEVER production.
-- Not in config.toml [db.seed], not in db reset, CI or pgTAP.
-- The password is the psql variable demo_password (local: devpassword123, set by scripts/demo_data.sh).
-- Run it with: psql ... -v demo_password=<password> -f supabase/demo_data.sql
-- Public demo leagues break the pgTAP counts of public rows: run `mise run db-reset` before `mise run db-test`.
--
-- Users (password for both: the demo_password variable; local devpassword123):
--   demo-owner@example.com  owns 12 leagues: PLANNED x4, STARTED x3, FINISHED x3, ARCHIVED x2 (not listed by the app)
--   demo-empty@example.com  owns no leagues (empty state)
-- Statuses are decided by the lifecycle triggers (see migration 20260101000100), never set by hand:
--   PLANNED   = no matches, start date in the future
--   STARTED   = SCHEDULED matches inserted first (start date in the past), then some FINISHED ones
--   FINISHED  = only FINISHED matches (the trigger moves PLANNED -> STARTED -> FINISHED on the first two rows)
-- FINISHED matches carry set_scores (3-5 sets, realistic volleyball set points) consistent with home_score and
-- away_score, so the Schedule tab shows set results. Every set is validated by validate_set_scores_trigger.
-- Idempotent: demo leagues (by fixed id) are deleted first, which cascades to their teams and matches;
-- demo users use on conflict do nothing. Re-running gives the same rows.
-- The file runs inside one transaction: a failed verification at the end rolls everything back.
--
-- Fixed id ranges (distinct from seed.sql a0000000 / b0000000 / c0000000 and the 5eed0000 seed users):
--   users     5eed0000-0000-0000-0000-000000000201 (owner), ...202 (empty)
--   leagues   d0000000-0000-0000-0000-0000000000NN  (NN = 01..12)
--   teams     e0000000-0000-0000-0000-<league*10 + team, 12 digits>
--   matches   f0000000-0000-0000-0000-<league*100 + match index, 12 digits>

begin;

-- users (GoTrue-compatible, same shape as seed.sql: '' token columns, identities row, confirmed email)
insert into auth.users (id, instance_id, aud, role, email, encrypted_password, email_confirmed_at, created_at, updated_at, raw_app_meta_data, raw_user_meta_data,
  confirmation_token, recovery_token, email_change_token_new, email_change, email_change_token_current, phone_change, phone_change_token, reauthentication_token)
values
  ('5eed0000-0000-0000-0000-000000000201', '00000000-0000-0000-0000-000000000000', 'authenticated', 'authenticated',
   'demo-owner@example.com', extensions.crypt(:'demo_password', extensions.gen_salt('bf')), now(), now(), now(),
   '{"provider":"email","providers":["email"]}', '{"full_name":"Demo Owner"}', '', '', '', '', '', '', '', ''),
  ('5eed0000-0000-0000-0000-000000000202', '00000000-0000-0000-0000-000000000000', 'authenticated', 'authenticated',
   'demo-empty@example.com', extensions.crypt(:'demo_password', extensions.gen_salt('bf')), now(), now(), now(),
   '{"provider":"email","providers":["email"]}', '{"full_name":"Demo Empty"}', '', '', '', '', '', '', '', '')
on conflict (id) do nothing;

insert into auth.identities (id, user_id, identity_data, provider, provider_id, last_sign_in_at, created_at, updated_at)
values
  (gen_random_uuid(), '5eed0000-0000-0000-0000-000000000201',
   jsonb_build_object('sub', '5eed0000-0000-0000-0000-000000000201', 'email', 'demo-owner@example.com', 'email_verified', true),
   'email', '5eed0000-0000-0000-0000-000000000201', now(), now(), now()),
  (gen_random_uuid(), '5eed0000-0000-0000-0000-000000000202',
   jsonb_build_object('sub', '5eed0000-0000-0000-0000-000000000202', 'email', 'demo-empty@example.com', 'email_verified', true),
   'email', '5eed0000-0000-0000-0000-000000000202', now(), now(), now())
on conflict do nothing;

-- account roles (S137): the demo owner creates leagues and teams in the app, so it holds organizer and team_owner
insert into user_capabilities (user_id, capability, source) values
  ('5eed0000-0000-0000-0000-000000000201', 'organizer', 'granted'),
  ('5eed0000-0000-0000-0000-000000000201', 'team_owner', 'granted')
on conflict (user_id, capability) do nothing;

-- reset the demo leagues (teams and matches cascade)
delete from leagues
where id in (select ('d0000000-0000-0000-0000-' || lpad(n::text, 12, '0'))::uuid from generate_series(1, 12) as n);

-- leagues. Audit columns are explicit because this runs without auth.uid().
-- Long names: league 1 has a name and a season of exactly 100 characters (checked below).
insert into leagues (id, name, season_name, user_id, start_date, is_public, archived_at, created_by, updated_by)
values
  -- PLANNED (start date in the future, no matches)
  ('d0000000-0000-0000-0000-000000000001', 'Demo league with a name of exactly one hundred characters to check layout and wrapping in lists here',
   'Sezon 2026/2027 wiosna i lato, opis sezonu do testów układu ekranu i zawijania tekstu w kartach liga',
   '5eed0000-0000-0000-0000-000000000201', now() + interval '30 days', false, null,
   '5eed0000-0000-0000-0000-000000000201', '5eed0000-0000-0000-0000-000000000201'),
  ('d0000000-0000-0000-0000-000000000002', 'Superlongsinglewordleaguenamewithoutanyspacesforoverflowandwrappingtestsinthelistcardsxyz',
   '2027', '5eed0000-0000-0000-0000-000000000201', now() + interval '45 days', false, null,
   '5eed0000-0000-0000-0000-000000000201', '5eed0000-0000-0000-0000-000000000201'),
  ('d0000000-0000-0000-0000-000000000003', 'Liga Łódzka ąęśćżźńó 2027', '2027 wiosna',
   '5eed0000-0000-0000-0000-000000000201', now() + interval '20 days', true, null,
   '5eed0000-0000-0000-0000-000000000201', '5eed0000-0000-0000-0000-000000000201'),
  ('d0000000-0000-0000-0000-000000000004', 'Beach Cup 2027', 'Autumn',
   '5eed0000-0000-0000-0000-000000000201', now() + interval '90 days', false, null,
   '5eed0000-0000-0000-0000-000000000201', '5eed0000-0000-0000-0000-000000000201'),
  -- STARTED (start date in the past, scheduled matches still open)
  ('d0000000-0000-0000-0000-000000000005', 'Zimowa Liga Halowa', '2026/2027',
   '5eed0000-0000-0000-0000-000000000201', now() - interval '14 days', false, null,
   '5eed0000-0000-0000-0000-000000000201', '5eed0000-0000-0000-0000-000000000201'),
  ('d0000000-0000-0000-0000-000000000006', 'Friday Night Smash', '2026',
   '5eed0000-0000-0000-0000-000000000201', now() - interval '7 days', true, null,
   '5eed0000-0000-0000-0000-000000000201', '5eed0000-0000-0000-0000-000000000201'),
  ('d0000000-0000-0000-0000-000000000007', 'Office League', '2026',
   '5eed0000-0000-0000-0000-000000000201', now() - interval '21 days', false, null,
   '5eed0000-0000-0000-0000-000000000201', '5eed0000-0000-0000-0000-000000000201'),
  -- FINISHED (all matches finished)
  ('d0000000-0000-0000-0000-000000000008', 'Spring Cup 2026', '2026',
   '5eed0000-0000-0000-0000-000000000201', now() - interval '90 days', true, null,
   '5eed0000-0000-0000-0000-000000000201', '5eed0000-0000-0000-0000-000000000201'),
  ('d0000000-0000-0000-0000-000000000009', 'Summer Open 2026', '2026',
   '5eed0000-0000-0000-0000-000000000201', now() - interval '120 days', false, null,
   '5eed0000-0000-0000-0000-000000000201', '5eed0000-0000-0000-0000-000000000201'),
  ('d0000000-0000-0000-0000-000000000010', 'Regional Trophy 2025', '2025',
   '5eed0000-0000-0000-0000-000000000201', now() - interval '300 days', false, null,
   '5eed0000-0000-0000-0000-000000000201', '5eed0000-0000-0000-0000-000000000201'),
  -- ARCHIVED (archived_at set: the app must not list them)
  ('d0000000-0000-0000-0000-000000000011', 'Old Started Cup', '2025',
   '5eed0000-0000-0000-0000-000000000201', now() - interval '60 days', false, now() - interval '2 days',
   '5eed0000-0000-0000-0000-000000000201', '5eed0000-0000-0000-0000-000000000201'),
  ('d0000000-0000-0000-0000-000000000012', 'Archived Finished Cup', '2024',
   '5eed0000-0000-0000-0000-000000000201', now() - interval '200 days', false, now() - interval '2 days',
   '5eed0000-0000-0000-0000-000000000201', '5eed0000-0000-0000-0000-000000000201');

-- plan per league: team count (4-8), matches to finish (the rest stay SCHEDULED), 0 = no matches
create temp table demo_plan (
  n int primary key,
  team_count int not null,
  finished_count int not null,
  has_matches boolean not null
);
insert into demo_plan (n, team_count, finished_count, has_matches) values
  (1, 4, 0, false), (2, 6, 0, false), (3, 5, 0, false), (4, 8, 0, false),
  (5, 6, 6, true), (6, 4, 3, true), (7, 5, 4, true),
  (8, 4, 6, true), (9, 7, 21, true), (10, 8, 28, true),
  (11, 4, 2, true), (12, 5, 10, true);

-- teams: team_count per league, names unique within a league
insert into teams (id, league_id, name)
select
  ('e0000000-0000-0000-0000-' || lpad((p.n * 10 + g.t)::text, 12, '0'))::uuid,
  ('d0000000-0000-0000-0000-' || lpad(p.n::text, 12, '0'))::uuid,
  (array['Ostra Piątka', 'Blok Team', 'Kamikaze Spikers', 'Set Point Crew', 'Libero Lions',
         'Netcord Ninjas', 'Smash Brothers Volleyball Club Extra Long Name', 'Zielona Siatka'])[g.t]
from demo_plan p
cross join generate_series(1, 8) as g(t)
where g.t <= p.team_count;

-- round robin pairs per league (home/away alternate by match index), leagues with matches only
create temp table demo_match_src as
select
  n,
  idx,
  case when idx % 2 = 1 then a else b end as home_t,
  case when idx % 2 = 1 then b else a end as away_t
from (
  select p.n, (row_number() over (partition by p.n order by i.t, j.t))::int as idx, i.t as a, j.t as b
  from demo_plan p
  cross join generate_series(1, 8) as i(t)
  cross join generate_series(1, 8) as j(t)
  where p.has_matches and i.t < j.t and j.t <= p.team_count
) as pairs;

-- matches, step 1: SCHEDULED rows first (the STARTED leagues keep some open)
insert into matches (id, league_id, home_team_id, away_team_id, scheduled_at, status, home_score, away_score)
select
  ('f0000000-0000-0000-0000-' || lpad((s.n * 100 + s.idx)::text, 12, '0'))::uuid,
  ('d0000000-0000-0000-0000-' || lpad(s.n::text, 12, '0'))::uuid,
  ('e0000000-0000-0000-0000-' || lpad((s.n * 10 + s.home_t)::text, 12, '0'))::uuid,
  ('e0000000-0000-0000-0000-' || lpad((s.n * 10 + s.away_t)::text, 12, '0'))::uuid,
  now() + make_interval(days => s.idx),
  'SCHEDULED', null, null
from demo_match_src s
join demo_plan p on p.n = s.n
where s.idx > p.finished_count
order by s.n, s.idx;

-- matches, step 2: FINISHED rows with 3-0 / 3-1 / 3-2 / 2-3 / 1-3 / 0-3 results and matching set_scores.
-- The pattern says which side won each set in order ('H' home, 'A' away); its home and away counts are the
-- final score. Set points by set number (validate_set_scores_trigger): set 1 25:20, set 2 25:23,
-- set 3 27:25 (deuce, margin exactly 2), set 4 25:21, set 5 15:12 (only in 5-set matches). The winner
-- side gets the first number. The trigger checks the sets against home_score / away_score on insert.
insert into matches (id, league_id, home_team_id, away_team_id, scheduled_at, status, home_score, away_score, set_scores)
select
  f.id,
  f.league_id,
  f.home_team_id,
  f.away_team_id,
  f.scheduled_at,
  'FINISHED',
  f.home_score,
  f.away_score,
  jsonb_build_object('sets', (
    select jsonb_agg(
      case when substr(f.pattern, k, 1) = 'H'
        then jsonb_build_object('home', pts.won, 'away', pts.lost)
        else jsonb_build_object('home', pts.lost, 'away', pts.won)
      end
      order by k
    )
    from generate_series(1, length(f.pattern)) as k
    cross join lateral (
      select (array[25, 25, 27, 25, 15])[k] as won, (array[20, 23, 25, 21, 12])[k] as lost
    ) as pts
  ))
from (
  select
    s.n,
    s.idx,
    ('f0000000-0000-0000-0000-' || lpad((s.n * 100 + s.idx)::text, 12, '0'))::uuid as id,
    ('d0000000-0000-0000-0000-' || lpad(s.n::text, 12, '0'))::uuid as league_id,
    ('e0000000-0000-0000-0000-' || lpad((s.n * 10 + s.home_t)::text, 12, '0'))::uuid as home_team_id,
    ('e0000000-0000-0000-0000-' || lpad((s.n * 10 + s.away_t)::text, 12, '0'))::uuid as away_team_id,
    now() - make_interval(days => s.idx) as scheduled_at,
    case s.idx % 6 when 0 then 3 when 1 then 3 when 2 then 3 when 3 then 2 when 4 then 1 else 0 end::smallint as home_score,
    case s.idx % 6 when 0 then 0 when 1 then 1 when 2 then 2 when 3 then 3 when 4 then 3 else 3 end::smallint as away_score,
    case s.idx % 6 when 0 then 'HHH' when 1 then 'HHAH' when 2 then 'HAHAH' when 3 then 'HAAHA' when 4 then 'AHAA' else 'AAA' end as pattern
  from demo_match_src s
  join demo_plan p on p.n = s.n
  where s.idx <= p.finished_count
) as f
order by f.n, f.idx;

drop table demo_match_src;
drop table demo_plan;

-- verification: the statuses come from the triggers. Any mismatch raises, the transaction rolls back
-- and ON_ERROR_STOP makes the script (and scripts/demo_data.sh) exit non-zero.
do $$
declare
  v_owner constant uuid := '5eed0000-0000-0000-0000-000000000201';
  v_empty constant uuid := '5eed0000-0000-0000-0000-000000000202';
  v_planned int;
  v_started int;
  v_finished int;
  v_arch_started int;
  v_arch_finished int;
  v_empty_count int;
  v_status_mismatch int;
  v_bad_teams int;
  v_name_len int;
  v_season_len int;
begin
  select
    count(*) filter (where archived_at is null and status = 'PLANNED'),
    count(*) filter (where archived_at is null and status = 'STARTED'),
    count(*) filter (where archived_at is null and status = 'FINISHED'),
    count(*) filter (where archived_at is not null and status = 'STARTED'),
    count(*) filter (where archived_at is not null and status = 'FINISHED')
  into v_planned, v_started, v_finished, v_arch_started, v_arch_finished
  from leagues
  where user_id = v_owner;

  if (v_planned, v_started, v_finished, v_arch_started, v_arch_finished) is distinct from (4, 3, 3, 1, 1) then
    raise exception 'demo_data verification: demo-owner planned=% started=% finished=% archived_started=% archived_finished=% (expected 4 3 3 1 1)',
      v_planned, v_started, v_finished, v_arch_started, v_arch_finished;
  end if;

  select count(*) into v_empty_count from leagues where user_id = v_empty;
  if v_empty_count <> 0 then
    raise exception 'demo_data verification: demo-empty owns % leagues (expected 0)', v_empty_count;
  end if;

  select count(*) into v_status_mismatch
  from (values (1, 'PLANNED'), (2, 'PLANNED'), (3, 'PLANNED'), (4, 'PLANNED'),
               (5, 'STARTED'), (6, 'STARTED'), (7, 'STARTED'),
               (8, 'FINISHED'), (9, 'FINISHED'), (10, 'FINISHED'),
               (11, 'STARTED'), (12, 'FINISHED')) as e(n, expected)
  join leagues l on l.id = ('d0000000-0000-0000-0000-' || lpad(e.n::text, 12, '0'))::uuid
  where l.status::text <> e.expected;
  if v_status_mismatch <> 0 then
    raise exception 'demo_data verification: % demo league(s) have an unexpected status', v_status_mismatch;
  end if;

  select count(*) into v_bad_teams
  from (
    select l.id, count(t.id) as team_count
    from leagues l
    left join teams t on t.league_id = l.id
    where l.user_id = v_owner
    group by l.id
  ) c
  where c.team_count not between 4 and 8;
  if v_bad_teams <> 0 then
    raise exception 'demo_data verification: % demo league(s) have fewer than 4 or more than 8 teams', v_bad_teams;
  end if;

  select length(name), length(season_name) into v_name_len, v_season_len
  from leagues
  where id = 'd0000000-0000-0000-0000-000000000001';
  if v_name_len <> 100 or v_season_len <> 100 then
    raise exception 'demo_data verification: league 1 name/season lengths are % / % (expected 100 / 100)', v_name_len, v_season_len;
  end if;
end;
$$;

commit;
