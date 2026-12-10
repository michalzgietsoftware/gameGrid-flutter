-- migration: 20260101000000_schema.sql
-- purpose: consolidated base schema (squashed from the original 13 migrations).
-- contents: enums, tables with their final columns and constraints, indexes,
--           system/archive users.
-- rule: never edit this file once applied anywhere; add new timestamped files.

--
-- enums
--
create type match_status as enum ('SCHEDULED', 'FINISHED');

create type league_status as enum ('PLANNED', 'STARTED', 'FINISHED');
comment on type league_status is 'League lifecycle states: PLANNED (setup phase), STARTED (active), FINISHED (completed)';

--
-- profiles: one row per auth user (created by trigger on signup, see functions file)
--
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

--
-- leagues
-- user_id has no ON DELETE action on purpose: deleting a profile first reassigns
-- its leagues to the archive user (trigger handle_profile_deletion).
-- RBAC note: a future league_members table plugs in here (ownership stays in user_id).
--
create table leagues (
  id uuid primary key default gen_random_uuid(),
  name text not null,
  season_name text not null,
  user_id uuid not null references profiles(id),
  created_at timestamp with time zone not null default now(),
  updated_at timestamp with time zone not null default now(),
  created_by uuid not null references auth.users(id),
  updated_by uuid not null references auth.users(id),
  status league_status not null default 'PLANNED',
  start_date timestamp with time zone not null,
  finished_at timestamp with time zone,
  archived_at timestamp with time zone,
  is_public boolean not null default false,
  version integer not null default 1,
  constraint leagues_dates_logical check (finished_at is null or start_date is null or finished_at > start_date)
);
comment on table leagues is 'leagues created by users.';
comment on column leagues.status is 'Current lifecycle status of the league';
comment on column leagues.start_date is 'Date when the league is scheduled to start (first match date)';
comment on column leagues.finished_at is 'Timestamp when league was marked as finished (all matches completed)';
comment on column leagues.archived_at is 'Timestamp when league was archived (soft delete for started/finished leagues)';
comment on column leagues.is_public is 'Whether league is publicly viewable (true) or private to owner (false)';
comment on column leagues.version is 'Version number for optimistic locking. Incremented on every update (trigger_increment_league_version) to prevent race conditions in status transitions';
comment on constraint leagues_dates_logical on leagues is 'Ensure finished_at is always after start_date';

--
-- teams
--
create table teams (
  id uuid primary key default gen_random_uuid(),
  league_id uuid not null references leagues(id) on delete cascade,
  name text not null,
  logo_url text,
  created_at timestamp with time zone not null default now(),
  updated_at timestamp with time zone not null default now()
);
comment on table teams is 'teams within a league.';

--
-- matches
-- home/away team FKs have no ON DELETE action on purpose: teams with history are
-- anonymized (anonymize_team) instead of deleted.
--
create table matches (
  id uuid primary key default gen_random_uuid(),
  league_id uuid not null references leagues(id) on delete cascade,
  home_team_id uuid not null references teams(id),
  away_team_id uuid not null references teams(id),
  scheduled_at timestamp with time zone not null,
  status match_status not null default 'SCHEDULED',
  home_score smallint,
  away_score smallint,
  set_scores jsonb default null,
  constraint matches_teams_different check (home_team_id <> away_team_id)
);
comment on table matches is 'matches between teams in a league.';
comment on column matches.set_scores is 'Optional detailed set-by-set scores in format: {"sets": [{"home": <0-99>, "away": <0-99>}, ...]}. Each set must have 0-99 points. Entire object is optional. Validated by trigger validate_set_scores_trigger.';

--
-- indexes (all foreign keys used by the app + common filters)
--
create index idx_leagues_user_id on leagues(user_id);
create index idx_leagues_status on leagues(status);
create index idx_leagues_start_date on leagues(start_date);
create index idx_leagues_archived on leagues(archived_at) where archived_at is not null;
create index idx_leagues_is_public on leagues(is_public) where is_public = true;
create index idx_leagues_user_status on leagues(user_id, status) where archived_at is null;
create index idx_teams_league_id on teams(league_id);
create index idx_matches_league_id on matches(league_id);
create index idx_matches_home_team_id on matches(home_team_id);
create index idx_matches_away_team_id on matches(away_team_id);
create index idx_matches_scheduled_at on matches(scheduled_at);
create index idx_matches_status on matches(status);

--
-- system users
-- the system user owns audit columns of seeded rows; the archive user receives the
-- leagues of deleted profiles. They must exist before the signup trigger is created
-- (functions file) so the trigger does not fire for them.
--
insert into auth.users (id) values ('00000000-0000-0000-0000-000000000001') on conflict do nothing;
insert into auth.users (id, email) values ('00000000-0000-0000-0000-000000000002', 'archive@example.com') on conflict do nothing;

insert into profiles (id, full_name, created_by, updated_by) values ('00000000-0000-0000-0000-000000000001', 'System User', '00000000-0000-0000-0000-000000000001', '00000000-0000-0000-0000-000000000001') on conflict do nothing;
insert into profiles (id, full_name, created_by, updated_by) values ('00000000-0000-0000-0000-000000000002', 'Archive User', '00000000-0000-0000-0000-000000000001', '00000000-0000-0000-0000-000000000001') on conflict do nothing;
