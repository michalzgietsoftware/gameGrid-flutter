-- migration: 20251010184255_initial_schema.sql
-- purpose: set up the initial database schema with core tables.
-- affected_tables: profiles, leagues, teams, matches
-- special_considerations: creates the match_status enum type.

-- create the enumeration type for match statuses
create type match_status as enum ('SCHEDULED', 'FINISHED');

-- create the profiles table to store user profile data.
-- this table is linked to the auth.users table.
create table profiles (
  id uuid primary key references auth.users(id) on delete cascade,
  full_name text,
  avatar_url text,
  created_at timestamp with time zone not null default now(),
  updated_at timestamp with time zone not null default now(),
  created_by uuid not null references auth.users(id),
  updated_by uuid not null references auth.users(id)
);
comment on table profiles is 'user profile information.';

-- create the leagues table to store league data.
-- each league is associated with a user profile.
create table leagues (
  id uuid primary key default gen_random_uuid(),
  name text not null,
  season_name text not null,
  user_id uuid not null references profiles(id),
  created_at timestamp with time zone not null default now(),
  updated_at timestamp with time zone not null default now(),
  created_by uuid not null references auth.users(id),
  updated_by uuid not null references auth.users(id)
);
comment on table leagues is 'leagues created by users.';


-- create the teams table.
-- each team belongs to a league.
create table teams (
  id uuid primary key default gen_random_uuid(),
  league_id uuid not null references leagues(id) on delete cascade,
  name text not null,
  logo_url text,
  created_at timestamp with time zone not null default now(),
  updated_at timestamp with time zone not null default now()
);
comment on table teams is 'teams within a league.';


-- create the matches table.
-- each match is part of a league and involves two teams.
create table matches (
  id uuid primary key default gen_random_uuid(),
  league_id uuid not null references leagues(id) on delete cascade,
  home_team_id uuid not null references teams(id),
  away_team_id uuid not null references teams(id),
  scheduled_at timestamp with time zone not null,
  status match_status not null default 'SCHEDULED',
  home_score smallint,
  away_score smallint,
  constraint matches_teams_different check (home_team_id <> away_team_id)
);
comment on table matches is 'matches between teams in a league.';
