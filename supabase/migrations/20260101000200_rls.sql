-- migration: 20260101000200_rls.sql
-- purpose: row level security, final policies only. RLS is enabled on every table.
-- model: owner (leagues.user_id) has full control; teams/matches follow the visibility of
--        their league; public leagues (is_public) are readable by everyone incl. anon.
-- RBAC note: when league_members arrives, extend the two predicates "league is visible"
--            (leagues_select) and "league is owned/managed" (the owner EXISTS checks below).

alter table profiles enable row level security;
alter table leagues enable row level security;
alter table teams enable row level security;
alter table matches enable row level security;

--
-- profiles: own profile only
--
create policy profiles_select on profiles for select to authenticated using (auth.uid() = id);
create policy profiles_insert on profiles for insert to authenticated with check (auth.uid() = id);
create policy profiles_update on profiles for update to authenticated using (auth.uid() = id) with check (auth.uid() = id);
create policy profiles_delete on profiles for delete to authenticated using (auth.uid() = id);

--
-- leagues: read own + public, write own
--
create policy leagues_select on leagues for select to anon, authenticated
  using (is_public = true or auth.uid() = user_id);
create policy leagues_insert on leagues for insert to authenticated with check (auth.uid() = user_id);
create policy leagues_update on leagues for update to authenticated using (auth.uid() = user_id) with check (auth.uid() = user_id);
create policy leagues_delete on leagues for delete to authenticated using (auth.uid() = user_id);

--
-- teams: visible when their league is visible (the subquery is itself filtered by leagues_select);
--        writable by the league owner
--
create policy teams_select on teams for select to anon, authenticated
  using (exists (select 1 from leagues where leagues.id = teams.league_id));

create policy teams_insert on teams for insert to authenticated
  with check (exists (select 1 from leagues where leagues.id = teams.league_id and leagues.user_id = auth.uid()));
create policy teams_update on teams for update to authenticated
  using (exists (select 1 from leagues where leagues.id = teams.league_id and leagues.user_id = auth.uid()))
  with check (exists (select 1 from leagues where leagues.id = teams.league_id and leagues.user_id = auth.uid()));
create policy teams_delete on teams for delete to authenticated
  using (exists (select 1 from leagues where leagues.id = teams.league_id and leagues.user_id = auth.uid()));

--
-- matches: same as teams; additionally both teams must belong to the match's league
--
create policy matches_select on matches for select to anon, authenticated
  using (exists (select 1 from leagues where leagues.id = matches.league_id));

create policy matches_insert on matches for insert to authenticated
  with check (
    exists (select 1 from leagues where leagues.id = matches.league_id and leagues.user_id = auth.uid())
    and exists (select 1 from teams where teams.id = matches.home_team_id and teams.league_id = matches.league_id)
    and exists (select 1 from teams where teams.id = matches.away_team_id and teams.league_id = matches.league_id)
  );
create policy matches_update on matches for update to authenticated
  using (exists (select 1 from leagues where leagues.id = matches.league_id and leagues.user_id = auth.uid()))
  with check (
    exists (select 1 from leagues where leagues.id = matches.league_id and leagues.user_id = auth.uid())
    and exists (select 1 from teams where teams.id = matches.home_team_id and teams.league_id = matches.league_id)
    and exists (select 1 from teams where teams.id = matches.away_team_id and teams.league_id = matches.league_id)
  );
create policy matches_delete on matches for delete to authenticated
  using (exists (select 1 from leagues where leagues.id = matches.league_id and leagues.user_id = auth.uid()));
