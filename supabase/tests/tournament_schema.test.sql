-- S150: tournament schema (migration 20261231100000): leagues.format and its lock, stage shape, group and
-- match consistency, draw log, team freeze, node source codes, cascade. Everything runs as postgres and rolls back.
-- Ids (prefix 15000000-0000-0000-0000-): user O ...000000000001; leagues ...00000000000X: a (groups_knockout),
-- b (knockout), c (league), e (STARTED league), f (league with a match), 10 (cascade), 20 (groups_knockout, drawn),
-- 21 (league), 22 (knockout, drawn), 23 (drawn, pending invitation); teams ...0000000X000N of league X (a, f, d = 10, e = 20 and 21);
-- teams ...0000000f1xxx belong to league 22 and ...0000000ab001 to league 23.
begin;
create extension if not exists pgtap with schema extensions;
select plan(134);

insert into auth.users (id, email) values ('15000000-0000-0000-0000-000000000001', 's150-owner@test.io');

insert into public.leagues (id, name, season_name, user_id, start_date, created_by, updated_by, status, format) values
  ('15000000-0000-0000-0000-00000000000a', 'G', '2026', '15000000-0000-0000-0000-000000000001', now() + interval '30 days', '15000000-0000-0000-0000-000000000001', '15000000-0000-0000-0000-000000000001', 'PLANNED', 'groups_knockout'),
  ('15000000-0000-0000-0000-00000000000b', 'K', '2026', '15000000-0000-0000-0000-000000000001', now() + interval '30 days', '15000000-0000-0000-0000-000000000001', '15000000-0000-0000-0000-000000000001', 'PLANNED', 'knockout'),
  ('15000000-0000-0000-0000-00000000000c', 'P', '2026', '15000000-0000-0000-0000-000000000001', now() + interval '30 days', '15000000-0000-0000-0000-000000000001', '15000000-0000-0000-0000-000000000001', 'PLANNED', default),
  ('15000000-0000-0000-0000-00000000000e', 'S', '2026', '15000000-0000-0000-0000-000000000001', now() - interval '30 days', '15000000-0000-0000-0000-000000000001', '15000000-0000-0000-0000-000000000001', 'STARTED', default),
  ('15000000-0000-0000-0000-00000000000f', 'M', '2026', '15000000-0000-0000-0000-000000000001', now() + interval '30 days', '15000000-0000-0000-0000-000000000001', '15000000-0000-0000-0000-000000000001', 'PLANNED', default),
  ('15000000-0000-0000-0000-000000000010', 'D', '2026', '15000000-0000-0000-0000-000000000001', now() + interval '30 days', '15000000-0000-0000-0000-000000000001', '15000000-0000-0000-0000-000000000001', 'PLANNED', 'groups_knockout');

insert into public.teams (id, league_id, name) values
  ('15000000-0000-0000-0000-0000000a0001', '15000000-0000-0000-0000-00000000000a', 'G1'),
  ('15000000-0000-0000-0000-0000000a0002', '15000000-0000-0000-0000-00000000000a', 'G2'),
  ('15000000-0000-0000-0000-0000000a0003', '15000000-0000-0000-0000-00000000000a', 'G3'),
  ('15000000-0000-0000-0000-0000000a0004', '15000000-0000-0000-0000-00000000000a', 'G4'),
  ('15000000-0000-0000-0000-0000000f0001', '15000000-0000-0000-0000-00000000000f', 'M1'),
  ('15000000-0000-0000-0000-0000000f0002', '15000000-0000-0000-0000-00000000000f', 'M2'),
  ('15000000-0000-0000-0000-0000000d0001', '15000000-0000-0000-0000-000000000010', 'D1'),
  ('15000000-0000-0000-0000-0000000d0002', '15000000-0000-0000-0000-000000000010', 'D2');

--
-- 1. defaults and format lock
--
select is((select format::text from public.leagues where id = '15000000-0000-0000-0000-00000000000c'), 'league',
  'a league created without a format is a league (existing leagues take the same default)');
select is((select count(*)::int from public.leagues where format is null), 0, 'format is never null');
select lives_ok($$update public.leagues set format = 'knockout' where id = '15000000-0000-0000-0000-00000000000c'$$,
  'format changes while PLANNED without a match');
select lives_ok($$update public.leagues set format = 'league' where id = '15000000-0000-0000-0000-00000000000c'$$,
  'and changes back');
select throws_ok($$update public.leagues set format = 'knockout' where id = '15000000-0000-0000-0000-00000000000e'$$,
  '42501', 'league_format_locked', 'format is locked in a STARTED league');

insert into public.matches (id, league_id, home_team_id, away_team_id, scheduled_at) values
  ('15000000-0000-0000-0000-0000000f00e1', '15000000-0000-0000-0000-00000000000f', '15000000-0000-0000-0000-0000000f0001', '15000000-0000-0000-0000-0000000f0002', now() + interval '2 days');
select throws_ok($$update public.leagues set format = 'knockout' where id = '15000000-0000-0000-0000-00000000000f'$$,
  '42501', 'league_format_locked', 'format is locked once the league has a match');
select throws_ok($$update public.leagues set format = 'knockout', status = 'STARTED' where id = '15000000-0000-0000-0000-00000000000c'$$,
  '42501', 'league_format_locked', 'a format change together with leaving PLANNED is refused');
select throws_ok($$update public.leagues set format = 'knockout', status = 'PLANNED' where id = '15000000-0000-0000-0000-00000000000e'$$,
  '42501', 'league_format_locked', 'a format change together with entering PLANNED is refused');
select lives_ok($$update public.leagues set name = 'M2' where id = '15000000-0000-0000-0000-00000000000f'$$,
  'other league columns are unaffected by the format guard');
select lives_ok($$update public.leagues set format = 'league' where id = '15000000-0000-0000-0000-00000000000f'$$,
  'setting the same format is not a change');

--
-- 2. stage shape
--
select throws_ok($$insert into public.league_stages (league_id, kind, position) values ('15000000-0000-0000-0000-00000000000c', 'groups', 1)$$,
  '23514', 'stage_shape_invalid', 'a groups stage is refused in a league');
select throws_ok($$insert into public.league_stages (league_id, kind, position) values ('15000000-0000-0000-0000-00000000000b', 'groups', 1)$$,
  '23514', 'stage_shape_invalid', 'a groups stage is refused in a knockout league');
select throws_ok($$insert into public.league_stages (league_id, kind, position) values ('15000000-0000-0000-0000-00000000000c', 'knockout', 1)$$,
  '23514', 'stage_shape_invalid', 'a league playoff is at position 2, not 1');
select throws_ok($$insert into public.league_stages (league_id, kind, position) values ('15000000-0000-0000-0000-00000000000b', 'knockout', 2)$$,
  '23514', 'stage_shape_invalid', 'the knockout stage of a knockout league is at position 1, not 2');
select throws_ok($$insert into public.league_stages (league_id, kind, position) values ('15000000-0000-0000-0000-00000000000a', 'groups', 2)$$,
  '23514', 'stage_shape_invalid', 'a groups stage is at position 1');
select throws_ok($$insert into public.league_stages (league_id, kind, position) values ('15000000-0000-0000-0000-00000000000a', 'knockout', 1)$$,
  '23514', 'stage_shape_invalid', 'the knockout stage of a groups_knockout league is at position 2');
select throws_ok($$insert into public.league_stages (league_id, kind, position) values ('15000000-0000-0000-0000-00000000000a', 'groups', 3)$$,
  '23514', 'stage_shape_invalid', 'a position outside 1 and 2 is refused by the stage shape trigger');
select lives_ok($$insert into public.league_stages (id, league_id, kind, position) values
  ('15000000-0000-0000-0000-0000000a5001', '15000000-0000-0000-0000-00000000000a', 'groups', 1),
  ('15000000-0000-0000-0000-0000000a5002', '15000000-0000-0000-0000-00000000000a', 'knockout', 2)$$,
  'groups at 1 and knockout at 2 in a groups_knockout league');
select lives_ok($$insert into public.league_stages (id, league_id, kind, position) values
  ('15000000-0000-0000-0000-0000000b5001', '15000000-0000-0000-0000-00000000000b', 'knockout', 1)$$,
  'knockout at 1 in a knockout league');
select lives_ok($$insert into public.league_stages (id, league_id, kind, position) values
  ('15000000-0000-0000-0000-0000000c5002', '15000000-0000-0000-0000-00000000000c', 'knockout', 2)$$,
  'a playoff at 2 in a league');
select throws_ok($$insert into public.league_stages (league_id, kind, position) values ('15000000-0000-0000-0000-00000000000a', 'groups', 1)$$,
  '23505', null, 'a second stage of the same kind and position is refused');
select throws_ok($$insert into public.league_stages (league_id, kind, position) values ('15000000-0000-0000-0000-00000000000b', 'knockout', 1)$$,
  '23505', null, 'a second knockout stage is refused');
select is((select courts || '/' || slot_minutes || '/' || stage_break_minutes || '/' || third_place_match || '/' || auto_generate
  from public.league_stages where id = '15000000-0000-0000-0000-0000000a5001'), '2/50/15/true/true', 'stage defaults');
select throws_ok($$update public.league_stages set position = 2 where id = '15000000-0000-0000-0000-0000000a5001'$$,
  '23514', 'stage_shape_invalid', 'moving a groups stage to position 2 is refused (the shape trigger fires on update)');
select throws_ok($$update public.league_stages set courts = 9 where id = '15000000-0000-0000-0000-0000000a5001'$$,
  '23514', null, 'courts above 8 are refused');
select throws_ok($$update public.league_stages set slot_minutes = 29 where id = '15000000-0000-0000-0000-0000000a5001'$$,
  '23514', null, 'slot_minutes below 30 is refused');
select throws_ok($$update public.league_stages set slot_minutes = 181 where id = '15000000-0000-0000-0000-0000000a5001'$$,
  '23514', null, 'slot_minutes above 180 is refused');
select throws_ok($$update public.league_stages set stage_break_minutes = 121 where id = '15000000-0000-0000-0000-0000000a5001'$$,
  '23514', null, 'stage_break_minutes above 120 is refused');
select throws_ok($$update public.league_stages set best_next_placed = 16 where id = '15000000-0000-0000-0000-0000000a5001'$$,
  '23514', null, 'best_next_placed above 15 is refused');
select throws_ok($$update public.league_stages set qualifiers_per_group = 0 where id = '15000000-0000-0000-0000-0000000a5001'$$,
  '23514', null, 'qualifiers_per_group below 1 is refused');
select throws_ok($$update public.league_stages set playoff_qualifiers = 17 where id = '15000000-0000-0000-0000-0000000a5001'$$,
  '23514', null, 'playoff_qualifiers above 16 is refused');
select throws_ok($$update public.league_stages set qualifiers_per_group = 8 where id = '15000000-0000-0000-0000-0000000a5001'$$,
  '23514', null, 'qualifiers_per_group above 7 is refused');
select throws_ok($$update public.league_stages set playoff_qualifiers = 1 where id = '15000000-0000-0000-0000-0000000a5001'$$,
  '23514', null, 'playoff_qualifiers below 2 is refused');

--
-- 3. groups, group teams, matches
--
insert into public.league_groups (id, stage_id, name, position) values
  ('15000000-0000-0000-0000-0000000a6001', '15000000-0000-0000-0000-0000000a5001', 'A', 1),
  ('15000000-0000-0000-0000-0000000a6002', '15000000-0000-0000-0000-0000000a5001', 'B', 2);
select throws_ok($$insert into public.league_groups (stage_id, name, position) values ('15000000-0000-0000-0000-0000000a5001', 'A', 3)$$,
  '23505', null, 'a group name is unique per stage');
select throws_ok($$insert into public.league_groups (stage_id, name, position) values ('15000000-0000-0000-0000-0000000a5001', 'Q', 3)$$,
  '23514', null, 'a group name outside A to P is refused');
select throws_ok($$insert into public.league_groups (stage_id, name, position) values ('15000000-0000-0000-0000-0000000a5001', 'AB', 3)$$,
  '23514', null, 'a two-letter group name is refused');
select lives_ok($$insert into public.league_groups (stage_id, name, position) values ('15000000-0000-0000-0000-0000000a5001', 'P', 16)$$,
  'group P is the last valid name');
select throws_ok($$insert into public.league_groups (stage_id, name, position) values ('15000000-0000-0000-0000-0000000a5001', 'C', 17)$$,
  '23514', null, 'position 17 is refused (at most 16 groups)');
select throws_ok($$insert into public.league_groups (stage_id, name, position) values ('15000000-0000-0000-0000-0000000a5001', 'C', 0)$$,
  '23514', null, 'position 0 is refused');
select lives_ok($$insert into public.league_groups (stage_id, name, position)
  select '15000000-0000-0000-0000-0000000a5001', chr(64 + n), n from generate_series(3, 15) n$$,
  'groups C to O fill the stage up to 16 groups');
select is((select count(*)::int from public.league_groups where stage_id = '15000000-0000-0000-0000-0000000a5001'), 16, 'the stage holds 16 groups');
select throws_ok($$insert into public.league_groups (stage_id, name, position) values ('15000000-0000-0000-0000-0000000a5001', 'Q', 16)$$,
  '23514', null, 'a 17th group is refused');

select lives_ok($$insert into public.league_group_teams (team_id, group_id) values
  ('15000000-0000-0000-0000-0000000a0001', '15000000-0000-0000-0000-0000000a6001'),
  ('15000000-0000-0000-0000-0000000a0002', '15000000-0000-0000-0000-0000000a6001'),
  ('15000000-0000-0000-0000-0000000a0003', '15000000-0000-0000-0000-0000000a6002')$$,
  'teams of the league join its groups');
select throws_ok($$insert into public.league_group_teams (team_id, group_id) values ('15000000-0000-0000-0000-0000000f0001', '15000000-0000-0000-0000-0000000a6002')$$,
  '23514', 'group_team_league_mismatch', 'a team of another league cannot join a group');
select throws_ok($$insert into public.league_group_teams (team_id, group_id) values ('15000000-0000-0000-0000-0000000a0001', '15000000-0000-0000-0000-0000000a6002')$$,
  '23505', null, 'a team is in one group only');
select throws_ok($$insert into public.league_group_teams (team_id, group_id, pot) values ('15000000-0000-0000-0000-0000000a0004', '15000000-0000-0000-0000-0000000a6002', 2)$$,
  '23514', null, 'pot other than 1 is refused');
select throws_ok($$update public.league_group_teams set manual_rank = 0 where team_id = '15000000-0000-0000-0000-0000000a0001'$$,
  '23514', null, 'manual_rank below 1 is refused');
select is((select cross_rank from public.league_group_teams where team_id = '15000000-0000-0000-0000-0000000a0001'), null, 'cross_rank is null by default');
select throws_ok($$update public.league_group_teams set cross_rank = 0 where team_id = '15000000-0000-0000-0000-0000000a0001'$$,
  '23514', null, 'cross_rank below 1 is refused');
select lives_ok($$update public.league_group_teams set cross_rank = 1, manual_rank = 2 where team_id = '15000000-0000-0000-0000-0000000a0001'$$,
  'cross_rank 1 is accepted and independent of manual_rank');

select lives_ok($$insert into public.matches (id, league_id, home_team_id, away_team_id, scheduled_at, stage_id, group_id, court) values
  ('15000000-0000-0000-0000-0000000a00e1', '15000000-0000-0000-0000-00000000000a', '15000000-0000-0000-0000-0000000a0001', '15000000-0000-0000-0000-0000000a0002', now() + interval '2 days',
   '15000000-0000-0000-0000-0000000a5001', '15000000-0000-0000-0000-0000000a6001', 1)$$,
  'a match of two teams of the group is valid');
select lives_ok($$insert into public.matches (league_id, home_team_id, away_team_id, scheduled_at) values
  ('15000000-0000-0000-0000-00000000000a', '15000000-0000-0000-0000-0000000a0003', '15000000-0000-0000-0000-0000000a0004', now() + interval '3 days')$$,
  'a match without stage stays valid');
select throws_ok($$insert into public.matches (league_id, home_team_id, away_team_id, scheduled_at, stage_id, group_id) values
  ('15000000-0000-0000-0000-00000000000a', '15000000-0000-0000-0000-0000000a0001', '15000000-0000-0000-0000-0000000a0003', now() + interval '2 days',
   '15000000-0000-0000-0000-0000000a5001', '15000000-0000-0000-0000-0000000a6001')$$,
  '23514', 'match_team_not_in_group', 'a team outside the group is refused');
select throws_ok($$insert into public.matches (league_id, home_team_id, away_team_id, scheduled_at, stage_id, group_id) values
  ('15000000-0000-0000-0000-00000000000f', '15000000-0000-0000-0000-0000000f0001', '15000000-0000-0000-0000-0000000f0002', now() + interval '2 days',
   '15000000-0000-0000-0000-0000000a5001', '15000000-0000-0000-0000-0000000a6001')$$,
  '23514', 'match_stage_invalid', 'a stage of another league is refused');
select throws_ok($$insert into public.matches (league_id, home_team_id, away_team_id, scheduled_at, stage_id, group_id) values
  ('15000000-0000-0000-0000-00000000000f', '15000000-0000-0000-0000-0000000f0001', '15000000-0000-0000-0000-0000000f0002', now() + interval '2 days',
   null, '15000000-0000-0000-0000-0000000a6001')$$,
  '23514', 'match_group_invalid', 'a group of another league (without stage) is refused');
select throws_ok($$insert into public.matches (league_id, home_team_id, away_team_id, scheduled_at, stage_id, group_id) values
  ('15000000-0000-0000-0000-00000000000a', '15000000-0000-0000-0000-0000000a0001', '15000000-0000-0000-0000-0000000a0002', now() + interval '2 days',
   '15000000-0000-0000-0000-0000000a5002', '15000000-0000-0000-0000-0000000a6001')$$,
  '23514', 'match_group_invalid', 'a group needs the groups stage as the match stage');
insert into public.teams (id, league_id, name) values
  ('15000000-0000-0000-0000-0000000a0009', '15000000-0000-0000-0000-00000000000a', 'G7'),
  ('15000000-0000-0000-0000-0000000a0010', '15000000-0000-0000-0000-00000000000a', 'G8');
insert into public.league_groups (id, stage_id, name, position) values ('15000000-0000-0000-0000-0000000a6003', '15000000-0000-0000-0000-0000000a5002', 'A', 1);
insert into public.league_group_teams (team_id, group_id) values
  ('15000000-0000-0000-0000-0000000a0009', '15000000-0000-0000-0000-0000000a6003'),
  ('15000000-0000-0000-0000-0000000a0010', '15000000-0000-0000-0000-0000000a6003');
select throws_ok($$insert into public.matches (league_id, home_team_id, away_team_id, scheduled_at, stage_id, group_id) values
  ('15000000-0000-0000-0000-00000000000a', '15000000-0000-0000-0000-0000000a0009', '15000000-0000-0000-0000-0000000a0010', now() + interval '2 days',
   '15000000-0000-0000-0000-0000000a5002', '15000000-0000-0000-0000-0000000a6003')$$,
  '23514', 'match_group_invalid', 'a group under a knockout stage is refused even when the group and teams fit');
select throws_ok($$insert into public.matches (league_id, home_team_id, away_team_id, scheduled_at, court) values
  ('15000000-0000-0000-0000-00000000000a', '15000000-0000-0000-0000-0000000a0003', '15000000-0000-0000-0000-0000000a0004', now() + interval '3 days', 9)$$,
  '23514', null, 'court above 8 is refused');
select throws_ok($$insert into public.matches (league_id, home_team_id, away_team_id, scheduled_at, court) values
  ('15000000-0000-0000-0000-00000000000a', '15000000-0000-0000-0000-0000000a0003', '15000000-0000-0000-0000-0000000a0004', now() + interval '3 days', 0)$$,
  '23514', null, 'court 0 is refused');
select throws_ok($$update public.matches set away_team_id = '15000000-0000-0000-0000-0000000a0003' where id = '15000000-0000-0000-0000-0000000a00e1'$$,
  '23514', 'match_team_not_in_group', 'changing a team of a group match to a team outside the group is refused');
select throws_ok($$update public.matches set group_id = '15000000-0000-0000-0000-0000000a6002' where id = '15000000-0000-0000-0000-0000000a00e1'$$,
  '23514', 'match_team_not_in_group', 'moving a group match to another group is refused');
select throws_ok($$update public.matches set stage_id = '15000000-0000-0000-0000-0000000a5002' where id = '15000000-0000-0000-0000-0000000a00e1'$$,
  '23514', 'match_group_invalid', 'moving a group match to the knockout stage while keeping the group is refused');
select lives_ok($$insert into public.matches (league_id, home_team_id, away_team_id, scheduled_at, stage_id) values
  ('15000000-0000-0000-0000-00000000000a', '15000000-0000-0000-0000-0000000a0003', '15000000-0000-0000-0000-0000000a0004', now() + interval '3 days',
   '15000000-0000-0000-0000-0000000a5002')$$,
  'a knockout match with a stage and no group is valid');
select throws_ok($$delete from public.league_stages where id = '15000000-0000-0000-0000-0000000a5001'$$,
  '23503', null, 'a stage used by a match cannot be deleted directly (restrict)');

--
-- 4. bracket nodes
--
select lives_ok($$insert into public.bracket_nodes (id, stage_id, round, position, home_source, away_source) values
  ('15000000-0000-0000-0000-0000000b7001', '15000000-0000-0000-0000-0000000b5001', 1, 1, 'seed:1', 'bye'),
  ('15000000-0000-0000-0000-0000000b7002', '15000000-0000-0000-0000-0000000b5001', 2, 1, 'winner:1:1', 'group:A:2'),
  ('15000000-0000-0000-0000-0000000b7003', '15000000-0000-0000-0000-0000000b5001', 2, 2, 'best:3:1', 'table:5')$$,
  'nodes with every source code form');
select lives_ok($$update public.bracket_nodes set next_node_id = '15000000-0000-0000-0000-0000000b7002', next_slot = 'home'
  where id = '15000000-0000-0000-0000-0000000b7001'$$, 'a node points to its next node');
select throws_ok($$insert into public.bracket_nodes (stage_id, round, position, home_source, away_source) values
  ('15000000-0000-0000-0000-0000000b5001', 1, 2, 'seed:x', 'bye')$$,
  '23514', null, 'a source code outside the grammar is refused');
select throws_ok($$insert into public.bracket_nodes (stage_id, round, position, home_source, away_source) values
  ('15000000-0000-0000-0000-0000000b5001', 1, 2, 'bye', 'seed:x')$$,
  '23514', null, 'the away source is checked too');
select lives_ok($$insert into public.bracket_nodes (stage_id, round, position, home_source, away_source) values
  ('15000000-0000-0000-0000-0000000b5001', 3, 1, 'loser:1:1', 'group:P:9'),
  ('15000000-0000-0000-0000-0000000b5001', 3, 2, 'seed:10', 'table:12')$$,
  'a loser code, the last group letter and multi-digit seeds and tables are valid');
select throws_ok(format($$insert into public.bracket_nodes (stage_id, round, position, home_source, away_source) values
  ('15000000-0000-0000-0000-0000000b5001', 4, 1, %L, 'bye')$$, c.code),
  '23514', null, 'the source code ' || quote_literal(c.code) || ' is refused')
from (values ('group:Z:1'), ('group:A:10'), ('xbye'), ('bye '), ('seed:1bye'), ('seed:0'), ('seed:01'), ('table:0'), ('best:3:0'),
             ('loser:0:1'), ('winner:1:01'), ('seed:' || chr(1633)), ('seed:' || chr(65297))) as c(code);
select throws_ok($$insert into public.bracket_nodes (stage_id, round, position, home_source, away_source) values
  ('15000000-0000-0000-0000-0000000b5001', 0, 1, 'seed:1', 'bye')$$,
  '23514', null, 'round 0 is refused');
select throws_ok($$insert into public.bracket_nodes (stage_id, round, position, kind, home_source, away_source) values
  ('15000000-0000-0000-0000-0000000b5001', 4, 1, 'x', 'seed:1', 'bye')$$,
  '23514', null, 'a node kind other than main and third_place is refused');
select throws_ok($$insert into public.bracket_nodes (stage_id, round, position, home_source, away_source) values
  ('15000000-0000-0000-0000-0000000b5001', 1, 1, 'seed:2', 'seed:3')$$,
  '23505', null, 'a node position is unique per stage, kind and round');
select throws_ok($$insert into public.bracket_nodes (stage_id, round, position, home_source, away_source) values
  ('15000000-0000-0000-0000-0000000a5001', 1, 1, 'seed:1', 'seed:2')$$,
  '23514', 'bracket_node_stage_invalid', 'a node of a groups stage is refused');
select throws_ok($$update public.bracket_nodes set stage_id = '15000000-0000-0000-0000-0000000a5001' where id = '15000000-0000-0000-0000-0000000b7003'$$,
  '23514', 'bracket_node_stage_invalid', 'moving a node to a groups stage is refused');

--
-- 5. draw log: append-only
--
insert into public.league_draws (id, stage_id, number, kind, options, result) values
  ('15000000-0000-0000-0000-0000000a8001', '15000000-0000-0000-0000-0000000a5001', 1, 'groups', '{"groups":2}', '{"A":[]}');
select throws_ok($$update public.league_draws set result = '{}' where id = '15000000-0000-0000-0000-0000000a8001'$$,
  '42501', 'league_draws_append_only', 'a draw result cannot be edited');
select throws_ok($$update public.league_draws set reset_at = now(), result = '{}' where id = '15000000-0000-0000-0000-0000000a8001'$$,
  '42501', 'league_draws_append_only', 'a reset cannot rewrite the draw result');
select throws_ok($$update public.league_draws set reset_at = now(), number = 2 where id = '15000000-0000-0000-0000-0000000a8001'$$,
  '42501', 'league_draws_append_only', 'a reset cannot renumber the draw');
select throws_ok($$update public.league_draws set reset_reason = 'x' where id = '15000000-0000-0000-0000-0000000a8001'$$,
  '42501', 'league_draws_append_only', 'a reason without reset_at is refused');
select throws_ok($$insert into public.league_draws (stage_id, number, kind, options, result) values ('15000000-0000-0000-0000-0000000a5001', 2, 'x', '{}', '{}')$$,
  '23514', null, 'a draw kind other than groups and seeding is refused');
select lives_ok($$update public.league_draws set reset_at = now(), reset_reason = 'redo' where id = '15000000-0000-0000-0000-0000000a8001'$$,
  'the reset columns can be set once');
select throws_ok($$update public.league_draws set reset_reason = 'again' where id = '15000000-0000-0000-0000-0000000a8001'$$,
  '42501', 'league_draws_append_only', 'a reset cannot be set twice');
select throws_ok($$delete from public.league_draws where id = '15000000-0000-0000-0000-0000000a8001'$$,
  '42501', 'league_draws_append_only', 'a draw row cannot be deleted directly');

--
-- 6. team freeze after the draw
--
select lives_ok($$insert into public.teams (id, league_id, name) values ('15000000-0000-0000-0000-0000000a0005', '15000000-0000-0000-0000-00000000000a', 'G5')$$,
  'a team can still be added before the draw');
update public.league_stages set drawn_at = now() where id = '15000000-0000-0000-0000-0000000a5001';
select throws_ok($$insert into public.teams (league_id, name) values ('15000000-0000-0000-0000-00000000000a', 'G8')$$,
  '42501', 'tournament_teams_frozen', 'adding a team after the draw is refused');
select throws_ok($$delete from public.teams where id = '15000000-0000-0000-0000-0000000a0005'$$,
  '42501', 'tournament_teams_frozen', 'deleting a team after the draw is refused');
select throws_ok($$update public.teams set league_id = '15000000-0000-0000-0000-00000000000f' where id = '15000000-0000-0000-0000-0000000a0005'$$,
  '42501', 'team_league_immutable', 'moving a team out of a drawn league is refused (by teams_guard_league_planned: the freeze needs no update branch)');
select lives_ok($$update public.teams set name = 'G5b' where id = '15000000-0000-0000-0000-0000000a0005'$$,
  'renaming a team stays possible (not a roster change)');
select lives_ok($$insert into public.teams (league_id, name) values ('15000000-0000-0000-0000-00000000000f', 'M3')$$,
  'the freeze is per league');
-- only the first stage counts: a drawn playoff (position 2) of a league does not freeze its teams
update public.league_stages set drawn_at = now() where id = '15000000-0000-0000-0000-0000000c5002';
select lives_ok($$insert into public.teams (league_id, name) values ('15000000-0000-0000-0000-00000000000c', 'P1')$$,
  'a drawn playoff (position 2) does not freeze the teams of a league');

--
-- 7. cascade: deleting a league removes stages, groups, group teams, nodes and draws (also after the draw)
--
insert into public.league_stages (id, league_id, kind, position, drawn_at) values
  ('15000000-0000-0000-0000-0000000d5001', '15000000-0000-0000-0000-000000000010', 'groups', 1, now()),
  ('15000000-0000-0000-0000-0000000d5002', '15000000-0000-0000-0000-000000000010', 'knockout', 2, null);
insert into public.league_groups (id, stage_id, name, position) values ('15000000-0000-0000-0000-0000000d6001', '15000000-0000-0000-0000-0000000d5001', 'A', 1);
insert into public.league_group_teams (team_id, group_id) values ('15000000-0000-0000-0000-0000000d0001', '15000000-0000-0000-0000-0000000d6001');
select throws_ok($$update public.league_group_teams set group_id = '15000000-0000-0000-0000-0000000a6002' where team_id = '15000000-0000-0000-0000-0000000d0001'$$,
  '23514', 'group_team_league_mismatch', 'moving a group team to a group of another league is refused');
insert into public.bracket_nodes (stage_id, round, position, home_source, away_source) values ('15000000-0000-0000-0000-0000000d5002', 1, 1, 'seed:1', 'seed:2');
insert into public.league_draws (stage_id, number, kind, options, result) values ('15000000-0000-0000-0000-0000000d5001', 1, 'groups', '{}', '{}');
insert into public.matches (league_id, home_team_id, away_team_id, scheduled_at, stage_id, group_id)
  values ('15000000-0000-0000-0000-000000000010', '15000000-0000-0000-0000-0000000d0001', '15000000-0000-0000-0000-0000000d0002', now() + interval '2 days', '15000000-0000-0000-0000-0000000d5002', null);
select throws_ok($$delete from public.league_stages where id = '15000000-0000-0000-0000-0000000d5001'$$,
  '42501', 'league_stage_has_draws', 'a stage with draw rows cannot be deleted while its league exists (the draw log is kept)');
select is((select count(*)::int from public.league_draws where stage_id = '15000000-0000-0000-0000-0000000d5001'), 1, 'the draw row is still there');
select lives_ok($$delete from public.leagues where id = '15000000-0000-0000-0000-000000000010'$$, 'a drawn league with matches can be deleted');
select is((select count(*)::int from public.league_stages where league_id = '15000000-0000-0000-0000-000000000010'), 0, 'stages are gone');
select is((select count(*)::int from public.league_groups where id = '15000000-0000-0000-0000-0000000d6001'), 0, 'groups are gone');
select is((select count(*)::int from public.league_group_teams where team_id = '15000000-0000-0000-0000-0000000d0001'), 0, 'group teams are gone');
select is((select count(*)::int from public.bracket_nodes where stage_id = '15000000-0000-0000-0000-0000000d5002')
  + (select count(*)::int from public.league_draws where stage_id = '15000000-0000-0000-0000-0000000d5001'), 0, 'nodes and draws are gone with the league');

--
-- 8. format lock with stages; strict team freeze (D4: no exemption, S151 draws only a clean list); the start
--    cron and the S140 cleanup with a drawn tournament; revoke_team_link_request after the draw
--
insert into public.leagues (id, name, season_name, user_id, start_date, created_by, updated_by, status, format) values
  ('15000000-0000-0000-0000-000000000020', 'T', '2026', '15000000-0000-0000-0000-000000000001', current_date + 1, '15000000-0000-0000-0000-000000000001', '15000000-0000-0000-0000-000000000001', 'PLANNED', 'groups_knockout'),
  ('15000000-0000-0000-0000-000000000021', 'L', '2026', '15000000-0000-0000-0000-000000000001', current_date + 1, '15000000-0000-0000-0000-000000000001', '15000000-0000-0000-0000-000000000001', 'PLANNED', 'league');
insert into public.teams (id, league_id, name, added_for_link, link_declined_at) values
  ('15000000-0000-0000-0000-0000000e0001', '15000000-0000-0000-0000-000000000020', 'T1', false, null),
  ('15000000-0000-0000-0000-0000000e0002', '15000000-0000-0000-0000-000000000020', 'T2', false, null),
  ('15000000-0000-0000-0000-0000000e0003', '15000000-0000-0000-0000-000000000020', 'T3', false, null),
  ('15000000-0000-0000-0000-0000000e0004', '15000000-0000-0000-0000-000000000020', 'T4', false, null),
  ('15000000-0000-0000-0000-0000000e0005', '15000000-0000-0000-0000-000000000020', 'Declined', true, now()),
  ('15000000-0000-0000-0000-0000000e0006', '15000000-0000-0000-0000-000000000020', 'DeclinedInGroup', true, now()),
  ('15000000-0000-0000-0000-0000000e1001', '15000000-0000-0000-0000-000000000021', 'L1', false, null),
  ('15000000-0000-0000-0000-0000000e1002', '15000000-0000-0000-0000-000000000021', 'L2', false, null),
  ('15000000-0000-0000-0000-0000000e1003', '15000000-0000-0000-0000-000000000021', 'L3', false, null),
  ('15000000-0000-0000-0000-0000000e1004', '15000000-0000-0000-0000-000000000021', 'L4', false, null);
insert into public.league_stages (id, league_id, kind, position, drawn_at) values
  ('15000000-0000-0000-0000-0000000e5001', '15000000-0000-0000-0000-000000000020', 'groups', 1, now()),
  ('15000000-0000-0000-0000-0000000e5002', '15000000-0000-0000-0000-000000000020', 'knockout', 2, null);
insert into public.league_groups (id, stage_id, name, position) values ('15000000-0000-0000-0000-0000000e6001', '15000000-0000-0000-0000-0000000e5001', 'A', 1);
insert into public.league_group_teams (team_id, group_id) values
  ('15000000-0000-0000-0000-0000000e0001', '15000000-0000-0000-0000-0000000e6001'),
  ('15000000-0000-0000-0000-0000000e0006', '15000000-0000-0000-0000-0000000e6001');
insert into public.matches (id, league_id, home_team_id, away_team_id, scheduled_at, stage_id) values
  ('15000000-0000-0000-0000-0000000e00e1', '15000000-0000-0000-0000-000000000020', '15000000-0000-0000-0000-0000000e0001', '15000000-0000-0000-0000-0000000e0002', now() + interval '2 days', '15000000-0000-0000-0000-0000000e5001'),
  ('15000000-0000-0000-0000-0000000e00e2', '15000000-0000-0000-0000-000000000021', '15000000-0000-0000-0000-0000000e1001', '15000000-0000-0000-0000-0000000e1002', now() + interval '2 days', null);

select throws_ok($$update public.leagues set format = 'league' where id = '15000000-0000-0000-0000-000000000020'$$,
  '42501', 'league_format_locked', 'format is locked while the league has a stage and a match');
select throws_ok($$update public.leagues set format = 'league' where id = '15000000-0000-0000-0000-00000000000b'$$,
  '42501', 'league_format_locked', 'a stage alone (no match) locks the format');

select is((select format::text from public.leagues where id = '15000000-0000-0000-0000-000000000020'), 'groups_knockout', 'the format did not change');
set local role authenticated;
set local request.jwt.claims = '{"sub":"15000000-0000-0000-0000-000000000001","role":"authenticated"}';
select throws_ok($$update public.leagues set format = 'league' where id = '15000000-0000-0000-0000-000000000020'$$,
  '42501', null, 'the owner cannot change the format of a league with stages through the API either');
select throws_ok($$delete from public.teams where id = '15000000-0000-0000-0000-0000000e0003'$$,
  '42501', 'tournament_teams_frozen', 'the owner cannot delete a team after the draw');
select throws_ok($$delete from public.teams where id = '15000000-0000-0000-0000-0000000e0005'$$,
  '42501', 'tournament_teams_frozen', 'the owner cannot delete a declined entry after the draw either (no exemption)');
reset role;

select throws_ok($$delete from public.teams where id = '15000000-0000-0000-0000-0000000e0003'$$,
  '42501', 'tournament_teams_frozen', 'a regular team cannot be deleted after the draw (any role)');
select throws_ok($$delete from public.teams where id = '15000000-0000-0000-0000-0000000e0005'$$,
  '42501', 'tournament_teams_frozen', 'a declined entry in no group cannot be deleted directly after the draw');
select throws_ok($$delete from public.teams where id = '15000000-0000-0000-0000-0000000e0006'$$,
  '42501', 'tournament_teams_frozen', 'a declined entry inside a group cannot be deleted directly');
select throws_ok($$insert into public.teams (league_id, name, added_for_link, link_declined_at) values ('15000000-0000-0000-0000-000000000020', 'late', true, now())$$,
  '42501', 'tournament_teams_frozen', 'adding any team after the draw is refused');

-- the start cron is not blocked by the freeze: the S140 cleanup (unchanged) deletes the declined entries nested in
-- the status trigger. S151 never draws with a declined entry, so in practice there is none; this proves the cron path.
update public.leagues set start_date = current_date where id in ('15000000-0000-0000-0000-000000000020', '15000000-0000-0000-0000-000000000021');
select lives_ok($$select public.transition_planned_leagues_to_started()$$,
  'the start cron runs with a drawn tournament and declined entries');
select is((select status::text from public.leagues where id = '15000000-0000-0000-0000-000000000021'), 'STARTED', 'the unrelated league was started');
select is((select status::text from public.leagues where id = '15000000-0000-0000-0000-000000000020'), 'STARTED', 'the drawn tournament was started');
select is((select count(*)::int from public.teams where id in ('15000000-0000-0000-0000-0000000e0005', '15000000-0000-0000-0000-0000000e0006')), 0,
  'the declined entries were cleaned up by the unchanged S140 cleanup');
select is((select count(*)::int from public.league_group_teams where team_id = '15000000-0000-0000-0000-0000000e0006'), 0, 'and left the group');
select is((select count(*)::int from public.teams where id = '15000000-0000-0000-0000-0000000e0003'), 1, 'regular teams are untouched');

-- knockout tournament: a declined entry seeded on a bracket node is cleaned up by the cron as well; the node is cleared
insert into public.leagues (id, name, season_name, user_id, start_date, created_by, updated_by, status, format) values
  ('15000000-0000-0000-0000-000000000022', 'KT', '2026', '15000000-0000-0000-0000-000000000001', current_date + 1, '15000000-0000-0000-0000-000000000001', '15000000-0000-0000-0000-000000000001', 'PLANNED', 'knockout');
insert into public.teams (id, league_id, name, added_for_link, link_declined_at) values
  ('15000000-0000-0000-0000-0000000f1001', '15000000-0000-0000-0000-000000000022', 'K1', false, null),
  ('15000000-0000-0000-0000-0000000f1002', '15000000-0000-0000-0000-000000000022', 'K2', false, null),
  ('15000000-0000-0000-0000-0000000f1005', '15000000-0000-0000-0000-000000000022', 'K3', false, null),
  ('15000000-0000-0000-0000-0000000f1006', '15000000-0000-0000-0000-000000000022', 'K4', false, null),
  ('15000000-0000-0000-0000-0000000f1003', '15000000-0000-0000-0000-000000000022', 'KDeclinedSeeded', true, now());
insert into public.league_stages (id, league_id, kind, position, drawn_at) values
  ('15000000-0000-0000-0000-0000000f5001', '15000000-0000-0000-0000-000000000022', 'knockout', 1, now());
insert into public.bracket_nodes (id, stage_id, round, position, home_source, away_source, home_team_id, away_team_id) values
  ('15000000-0000-0000-0000-0000000f7001', '15000000-0000-0000-0000-0000000f5001', 1, 1, 'seed:1', 'seed:2', '15000000-0000-0000-0000-0000000f1003', '15000000-0000-0000-0000-0000000f1005');
insert into public.matches (league_id, home_team_id, away_team_id, scheduled_at, stage_id) values
  ('15000000-0000-0000-0000-000000000022', '15000000-0000-0000-0000-0000000f1001', '15000000-0000-0000-0000-0000000f1002', now() + interval '2 days', '15000000-0000-0000-0000-0000000f5001');
update public.leagues set start_date = current_date where id = '15000000-0000-0000-0000-000000000022';
select lives_ok($$select public.transition_planned_leagues_to_started()$$, 'the start cron runs with a drawn knockout tournament');
select is((select status::text from public.leagues where id = '15000000-0000-0000-0000-000000000022'), 'STARTED', 'the drawn knockout tournament was started');
select is((select count(*)::int from public.teams where id = '15000000-0000-0000-0000-0000000f1003'), 0, 'the seeded declined entry was cleaned up');
select is((select home_team_id from public.bracket_nodes where id = '15000000-0000-0000-0000-0000000f7001'), null, 'the node lost its team (set null)');
select is((select away_team_id from public.bracket_nodes where id = '15000000-0000-0000-0000-0000000f7001'), '15000000-0000-0000-0000-0000000f1005'::uuid, 'and keeps the other team');

-- F1 (D4): the owner's revoke_team_link_request after the draw. A drawn league has no pending entry once S151 refuses to
-- draw with one; if one exists anyway (S150 alone), the delete of its entry raises tournament_teams_frozen and the whole
-- revoke rolls back (the request stays pending). This row pins that behaviour.
insert into public.leagues (id, name, season_name, user_id, start_date, created_by, updated_by, status, format) values
  ('15000000-0000-0000-0000-000000000023', 'R', '2026', '15000000-0000-0000-0000-000000000001', current_date + 30, '15000000-0000-0000-0000-000000000001', '15000000-0000-0000-0000-000000000001', 'PLANNED', 'groups_knockout');
insert into public.team_profiles (id, name, city, is_public, declaration_version, created_by) values
  ('15000000-0000-0000-0000-0000000ac001', 'S150 club', null, false, 'team-declaration-2027-01', '15000000-0000-0000-0000-000000000001');
insert into public.teams (id, league_id, name, added_for_link) values
  ('15000000-0000-0000-0000-0000000ab001', '15000000-0000-0000-0000-000000000023', 'Pending entry', true);
insert into public.team_link_requests (id, team_id, team_profile_id, requested_by) values
  ('15000000-0000-0000-0000-0000000ad001', '15000000-0000-0000-0000-0000000ab001', '15000000-0000-0000-0000-0000000ac001', '15000000-0000-0000-0000-000000000001');
insert into public.league_stages (league_id, kind, position, drawn_at) values ('15000000-0000-0000-0000-000000000023', 'groups', 1, now());
set local role authenticated;
set local request.jwt.claims = '{"sub":"15000000-0000-0000-0000-000000000001","role":"authenticated"}';
select throws_ok($$select * from public.revoke_team_link_request('15000000-0000-0000-0000-0000000ad001')$$,
  '42501', 'tournament_teams_frozen', 'revoking a pending invitation of an added entry after the draw is refused (S151 draws only a clean list)');
reset role;
select is((select status from public.team_link_requests where id = '15000000-0000-0000-0000-0000000ad001'), 'pending', 'the refused revoke left the request pending');
select is((select count(*)::int from public.teams where id = '15000000-0000-0000-0000-0000000ab001'), 1, 'and the entry is still there');

select * from finish();
rollback;
