-- migration: 20251116120000_fix_public_rls_policies.sql
-- purpose:   Fix RLS policies to correctly expose public leagues, teams, and matches to anonymous users.
-- author:    Claude Code
-- revision:  1
--
-- This migration script corrects the Row-Level Security (RLS) policies to ensure that
-- anonymous users (role: anon) can only view leagues, teams, and matches that are explicitly
-- marked as public (`is_public = true`).
--
-- It addresses a critical bug where match detail pages for public leagues were inaccessible
-- to unauthenticated users.
--
-- Changes:
-- 1. Drops any potentially misconfigured or overly permissive `anon` SELECT policies on
--    `leagues`, `teams`, and `matches` tables.
-- 2. Creates a new, explicit policy on `leagues` to allow `anon` to read only public leagues.
-- 3. Creates a new, explicit policy on `teams` that allows `anon` to read teams belonging to public leagues.
-- 4. Creates a new, explicit policy on `matches` that allows `anon` to read matches belonging to public leagues.

-- Step 1: Clean up by dropping potentially incorrect old policies for the 'anon' role.
-- This ensures a clean slate before applying the correct, more restrictive policies.
drop policy if exists "allow public read access to leagues" on public.leagues;
drop policy if exists "allow public read access to teams" on public.teams;
drop policy if exists "allow public read access to matches" on public.matches;
drop policy if exists "allow public read access to public leagues" on public.leagues; -- from a deleted migration
drop policy if exists "allow public read access to teams in public leagues" on public.teams; -- from a deleted migration
drop policy if exists "allow public read access to matches in public leagues" on public.matches; -- from a deleted migration


-- Step 2: Create a policy on the 'leagues' table.
-- Allows anyone (anonymous users) to view leagues that are marked as public.
create policy "allow_anon_read_on_public_leagues"
  on public.leagues for select
  to anon
  using (is_public = true);


-- Step 3: Create a policy on the 'teams' table.
-- Allows anyone to view teams, but only if they belong to a league that is public.
-- This is checked via a subquery (EXISTS) to the 'leagues' table.
create policy "allow_anon_read_on_teams_in_public_leagues"
  on public.teams for select
  to anon
  using (
    exists (
      select 1
      from public.leagues
      where leagues.id = teams.league_id and leagues.is_public = true
    )
  );

-- Step 4: Create a policy on the 'matches' table.
-- Allows anyone to view matches, but only if they belong to a league that is public.
-- This is also checked via an EXISTS subquery.
create policy "allow_anon_read_on_matches_in_public_leagues"
  on public.matches for select
  to anon
  using (
    exists (
      select 1
      from public.leagues
      where leagues.id = matches.league_id and leagues.is_public = true
    )
  );

