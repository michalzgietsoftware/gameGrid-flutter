-- migration: 20251010184257_setup_rls.sql
-- purpose: set up row-level security policies for all tables.
-- affected_tables: profiles, leagues, teams, matches
-- special_considerations: policies are granular, defined per role (anon, authenticated) and per action (select, insert, update, delete).

--
-- profiles table rls
--
-- 1. enable rls
alter table profiles enable row level security;

-- 2. create policies
--    anon users should not be able to do anything with profiles.
--    authenticated users can manage their own profile.
create policy "allow auth users to read their own profile" on profiles
  for select to authenticated using (auth.uid() = id);

create policy "allow auth users to insert their own profile" on profiles
  for insert to authenticated with check (auth.uid() = id);

create policy "allow auth users to update their own profile" on profiles
  for update to authenticated using (auth.uid() = id) with check (auth.uid() = id);

create policy "allow auth users to delete their own profile" on profiles
  for delete to authenticated using (auth.uid() = id);

--
-- leagues table rls
--
-- 1. enable rls
alter table leagues enable row level security;

-- 2. create policies
--    anon users should not be able to do anything with leagues.
--    authenticated users can manage their own leagues.
create policy "allow auth users to read their own leagues" on leagues
  for select to authenticated using ((auth.uid() = user_id) or (user_id = '00000000-0000-0000-0000-000000000002'));

create policy "allow auth users to insert their own leagues" on leagues
  for insert to authenticated with check (auth.uid() = user_id);

create policy "allow auth users to update their own leagues" on leagues
  for update to authenticated using (auth.uid() = user_id) with check (auth.uid() = user_id);

create policy "allow auth users to delete their own leagues" on leagues
  for delete to authenticated using (auth.uid() = user_id);

--
-- teams table rls
--
-- 1. enable rls
alter table teams enable row level security;

-- 2. create policies
--    anon users should not be able to do anything with teams.
--    authenticated users can manage teams within their own leagues.
create policy "allow auth users to read teams in their leagues" on teams
  for select to authenticated using (
    exists (
      select 1 from leagues where leagues.id = teams.league_id and (leagues.user_id = auth.uid() or leagues.user_id = '00000000-0000-0000-0000-000000000002')
    )
  );

create policy "allow auth users to insert teams in their leagues" on teams
  for insert to authenticated with check (
    exists (
      select 1 from leagues where leagues.id = teams.league_id and leagues.user_id = auth.uid()
    )
  );

create policy "allow auth users to update teams in their leagues" on teams
  for update to authenticated using (
    exists (
      select 1 from leagues where leagues.id = teams.league_id and leagues.user_id = auth.uid()
    )
  ) with check (
    exists (
      select 1 from leagues where leagues.id = teams.league_id and leagues.user_id = auth.uid()
    )
  );

create policy "allow auth users to delete teams in their leagues" on teams
  for delete to authenticated using (
    exists (
      select 1 from leagues where leagues.id = teams.league_id and leagues.user_id = auth.uid()
    )
  );


--
-- matches table rls
--
-- 1. enable rls
alter table matches enable row level security;

-- 2. create policies
--    anon users should not be able to do anything with matches.
--    authenticated users can manage matches within their own leagues.
create policy "allow auth users to read matches in their leagues" on matches
  for select to authenticated using (
    exists (
      select 1 from leagues where leagues.id = matches.league_id and (leagues.user_id = auth.uid() or leagues.user_id = '00000000-0000-0000-0000-000000000002')
    )
  );

create policy "allow auth users to insert matches in their leagues" on matches
  for insert to authenticated with check (
    exists (
      select 1 from leagues where leagues.id = matches.league_id and leagues.user_id = auth.uid()
    )
  );

create policy "allow auth users to update matches in their leagues" on matches
  for update to authenticated using (
    exists (
      select 1 from leagues where leagues.id = matches.league_id and leagues.user_id = auth.uid()
    )
  ) with check (
    exists (
      select 1 from leagues where leagues.id = matches.league_id and leagues.user_id = auth.uid()
    )
  );

create policy "allow auth users to delete matches in their leagues" on matches
  for delete to authenticated using (
    exists (
      select 1 from leagues where leagues.id = matches.league_id and leagues.user_id = auth.uid()
    )
  );
