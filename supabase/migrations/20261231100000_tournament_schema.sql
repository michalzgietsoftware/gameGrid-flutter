-- migration: 20261231100000_tournament_schema.sql
-- spec: specification/2026-12-29_1125-tournament-schema-and-rls.md (S150), design record S145
--
-- Storage of the tournament formats (groups + knockout, knockout, league + playoff) and the security
-- boundary around it. No RPC, no advancement, no lifecycle change (S151). Additive only.
--   1. enums competition_format, stage_kind; leagues.format (existing leagues become 'league') and its lock
--   2. league_stages, league_groups, league_draws, league_group_teams, bracket_nodes and their shape triggers
--   3. matches.stage_id, group_id, court, matches_stage_consistency, column grants (clients cannot write the three)
--   4. team freeze after the draw
--   5. RLS: select where the league is visible, no client write (S89 pattern), no truncate (S120 pattern)

--
-- 1. enums and leagues.format
--
create type public.competition_format as enum ('league', 'groups_knockout', 'knockout');
create type public.stage_kind as enum ('groups', 'knockout');

alter table public.leagues add column format public.competition_format not null default 'league';
comment on column public.leagues.format is 'S150: competition format. Changes only while the league is PLANNED and has no match and no stage (league_format_locked).';

-- format changes only while PLANNED with no match and no stage (a stage's shape depends on the format). Definer: the match count must not depend on the caller's RLS.
create function public.guard_league_format()
returns trigger
language plpgsql
security definer
set search_path = ''
as $$
begin
  if new.format is distinct from old.format
     and (old.status <> 'PLANNED' or new.status <> 'PLANNED'
          or exists (select 1 from public.matches m where m.league_id = old.id)
          or exists (select 1 from public.league_stages s where s.league_id = old.id)) then
    raise exception 'league_format_locked' using errcode = '42501';
  end if;
  return new;
end;
$$;
comment on function public.guard_league_format() is 'S150: refuses a change of leagues.format unless the league is PLANNED before and after and has no match and no stage (42501 league_format_locked). Security definer, search_path empty.';
revoke execute on function public.guard_league_format() from public, anon, authenticated;

create trigger leagues_guard_format
  before update of format on public.leagues
  for each row execute function public.guard_league_format();

--
-- 2. tables
--
create table public.league_stages (
  id uuid primary key default gen_random_uuid(),
  league_id uuid not null references public.leagues (id) on delete cascade,
  kind public.stage_kind not null,
  position smallint not null check (position in (1, 2)),
  qualifiers_per_group smallint null check (qualifiers_per_group between 1 and 7),
  best_next_placed smallint null check (best_next_placed between 0 and 15),
  playoff_qualifiers smallint null check (playoff_qualifiers between 2 and 16),
  third_place_match boolean not null default true,
  courts smallint not null default 2 check (courts between 1 and 8),
  slot_minutes smallint not null default 50 check (slot_minutes between 30 and 180),
  stage_break_minutes smallint not null default 15 check (stage_break_minutes between 0 and 120),
  first_match_at timestamptz null,
  drawn_at timestamptz null,
  drawn_by uuid null references auth.users (id) on delete set null,
  round_dates date[] null,
  auto_generate boolean not null default true,
  finished_at_before_playoff timestamptz null,
  generated_at timestamptz null,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  created_by uuid null references auth.users (id) on delete set null,
  updated_by uuid null references auth.users (id) on delete set null,
  unique (league_id, position),
  unique (league_id, kind)
);
comment on table public.league_stages is 'S150: stages of a tournament league (groups, knockout). The current draw is on the row, history in league_draws. Written only by the S151 RPCs (service role).';

create function public.guard_league_stage_shape()
returns trigger
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_format public.competition_format;
begin
  select l.format into v_format from public.leagues l where l.id = new.league_id;
  if not found then
    raise exception 'league_not_found' using errcode = '23503';
  end if;

  if not (
    (new.kind = 'groups' and v_format = 'groups_knockout' and new.position = 1)
    or (new.kind = 'knockout' and new.position = 2 and v_format in ('groups_knockout', 'league'))
    or (new.kind = 'knockout' and new.position = 1 and v_format = 'knockout')
  ) then
    raise exception 'stage_shape_invalid' using errcode = '23514';
  end if;
  return new;
end;
$$;
comment on function public.guard_league_stage_shape() is 'S150: a groups stage only in a groups_knockout league at position 1; a knockout stage at position 2 in groups_knockout or league (playoff), at position 1 in knockout (23514 stage_shape_invalid). Security definer, search_path empty.';
revoke execute on function public.guard_league_stage_shape() from public, anon, authenticated;

create trigger league_stages_guard_shape
  before insert or update of league_id, kind, position on public.league_stages
  for each row execute function public.guard_league_stage_shape();

-- the draw log lives and dies with the league: a stage that has draw rows cannot be deleted while its league exists.
-- A league delete removes the league row first, so its cascade passes. Definer: the lookup must not depend on RLS.
create function public.guard_league_stage_delete()
returns trigger
language plpgsql
security definer
set search_path = ''
as $$
begin
  if exists (select 1 from public.leagues l where l.id = old.league_id)
     and exists (select 1 from public.league_draws d where d.stage_id = old.id) then
    raise exception 'league_stage_has_draws' using errcode = '42501';
  end if;
  return old;
end;
$$;
comment on function public.guard_league_stage_delete() is 'S150: refuses the delete of a stage that has league_draws rows while its league exists, so draw rows are removed only by the league cascade (42501 league_stage_has_draws). Security definer, search_path empty.';
revoke execute on function public.guard_league_stage_delete() from public, anon, authenticated;

create trigger league_stages_guard_delete
  before delete on public.league_stages
  for each row execute function public.guard_league_stage_delete();

create table public.league_groups (
  id uuid primary key default gen_random_uuid(),
  stage_id uuid not null references public.league_stages (id) on delete cascade,
  name text not null check (name ~ '^[A-P]$'),
  position smallint not null check (position between 1 and 16),
  unique (stage_id, name)
);
comment on table public.league_groups is 'S150: groups of a groups stage, at most 16 (names A to P, position 1 to 16). Written only by the S151 RPCs.';
create index idx_league_groups_stage_id on public.league_groups (stage_id);

create table public.league_draws (
  id uuid primary key default gen_random_uuid(),
  stage_id uuid not null references public.league_stages (id) on delete cascade,
  number smallint not null,
  kind text not null check (kind in ('groups', 'seeding')),
  options jsonb not null,
  result jsonb not null,
  drawn_at timestamptz not null default now(),
  drawn_by uuid null references auth.users (id) on delete set null,
  reset_at timestamptz null,
  reset_by uuid null references auth.users (id) on delete set null,
  reset_reason text null,
  unique (stage_id, number)
);
comment on table public.league_draws is 'S150: append-only draw log (S145 Q7). Only the three reset columns can be set, once; delete only through the league cascade.';

-- append-only: the only update is setting the reset columns once; delete only when the stage is already gone
-- (the league cascade: league_stages_guard_delete refuses a direct stage delete while draw rows exist). Definer: the stage lookup must not depend on the caller's RLS.
create function public.guard_league_draws_append_only()
returns trigger
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_cols constant text[] := array['reset_at', 'reset_by', 'reset_reason'];
begin
  if tg_op = 'DELETE' then
    if exists (select 1 from public.league_stages s where s.id = old.stage_id) then
      raise exception 'league_draws_append_only' using errcode = '42501';
    end if;
    return old;
  end if;

  if old.reset_at is not null
     or new.reset_at is null
     or (to_jsonb(new) - v_cols) is distinct from (to_jsonb(old) - v_cols) then
    raise exception 'league_draws_append_only' using errcode = '42501';
  end if;
  return new;
end;
$$;
comment on function public.guard_league_draws_append_only() is 'S150: refuses every update of league_draws except setting reset_at, reset_by and reset_reason once, and every delete except the league cascade (42501 league_draws_append_only). Security definer, search_path empty.';
revoke execute on function public.guard_league_draws_append_only() from public, anon, authenticated;

create trigger league_draws_guard_append_only
  before update or delete on public.league_draws
  for each row execute function public.guard_league_draws_append_only();

create table public.league_group_teams (
  team_id uuid primary key references public.teams (id) on delete cascade,
  group_id uuid not null references public.league_groups (id) on delete cascade,
  pot smallint null check (pot = 1),
  manual_rank smallint null check (manual_rank >= 1),
  cross_rank smallint null check (cross_rank >= 1)
);
comment on table public.league_group_teams is 'S150: the group of a team (one group per team). manual_rank orders only ties inside the group; cross_rank orders only cross-group ties (the pool of the k best of one rank and the seed order within a rank). Written only by the S151 RPCs.';
create index idx_league_group_teams_group_id on public.league_group_teams (group_id);

create function public.guard_league_group_team_league()
returns trigger
language plpgsql
security definer
set search_path = ''
as $$
begin
  if not exists (
    select 1
    from public.teams t
    join public.league_groups g on g.id = new.group_id
    join public.league_stages s on s.id = g.stage_id
    where t.id = new.team_id and t.league_id = s.league_id
  ) then
    raise exception 'group_team_league_mismatch' using errcode = '23514';
  end if;
  return new;
end;
$$;
comment on function public.guard_league_group_team_league() is 'S150: the team and the group belong to the same league (23514 group_team_league_mismatch). Security definer, search_path empty.';
revoke execute on function public.guard_league_group_team_league() from public, anon, authenticated;

create trigger league_group_teams_guard_league
  before insert or update of team_id, group_id on public.league_group_teams
  for each row execute function public.guard_league_group_team_league();

-- source codes: ASCII digits only, no zero and no leading zero (a seed, rank, round or position starts at 1).
-- The grammar is written twice (home_source, away_source): keep both checks in step.
create table public.bracket_nodes (
  id uuid primary key default gen_random_uuid(),
  stage_id uuid not null references public.league_stages (id) on delete cascade,
  round smallint not null check (round >= 1),
  position smallint not null check (position >= 1),
  kind text not null default 'main' check (kind in ('main', 'third_place')),
  home_source text not null check (home_source ~ '^(seed:[1-9][0-9]*|group:[A-P]:[1-9]|best:[1-9]:[1-9][0-9]*|table:[1-9][0-9]*|winner:[1-9]:[1-9][0-9]*|loser:[1-9]:[1-9][0-9]*|bye)$'),
  away_source text not null check (away_source ~ '^(seed:[1-9][0-9]*|group:[A-P]:[1-9]|best:[1-9]:[1-9][0-9]*|table:[1-9][0-9]*|winner:[1-9]:[1-9][0-9]*|loser:[1-9]:[1-9][0-9]*|bye)$'),
  home_team_id uuid null references public.teams (id) on delete set null,
  away_team_id uuid null references public.teams (id) on delete set null,
  match_id uuid null unique references public.matches (id) on delete set null,
  winner_team_id uuid null references public.teams (id) on delete set null,
  next_node_id uuid null references public.bracket_nodes (id) on delete set null,
  next_slot text null check (next_slot in ('home', 'away')),
  loser_next_node_id uuid null references public.bracket_nodes (id) on delete set null,
  loser_next_slot text null check (loser_next_slot in ('home', 'away')),
  planned_at timestamptz null,
  court smallint null check (court between 1 and 8),
  unique (stage_id, kind, round, position)
);
comment on table public.bracket_nodes is 'S150: knockout bracket nodes (S145 section 5). A match exists once both teams are known. Written only by the S151 RPCs and triggers.';
create index idx_bracket_nodes_stage_id on public.bracket_nodes (stage_id);

create function public.guard_bracket_node_stage()
returns trigger
language plpgsql
security definer
set search_path = ''
as $$
begin
  if not exists (select 1 from public.league_stages s where s.id = new.stage_id and s.kind = 'knockout') then
    raise exception 'bracket_node_stage_invalid' using errcode = '23514';
  end if;
  return new;
end;
$$;
comment on function public.guard_bracket_node_stage() is 'S150: a bracket node belongs to a stage of kind knockout (23514 bracket_node_stage_invalid). Security definer, search_path empty.';
revoke execute on function public.guard_bracket_node_stage() from public, anon, authenticated;

create trigger bracket_nodes_guard_stage
  before insert or update of stage_id on public.bracket_nodes
  for each row execute function public.guard_bracket_node_stage();

--
-- 3. matches: stage, group, court (all nullable: a league match has none)
--
alter table public.matches
  add column stage_id uuid null references public.league_stages (id) on delete restrict,
  add column group_id uuid null references public.league_groups (id) on delete restrict,
  add column court smallint null check (court between 1 and 8);
create index idx_matches_stage_id on public.matches (stage_id);
create index idx_matches_group_id on public.matches (group_id);

-- stage_id, group_id and court are written only by the S151 RPCs and the service role. The table-level insert and
-- update grant is replaced by the column list without the three new columns (S140 pattern, teams), so the RLS outcome
-- of every other client write is unchanged. SELECT stays table-level. New matches columns must be added to these
-- lists by a new migration, or clients cannot write them.
revoke insert, update on public.matches from anon, authenticated;
grant insert (id, league_id, home_team_id, away_team_id, scheduled_at, status, home_score, away_score, set_scores, started_at, started_by, stats_status)
  on public.matches to anon, authenticated;
grant update (id, league_id, home_team_id, away_team_id, scheduled_at, status, home_score, away_score, set_scores, started_at, started_by, stats_status)
  on public.matches to anon, authenticated;

create function public.guard_match_stage_consistency()
returns trigger
language plpgsql
security definer
set search_path = ''
as $$
begin
  if new.stage_id is null and new.group_id is null then
    return new;
  end if;

  if new.stage_id is not null and not exists (
    select 1 from public.league_stages s where s.id = new.stage_id and s.league_id = new.league_id
  ) then
    raise exception 'match_stage_invalid' using errcode = '23514';
  end if;

  if new.group_id is not null then
    if new.stage_id is null or not exists (
      select 1
      from public.league_groups g
      join public.league_stages s on s.id = g.stage_id
      where g.id = new.group_id and g.stage_id = new.stage_id
        and s.kind = 'groups' and s.league_id = new.league_id
    ) then
      raise exception 'match_group_invalid' using errcode = '23514';
    end if;

    if (select count(*) from public.league_group_teams gt
        where gt.group_id = new.group_id and gt.team_id in (new.home_team_id, new.away_team_id)) <> 2 then
      raise exception 'match_team_not_in_group' using errcode = '23514';
    end if;
  end if;
  return new;
end;
$$;
comment on function public.guard_match_stage_consistency() is 'S150: stage and group belong to the match league, group_id needs a groups stage, both teams are in that group (23514 match_stage_invalid, match_group_invalid, match_team_not_in_group). A match without stage is unchecked. Security definer, search_path empty.';
revoke execute on function public.guard_match_stage_consistency() from public, anon, authenticated;

create trigger matches_stage_consistency
  before insert or update of league_id, stage_id, group_id, home_team_id, away_team_id on public.matches
  for each row execute function public.guard_match_stage_consistency();

--
-- 4. team freeze: once the first stage is drawn, teams can no longer be added or removed
--    A league delete cascades to its teams after the league row is gone: not found, so the cascade passes.
--    (A change of teams.league_id never reaches this trigger: teams_guard_league_planned refuses it first.)
--
create function public.guard_teams_tournament_freeze()
returns trigger
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_league uuid := case tg_op when 'INSERT' then new.league_id else old.league_id end;
begin
  -- the S140 cleanup (leagues_delete_declined_entries, a trigger on leagues) deletes declined entries when the league
  -- starts; its delete runs nested inside that trigger (depth 2), a client or RPC delete runs at depth 1
  if tg_op = 'DELETE' and pg_trigger_depth() > 1 and public.team_is_declined(old) then
    return old;
  end if;
  if exists (select 1 from public.leagues l where l.id = v_league)
     and exists (select 1 from public.league_stages s
                 where s.league_id = v_league and s.position = 1 and s.drawn_at is not null) then
    raise exception 'tournament_teams_frozen' using errcode = '42501';
  end if;
  if tg_op = 'DELETE' then
    return old;
  end if;
  return new;
end;
$$;
comment on function public.guard_teams_tournament_freeze() is 'S150: refuses insert and delete of a team in a league whose first stage has drawn_at (42501 tournament_teams_frozen), for every caller including the security definer RPCs. Passes a league delete cascade (league row gone) and the delete of a declined entry made by the S140 status trigger when the league starts (nested trigger depth). Security definer, search_path empty.';
revoke execute on function public.guard_teams_tournament_freeze() from public, anon, authenticated;

create trigger teams_tournament_freeze
  before insert or delete on public.teams
  for each row execute function public.guard_teams_tournament_freeze();

--
-- 5. RLS: readable where the league is visible (the leagues policy decides, so public leagues are readable
--    by anon); no insert, update or delete policy and no client privilege (S89, S120).
--
alter table public.league_stages enable row level security;
alter table public.league_groups enable row level security;
alter table public.league_draws enable row level security;
alter table public.league_group_teams enable row level security;
alter table public.bracket_nodes enable row level security;

create policy league_stages_select on public.league_stages for select to anon, authenticated
  using (exists (select 1 from public.leagues where leagues.id = league_stages.league_id));
create policy league_groups_select on public.league_groups for select to anon, authenticated
  using (exists (select 1 from public.league_stages where league_stages.id = league_groups.stage_id));
create policy league_draws_select on public.league_draws for select to anon, authenticated
  using (exists (select 1 from public.league_stages where league_stages.id = league_draws.stage_id));
create policy league_group_teams_select on public.league_group_teams for select to anon, authenticated
  using (exists (select 1 from public.league_groups where league_groups.id = league_group_teams.group_id));
create policy bracket_nodes_select on public.bracket_nodes for select to anon, authenticated
  using (exists (select 1 from public.league_stages where league_stages.id = bracket_nodes.stage_id));

revoke insert, update, delete, truncate, references, trigger on
  public.league_stages, public.league_groups, public.league_draws, public.league_group_teams, public.bracket_nodes
  from anon, authenticated;
