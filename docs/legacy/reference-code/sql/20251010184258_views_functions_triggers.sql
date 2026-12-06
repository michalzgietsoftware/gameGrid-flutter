-- migration: 20251010184258_views_functions_triggers.sql
-- purpose: create additional database objects like views, functions, and triggers.
-- affected_tables: leagues, profiles, teams
-- special_considerations: this migration sets up advanced db features.

--
-- view: league_standings
--
-- this view aggregates match results to create league standings.
create view league_standings as
select
  t.league_id,
  t.id as team_id,
  count(m.id) filter (where m.status = 'FINISHED') as matches_played,
  sum(case when m.home_team_id = t.id and m.home_score > m.away_score then 1
           when m.away_team_id = t.id and m.away_score > m.home_score then 1
           else 0 end) as wins,
  sum(case when m.status = 'FINISHED'
           and ((m.home_team_id = t.id and m.home_score < m.away_score)
             or (m.away_team_id = t.id and m.away_score < m.home_score)) then 1
           else 0 end) as losses,
  sum(case when m.home_team_id = t.id then
             case m.home_score
               when 3 then case when m.away_score in (0,1) then 3 when m.away_score = 2 then 2 end
               when 2 then case when m.away_score = 3 then 1 end
             end
           when m.away_team_id = t.id then
             case m.away_score
               when 3 then case when m.home_score in (0,1) then 3 when m.home_score = 2 then 2 end
               when 2 then case when m.home_score = 3 then 1 end
             end end) as points,
  sum(case when m.home_team_id = t.id then m.home_score when m.away_team_id = t.id then m.away_score end) as sets_won,
  sum(case when m.home_team_id = t.id then m.away_score when m.away_team_id = t.id then m.home_score end) as sets_lost
from teams t
left join matches m on m.home_team_id = t.id or m.away_team_id = t.id
group by t.league_id, t.id;
comment on view league_standings is 'provides aggregated standings for each team in a league.';


--
-- function and trigger: handle_profile_deletion
--
-- this trigger function reassigns a user's leagues to an 'archive_user'
-- before the user's profile is deleted, preventing orphaned records.
create function handle_profile_deletion() returns trigger as $$
declare
  archive_user_id uuid;
begin
  select id into archive_user_id from auth.users where id = '00000000-0000-0000-0000-000000000002';

  if archive_user_id is not null then
    update leagues
    set user_id = archive_user_id
    where user_id = old.id;
  end if;

  return old;
end;
$$ language plpgsql;
comment on function handle_profile_deletion is 'transfers ownership of leagues from a deleted user to an archive user.';

create trigger trigger_handle_profile_deletion
  before delete on profiles
  for each row execute function handle_profile_deletion();
comment on trigger trigger_handle_profile_deletion on profiles is 'executes handle_profile_deletion before a profile is deleted.';

--
-- function: anonymize_team
--
-- this function anonymizes a team's name and logo instead of deleting the record,
-- preserving match history and data integrity.
create function anonymize_team(team_id uuid) returns void as $$
begin
  update teams
  set name = 'Team_' || team_id,
      logo_url = null
  where id = team_id;
end;
$$ language plpgsql;
comment on function anonymize_team is 'anonymizes team data for a given team_id.';


--
-- system users
--
-- insert system and archive users required for system operations.
-- these users need to exist in auth.users for foreign key constraints to be met.
-- note: this is a simplified way to handle this. in a real-world scenario,
-- you might want to handle this outside of migrations or with more robust seeding scripts.
insert into auth.users (id) values ('00000000-0000-0000-0000-000000000001') on conflict do nothing;
insert into auth.users (id, email) values ('00000000-0000-0000-0000-000000000002', 'archive@example.com') on conflict do nothing;

insert into profiles (id, full_name, created_by, updated_by) values ('00000000-0000-0000-0000-000000000001', 'System User', '00000000-0000-0000-0000-000000000001', '00000000-0000-0000-0000-000000000001') on conflict do nothing;
insert into profiles (id, full_name, created_by, updated_by) values ('00000000-0000-0000-0000-000000000002', 'Archive User', '00000000-0000-0000-0000-000000000001', '00000000-0000-0000-0000-000000000001') on conflict do nothing;
