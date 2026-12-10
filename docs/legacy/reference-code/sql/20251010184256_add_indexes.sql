-- migration: 20251010184256_add_indexes.sql
-- purpose: add indexes to foreign key columns for performance.
-- affected_tables: leagues, teams, matches
-- special_considerations: indexes are crucial for query performance, especially with joins and where clauses.

-- add index on user_id in the leagues table
create index idx_leagues_user_id on leagues(user_id);
comment on index idx_leagues_user_id is 'improves performance for queries filtering leagues by user.';

-- add index on league_id in the teams table
create index idx_teams_league_id on teams(league_id);
comment on index idx_teams_league_id is 'improves performance for queries fetching teams for a league.';

-- add index on league_id in the matches table
create index idx_matches_league_id on matches(league_id);
comment on index idx_matches_league_id is 'improves performance for queries fetching matches for a league.';

-- add index on home_team_id in the matches table
create index idx_matches_home_team_id on matches(home_team_id);
comment on index idx_matches_home_team_id is 'improves performance for queries related to a team''s home matches.';

-- add index on away_team_id in the matches table
create index idx_matches_away_team_id on matches(away_team_id);
comment on index idx_matches_away_team_id is 'improves performance for queries related to a team''s away matches.';

-- add index on scheduled_at in the matches table
create index idx_matches_scheduled_at on matches(scheduled_at);
comment on index idx_matches_scheduled_at is 'improves performance for queries sorting or filtering matches by date.';

-- add index on status in the matches table
create index idx_matches_status on matches(status);
comment on index idx_matches_status is 'improves performance for queries filtering matches by status.';
