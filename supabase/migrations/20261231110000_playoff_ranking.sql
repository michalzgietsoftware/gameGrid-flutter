-- migration: 20261231110000_playoff_ranking.sql
-- spec: specification/2026-12-29_1152-playoff-auto-generation-in-db.md (S157), design record S145 section 8, ranking S147, bracket S148
--
-- The read side of the playoff automation: the regular season table in the S147 order, written again in SQL and kept equal to
-- the Dart domain (lib/domain/tournament/group_ranking.dart, qualification.dart, bracket_builder.dart) by the shared vectors
-- test/contract/playoff_ranking_vectors.json. The write side (bracket, trigger, RPCs) is in 20261231110100. Additive only.
--   1. user_notifications: in-app notifications written by the database (first kind: playoff_tie), RLS own rows only
--   2. email_outbox.template accepts playoff_tie
--   3. league_standings: a league (format league) counts only its regular season (matches without a stage)
--   4. ranking helpers (internal, no API execute): counted results, totals, split by the total keys, head-to-head, table
--   5. tournament_playoff_nodes: the S148 single-table bracket as the generate_bracket node list
--   6. playoff_ranking(league): the table for the owner and admins (the tie dialog of S156)

--
-- 1. notifications
--
create table public.user_notifications (
  id uuid primary key default gen_random_uuid(),
  user_id uuid not null references auth.users (id) on delete cascade,
  league_id uuid not null references public.leagues (id) on delete cascade,
  kind text not null check (kind in ('playoff_tie')),
  created_at timestamptz not null default now(),
  read_at timestamptz null
);
comment on table public.user_notifications is 'S157: in-app notifications written by the database (operator decision 2026-12-31, overrules the S141 derived-read non-goal for this slice). First kind: playoff_tie (the regular season ended on a tie that blocks the playoff, for each owner and admin). A user reads only their own rows; no client write (rows come from the S157 trigger). The text is an l10n key of the app (notificationPlayoffTie).';
create index idx_user_notifications_user_id on public.user_notifications (user_id, created_at desc);
create index idx_user_notifications_league_id on public.user_notifications (league_id);

alter table public.user_notifications enable row level security;
create policy user_notifications_select on public.user_notifications for select to authenticated
  using (user_id = (select auth.uid()));
-- the default privileges would grant the API roles every right on a new table: select for authenticated only (S89, S120)
revoke all on public.user_notifications from anon, authenticated;
grant select on public.user_notifications to authenticated;

--
-- 2. the outbox template list
--
alter table public.email_outbox drop constraint email_outbox_template_check;
alter table public.email_outbox add constraint email_outbox_template_check check (template in (
  'league_invitation',
  'referee_assignment_requested',
  'referee_assignment_cancelled',
  'referee_assignment_declined',
  'team_link_requested',
  'result_awaiting_approval',
  'playoff_tie'
));

--
-- 3. standings of a league: the regular season only (S145 section 8: the Table tab shows the regular season, a playoff does
--    not change it). The S158 points and the FINISHED rule stay. A tournament (format not league) keeps counting every match
--    (its standings come from the domain, S147). teams_select follows leagues_select, so the join does not change visibility.
--
create or replace view league_standings with (security_invoker = true) as
select
  t.league_id,
  t.id as team_id,
  count(m.id) filter (where m.status = 'FINISHED') as matches_played,
  sum(case when m.status = 'FINISHED' and m.home_team_id = t.id and m.home_score > m.away_score then 1
           when m.status = 'FINISHED' and m.away_team_id = t.id and m.away_score > m.home_score then 1
           else 0 end) as wins,
  sum(case when m.status = 'FINISHED'
           and ((m.home_team_id = t.id and m.home_score < m.away_score)
             or (m.away_team_id = t.id and m.away_score < m.home_score)) then 1
           else 0 end) as losses,
  sum(case when m.status <> 'FINISHED' then 0
           when m.home_team_id = t.id then
             case m.home_score
               when 3 then case when m.away_score in (0,1) then 3 when m.away_score = 2 then 2 end
               when 2 then case when m.away_score = 3 then 1 when m.away_score = 0 then 3 when m.away_score = 1 then 2 end
               when 1 then case when m.away_score = 2 then 1 end
             end
           when m.away_team_id = t.id then
             case m.away_score
               when 3 then case when m.home_score in (0,1) then 3 when m.home_score = 2 then 2 end
               when 2 then case when m.home_score = 3 then 1 when m.home_score = 0 then 3 when m.home_score = 1 then 2 end
               when 1 then case when m.home_score = 2 then 1 end
             end end) as points,
  sum(case when m.home_team_id = t.id then m.home_score when m.away_team_id = t.id then m.away_score end) as sets_won,
  sum(case when m.home_team_id = t.id then m.away_score when m.away_team_id = t.id then m.home_score end) as sets_lost
from teams t
join leagues l on l.id = t.league_id
left join matches m on (m.home_team_id = t.id or m.away_team_id = t.id)
                    and (m.stage_id is null or l.format <> 'league')
group by t.league_id, t.id;
comment on view league_standings is 'provides aggregated standings for each team in a league (volleyball points: best of 5: 3-0/3-1 = 3, 3-2 = 2, 2-3 = 1; best of 3 (S158): 2-0 = 3, 2-1 = 2, 1-2 = 1). S157: a league of the league format counts only matches without a stage (the regular season, not its playoff); a tournament counts every match. Runs with the caller''s RLS.';

--
-- 4. ranking helpers (internal)
--

-- standings points of one side of a final score (S147 / S158 table): best of 5 (winner has 3 sets) 3 for 3:0 and 3:1, 2 for 3:2,
-- 1 for 2:3, else 0; best of 3 (winner has 2 sets) 3 for 2:0, 2 for 2:1, 1 for 1:2, else 0
create function public.tournament_match_points(p_for integer, p_against integer)
returns integer
language sql
immutable
set search_path = ''
as $$
  select case
    when p_for > p_against then
      case when p_for = 3 then (case when p_against <= 1 then 3 else 2 end)
           else (case when p_against = 0 then 3 else 2 end) end
    else
      case when p_against = 3 then (case when p_for = 2 then 1 else 0 end)
           else (case when p_for = 1 then 1 else 0 end) end
  end;
$$;
comment on function public.tournament_match_points(integer, integer) is 'S157: standings points of one side of a legal final score (same table as league_standings and the Dart matchPoints, plus best of 3). Internal.';
revoke execute on function public.tournament_match_points(integer, integer) from public, anon, authenticated;

-- the regular season results that count: FINISHED matches without a stage and a legal final score (S147: the winner has 3 sets
-- and the loser 0 to 2; S158 best of 3: the winner has 2 sets and the loser 0 or 1), with the small points of the set scores
create function public.playoff_counted_results(p_league_id uuid)
returns table (
  home_team_id uuid, away_team_id uuid, home_sets integer, away_sets integer,
  home_small integer, away_small integer, has_sets boolean, home_points integer, away_points integer
)
language sql
stable
security definer
set search_path = ''
as $$
  select m.home_team_id, m.away_team_id, m.home_score::integer, m.away_score::integer,
         coalesce(s.h, 0)::integer, coalesce(s.a, 0)::integer, coalesce(s.n, 0) > 0,
         public.tournament_match_points(m.home_score::integer, m.away_score::integer),
         public.tournament_match_points(m.away_score::integer, m.home_score::integer)
  from public.matches m
  left join lateral (
    select sum((e ->> 'home')::integer) as h, sum((e ->> 'away')::integer) as a, count(*) as n
    from jsonb_array_elements(case when jsonb_typeof(m.set_scores -> 'sets') = 'array' then m.set_scores -> 'sets' else '[]'::jsonb end) e
  ) s on true
  where m.league_id = p_league_id and m.stage_id is null and m.status = 'FINISHED'
    and m.home_score is not null and m.away_score is not null
    and ((greatest(m.home_score, m.away_score) = 3 and least(m.home_score, m.away_score) between 0 and 2)
         or (greatest(m.home_score, m.away_score) = 2 and least(m.home_score, m.away_score) between 0 and 1));
$$;
comment on function public.playoff_counted_results(uuid) is 'S157: the counted results of the regular season of a league (FINISHED, no stage, legal final score), with small points. Internal. Security definer, search_path empty.';
revoke execute on function public.playoff_counted_results(uuid) from public, anon, authenticated;

-- totals of the teams over the counted results (all of them, or only the matches between the given teams for a mini table)
create function public.playoff_totals(p_league_id uuid, p_teams uuid[], p_mutual boolean)
returns table (
  team_id uuid, points integer, wins integer, losses integer, sets_won integer, sets_lost integer,
  small_for integer, small_against integer, all_sets boolean, set_ratio float8, small_ratio float8
)
language sql
stable
security definer
set search_path = ''
as $$
  with r as (
    select * from public.playoff_counted_results(p_league_id) c
    where not p_mutual or (c.home_team_id = any (p_teams) and c.away_team_id = any (p_teams))
  ),
  sides as (
    select home_team_id as t, home_sets as sf, away_sets as sa, home_small as pf, away_small as pa, has_sets, home_points as pts from r
    union all
    select away_team_id, away_sets, home_sets, away_small, home_small, has_sets, away_points from r
  ),
  agg as (
    select u.t as team_id,
           coalesce(sum(s.pts), 0)::integer as points,
           (count(*) filter (where s.sf > s.sa))::integer as wins,
           (count(*) filter (where s.sf < s.sa))::integer as losses,
           coalesce(sum(s.sf), 0)::integer as sets_won,
           coalesce(sum(s.sa), 0)::integer as sets_lost,
           coalesce(sum(s.pf), 0)::integer as small_for,
           coalesce(sum(s.pa), 0)::integer as small_against,
           coalesce(bool_and(s.has_sets), true) as all_sets
    from unnest(p_teams) as u(t)
    left join sides s on s.t = u.t
    group by u.t
  )
  select a.team_id, a.points, a.wins, a.losses, a.sets_won, a.sets_lost, a.small_for, a.small_against, a.all_sets,
         case when a.sets_lost = 0 then (case when a.sets_won > 0 then 'Infinity'::float8 else 0::float8 end)
              else a.sets_won::float8 / a.sets_lost end,
         case when a.small_against = 0 then (case when a.small_for > 0 then 'Infinity'::float8 else 0::float8 end)
              else a.small_for::float8 / a.small_against end
  from agg a;
$$;
comment on function public.playoff_totals(uuid, uuid[], boolean) is 'S157: totals of the teams over the counted results (points, wins, losses, sets, small points, whether every counted match has set scores, set and small-point ratios as in StandingRow); p_mutual keeps only matches between the given teams (the head-to-head mini table). Internal. Security definer, search_path empty.';
revoke execute on function public.playoff_totals(uuid, uuid[], boolean) from public, anon, authenticated;

-- splits the teams into ordered classes by the total keys (S147 splitByTotals): points, wins, set ratio (all descending), then the
-- small-point ratio inside a class whose teams all have set scores in every counted match. Equal teams share a class.
create function public.playoff_split(p_league_id uuid, p_teams uuid[], p_mutual boolean)
returns table (team_id uuid, cls integer, sz integer)
language sql
stable
security definer
set search_path = ''
as $$
  with t as (select * from public.playoff_totals(p_league_id, p_teams, p_mutual)),
  a as (
    select t.*, dense_rank() over (order by t.points desc, t.wins desc, t.set_ratio desc) as c1 from t
  ),
  b as (
    select a.*, count(*) over (partition by a.c1) as n1, bool_and(a.all_sets) over (partition by a.c1) as all1 from a
  ),
  c as (
    select b.*, case when b.n1 > 1 and b.all1 then dense_rank() over (partition by b.c1 order by b.small_ratio desc) else 1 end as c2 from b
  )
  select c.team_id,
         (dense_rank() over (order by c.c1, c.c2))::integer,
         (count(*) over (partition by c.c1, c.c2))::integer
  from c;
$$;
comment on function public.playoff_split(uuid, uuid[], boolean) is 'S157: the S147 splitByTotals in SQL: ordered classes of equal teams. Internal. Security definer, search_path empty.';
revoke execute on function public.playoff_split(uuid, uuid[], boolean) from public, anon, authenticated;

-- resolves a class that is tied on the total keys (S147 _headToHead): the mini table of its mutual matches; a sub-class smaller
-- than the class is resolved again among its own teams; a tie the mini table cannot split goes to the owner's order
-- (p_manual, best first; used only when every team of the tie is in the list). Returns an ordering key per team (equal = tied).
create function public.playoff_h2h(p_league_id uuid, p_teams uuid[], p_manual uuid[])
returns table (team_id uuid, tier integer)
language plpgsql
stable
security definer
set search_path = ''
as $$
declare
  v_classes integer;
  v_part record;
  v_ids uuid[];
  v_tiers integer[];
  v_base integer := 0;
  v_max integer;
begin
  select count(distinct s.cls) into v_classes from public.playoff_split(p_league_id, p_teams, true) s;
  if v_classes = 1 then
    if p_teams <@ p_manual then
      return query select u.t, array_position(p_manual, u.t) from unnest(p_teams) as u(t);
    else
      return query select u.t, 1 from unnest(p_teams) as u(t);
    end if;
    return;
  end if;

  for v_part in
    select s.cls, array_agg(s.team_id) as members
    from public.playoff_split(p_league_id, p_teams, true) s
    group by s.cls order by s.cls
  loop
    if cardinality(v_part.members) = 1 then
      return query select v_part.members[1], v_base + 1;
      v_base := v_base + 1;
    else
      select array_agg(h.team_id), array_agg(h.tier), max(h.tier) into v_ids, v_tiers, v_max
      from public.playoff_h2h(p_league_id, v_part.members, p_manual) h;
      return query select x.id, v_base + x.tier from unnest(v_ids, v_tiers) as x(id, tier);
      v_base := v_base + v_max;
    end if;
  end loop;
end;
$$;
comment on function public.playoff_h2h(uuid, uuid[], uuid[]) is 'S157: the S147 head-to-head resolution of a tied class (mini table on the same keys, recursion on smaller sub-classes, then the owner''s order when every team of the tie is in it). Returns an ordering key per team; equal keys are still tied. Internal. Security definer, search_path empty.';
revoke execute on function public.playoff_h2h(uuid, uuid[], uuid[]) from public, anon, authenticated;

-- the regular season table of a league in the S147 order (rankGroup) with the blocking ties of playoffQualifiers: rank is the
-- 1-based place (teams that stay tied are listed by lower-cased name, then id, and every one after the first has
-- equal_to_previous); blocking marks the teams of a tie that includes a place 1 .. N (N = playoff_qualifiers of the playoff stage;
-- a seed-only tie blocks too, S157 open question default). Declined entries are not ranked.
create function public.playoff_rank_table(p_league_id uuid)
returns table (
  rank integer, team_id uuid, team_name text, points integer, wins integer, losses integer,
  sets_won integer, sets_lost integer, small_for integer, small_against integer,
  equal_to_previous boolean, blocking boolean
)
language plpgsql
stable
security definer
set search_path = ''
as $$
declare
  v_teams uuid[];
  v_manual uuid[];
  v_n integer;
  v_cls record;
  v_ids uuid[] := array[]::uuid[];
  v_tiers integer[] := array[]::integer[];
  v_sub_ids uuid[];
  v_sub_tiers integer[];
  v_max integer;
  v_base integer := 0;
begin
  v_teams := array(select t.id from public.teams t where t.league_id = p_league_id and not public.team_is_declined(t));
  select coalesce(s.playoff_tie_order, '{}'::uuid[]), coalesce(s.playoff_qualifiers, 0) into v_manual, v_n
  from public.league_stages s where s.league_id = p_league_id and s.kind = 'knockout';
  if not found then
    v_manual := '{}';
    v_n := 0;
  end if;

  for v_cls in
    select s.cls, array_agg(s.team_id) as members
    from public.playoff_split(p_league_id, v_teams, false) s
    group by s.cls order by s.cls
  loop
    if cardinality(v_cls.members) = 1 then
      v_ids := v_ids || v_cls.members[1];
      v_tiers := v_tiers || (v_base + 1);
      v_base := v_base + 1;
    else
      select array_agg(h.team_id), array_agg(h.tier), max(h.tier) into v_sub_ids, v_sub_tiers, v_max
      from public.playoff_h2h(p_league_id, v_cls.members, v_manual) h;
      v_ids := v_ids || v_sub_ids;
      select v_tiers || array_agg(v_base + x.tier) into v_tiers from unnest(v_sub_tiers) as x(tier);
      v_base := v_base + v_max;
    end if;
  end loop;

  return query
  with ordered as (
    select x.id, x.tier, tm.name,
           (row_number() over (order by x.tier, lower(tm.name) collate "C", x.id))::integer as rn
    from unnest(v_ids, v_tiers) as x(id, tier)
    join public.teams tm on tm.id = x.id
  ),
  tied as (
    select o.*, count(*) over (partition by o.tier) as tie_size, min(o.rn) over (partition by o.tier) as tie_first from ordered o
  ),
  tot as (
    select * from public.playoff_totals(p_league_id, v_teams, false)
  )
  select d.rn, d.id, d.name, tot.points, tot.wins, tot.losses, tot.sets_won, tot.sets_lost, tot.small_for, tot.small_against,
         d.tier is not distinct from lag(d.tier) over (order by d.rn),
         d.tie_size > 1 and d.tie_first <= v_n
  from tied d
  join tot on tot.team_id = d.id
  order by d.rn;
end;
$$;
comment on function public.playoff_rank_table(uuid) is 'S157: the regular season table of a league in the S147 order (points, wins, set ratio, small-point ratio when every compared match has set scores, head-to-head mini table, then league_stages.playoff_tie_order), with equal_to_previous and the blocking ties of the top N (a tie that includes a place 1 to N). Internal. Security definer, search_path empty.';
revoke execute on function public.playoff_rank_table(uuid) from public, anon, authenticated;

--
-- 5. the S148 single-table bracket as a generate_bracket node list
--
-- p_teams: the qualifiers best first (2 to 16 teams); sources table:1 .. table:N; byes against the top seeds; a third place node
-- when p_third and at least 4 teams (3 teams have one semifinal loser only); a round 2 side fed by a bye node carries the
-- source and the team of that bye (S148); planned_at of a round = its round_dates entry at the time of day of first_match_at
-- (12:00 UTC without it), null without a date.
create function public.tournament_playoff_nodes(p_teams uuid[], p_third boolean, p_dates date[], p_first timestamptz)
returns jsonb
language plpgsql
stable
set search_path = ''
as $$
declare
  v_q integer := coalesce(cardinality(p_teams), 0);
  v_rounds integer := 1;
  v_size integer := 2;
  v_ord integer[];
  v_third boolean;
  v_time time := coalesce((p_first at time zone 'UTC')::time, time '12:00');
  v_res jsonb := '[]'::jsonb;
  v_hs integer;
  v_as integer;
  v_home_src text;
  v_away_src text;
  v_home_team uuid;
  v_away_team uuid;
  v_f1 integer;
  v_f2 integer;
begin
  if v_q < 2 then
    raise exception 'stage_not_ready' using errcode = '42501';
  end if;
  while v_size < v_q loop
    v_size := v_size * 2;
    v_rounds := v_rounds + 1;
  end loop;
  v_ord := public.tournament_seed_positions(v_size);
  v_third := p_third and v_q >= 4;

  for v_p in 1 .. v_size / 2 loop
    v_hs := v_ord[2 * v_p - 1];
    v_as := v_ord[2 * v_p];
    v_res := v_res || jsonb_build_object(
      'round', 1, 'position', v_p, 'kind', 'main',
      'home_source', case when v_hs <= v_q then 'table:' || v_hs else 'bye' end,
      'away_source', case when v_as <= v_q then 'table:' || v_as else 'bye' end,
      'home_team_id', case when v_hs <= v_q then to_jsonb(p_teams[v_hs]) else 'null'::jsonb end,
      'away_team_id', case when v_as <= v_q then to_jsonb(p_teams[v_as]) else 'null'::jsonb end,
      'next', case when v_rounds > 1
                   then jsonb_build_object('round', 2, 'position', (v_p + 1) / 2, 'slot', case when v_p % 2 = 1 then 'home' else 'away' end)
                   else 'null'::jsonb end,
      'loser_next', case when v_third and v_rounds = 2
                         then jsonb_build_object('round', v_rounds, 'position', 1, 'slot', case when v_p % 2 = 1 then 'home' else 'away' end)
                         else 'null'::jsonb end,
      'planned_at', case when p_dates[1] is null then 'null'::jsonb
                         else to_jsonb(to_char((p_dates[1] + v_time) at time zone 'UTC' at time zone 'UTC', 'YYYY-MM-DD"T"HH24:MI:SS"Z"')) end);
  end loop;

  for v_rd in 2 .. v_rounds loop
    for v_p in 1 .. v_size / power(2, v_rd)::integer loop
      v_f1 := 2 * v_p - 1;
      v_f2 := 2 * v_p;
      v_home_src := 'winner:' || (v_rd - 1) || ':' || v_f1;
      v_away_src := 'winner:' || (v_rd - 1) || ':' || v_f2;
      v_home_team := null;
      v_away_team := null;
      if v_rd = 2 then
        -- a bye node of round 1: the round 2 side holds the bye team (S148)
        select case when n ->> 'home_source' = 'bye' then n ->> 'away_source' else n ->> 'home_source' end,
               case when n ->> 'home_source' = 'bye' then (n ->> 'away_team_id')::uuid else (n ->> 'home_team_id')::uuid end
        into v_home_src, v_home_team
        from jsonb_array_elements(v_res) n
        where (n ->> 'round')::integer = 1 and (n ->> 'position')::integer = v_f1
          and (n ->> 'home_source' = 'bye' or n ->> 'away_source' = 'bye');
        if not found then
          v_home_src := 'winner:1:' || v_f1;
          v_home_team := null;
        end if;
        select case when n ->> 'home_source' = 'bye' then n ->> 'away_source' else n ->> 'home_source' end,
               case when n ->> 'home_source' = 'bye' then (n ->> 'away_team_id')::uuid else (n ->> 'home_team_id')::uuid end
        into v_away_src, v_away_team
        from jsonb_array_elements(v_res) n
        where (n ->> 'round')::integer = 1 and (n ->> 'position')::integer = v_f2
          and (n ->> 'home_source' = 'bye' or n ->> 'away_source' = 'bye');
        if not found then
          v_away_src := 'winner:1:' || v_f2;
          v_away_team := null;
        end if;
      end if;
      v_res := v_res || jsonb_build_object(
        'round', v_rd, 'position', v_p, 'kind', 'main',
        'home_source', v_home_src, 'away_source', v_away_src,
        'home_team_id', to_jsonb(v_home_team), 'away_team_id', to_jsonb(v_away_team),
        'next', case when v_rd < v_rounds
                     then jsonb_build_object('round', v_rd + 1, 'position', (v_p + 1) / 2, 'slot', case when v_p % 2 = 1 then 'home' else 'away' end)
                     else 'null'::jsonb end,
        'loser_next', case when v_third and v_rd = v_rounds - 1
                           then jsonb_build_object('round', v_rounds, 'position', 1, 'slot', case when v_p % 2 = 1 then 'home' else 'away' end)
                           else 'null'::jsonb end,
        'planned_at', case when p_dates[v_rd] is null then 'null'::jsonb
                           else to_jsonb(to_char((p_dates[v_rd] + v_time) at time zone 'UTC' at time zone 'UTC', 'YYYY-MM-DD"T"HH24:MI:SS"Z"')) end);
    end loop;
  end loop;

  if v_third then
    v_res := v_res || jsonb_build_object(
      'round', v_rounds, 'position', 1, 'kind', 'third_place',
      'home_source', 'loser:' || (v_rounds - 1) || ':1', 'away_source', 'loser:' || (v_rounds - 1) || ':2',
      'planned_at', case when p_dates[v_rounds] is null then 'null'::jsonb
                         else to_jsonb(to_char((p_dates[v_rounds] + v_time) at time zone 'UTC' at time zone 'UTC', 'YYYY-MM-DD"T"HH24:MI:SS"Z"')) end);
  end if;
  return v_res;
end;
$$;
comment on function public.tournament_playoff_nodes(uuid[], boolean, date[], timestamptz) is 'S157: the S148 bracket of a league playoff (standard seeding positions, sources table:1..N, byes against the top seeds, the S148 bye team in round 2, a third place node from 4 teams) as the generate_bracket node list; planned_at per round from round_dates. Internal.';
revoke execute on function public.tournament_playoff_nodes(uuid[], boolean, date[], timestamptz) from public, anon, authenticated;

--
-- 6. the table for the owner and admins (the tie dialog of S156 and the parity test read it)
--
create function public.playoff_ranking(p_league_id uuid)
returns table (
  rank integer, team_id uuid, team_name text, points integer, wins integer, losses integer,
  sets_won integer, sets_lost integer, small_for integer, small_against integer,
  equal_to_previous boolean, blocking boolean
)
language plpgsql
stable
security definer
set search_path = ''
as $$
begin
  if auth.uid() is null then
    raise exception 'not_authenticated' using errcode = '42501';
  end if;
  if not public.has_league_role(p_league_id, array['owner', 'admin']::public.league_role[]) then
    raise exception 'not_league_admin' using errcode = '42501';
  end if;
  return query select * from public.playoff_rank_table(p_league_id);
end;
$$;
comment on function public.playoff_ranking(uuid) is 'S157: the regular season table of a league in the S147 order with equal_to_previous and the ties that block the playoff (a tie that includes a place 1 to N), for the owner and admins (42501 not_authenticated, not_league_admin). Reads the same data as league_standings; a viewer has no use for the blocking flags. Security definer, search_path empty.';
revoke all on function public.playoff_ranking(uuid) from public, anon;
grant execute on function public.playoff_ranking(uuid) to authenticated;
