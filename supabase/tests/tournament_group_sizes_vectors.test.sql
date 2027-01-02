-- S157 hand-over (S146 vectors): the SQL tournament_group_sizes agrees with every case of test/contract/group_sizes_vectors.json.
-- The rows between the markers are generated from the JSON and kept equal to it by test/contract/group_sizes_sql_vectors_test.dart
-- (plain flutter test): a changed case fails that test until this block is regenerated. A refused case (an error name in the JSON) is a
-- null row: tournament_group_sizes returns null for it, or the team count is outside 4 to 64 (draw_groups checks that separately).
begin;
create extension if not exists pgtap with schema extensions;
select plan(3);

create temp table vectors (teams int, groups int, sizes int[]);
insert into vectors values
-- vectors:begin
  (15, 4, '{4,4,4,3}'),
  (15, 6, null),
  (17, 4, '{5,4,4,4}'),
  (64, 8, '{8,8,8,8,8,8,8,8}'),
  (65, 8, null),
  (3, 1, null),
  (20, 2, null),
  (15, 3, '{5,5,5}'),
  (15, 5, '{3,3,3,3,3}'),
  (15, 2, '{8,7}'),
  (9, 4, null),
  (9, 2, '{5,4}'),
  (9, 3, '{3,3,3}'),
  (9, 1, null),
  (4, 1, '{4}'),
  (8, 1, '{8}'),
  (4, 2, null),
  (64, 16, '{4,4,4,4,4,4,4,4,4,4,4,4,4,4,4,4}'),
  (64, 17, null),
  (48, 16, '{3,3,3,3,3,3,3,3,3,3,3,3,3,3,3,3}'),
  (48, 17, null),
  (15, 0, null),
  (0, 1, null),
  (65, 1, null)
-- vectors:end
;

select is((select count(*)::int from vectors), 24, 'all 24 vectors are loaded');
select is((select count(*)::int from vectors v
           where coalesce(case when v.teams between 4 and 64 then public.tournament_group_sizes(v.teams, v.groups) end, '{}'::int[])
                 is distinct from coalesce(v.sizes, '{}'::int[])), 0, 'tournament_group_sizes gives the expected sizes (or a refusal) for every vector');
select is((select count(*)::int from vectors v where v.sizes is not null and public.tournament_group_sizes(v.teams, v.groups) is not null), (select count(*)::int from vectors where sizes is not null),
  'every vector with sizes is accepted by the function itself');

select * from finish();
rollback;
