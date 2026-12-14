-- migration: 20261214120000_league_members.sql
-- purpose: S54 league_members schema, enum, backfill and owner trigger (schema only, no policy rewrite).
-- spec: specification/2026-12-06_1325-league-members-schema.md (S54), decision docs/decisions/0008-roles.md
-- contents:
--   - enum league_role ('owner', 'admin', 'viewer'); referee is NOT a league role (match scope, S63)
--   - table league_members (league_id, user_id, role, created_at), PK (league_id, user_id)
--   - at most one owner per league (partial unique index)
--   - RLS on, one minimal SELECT policy (own rows only), no anon privilege
--   - backfill: one owner row per existing league from leagues.user_id
--   - AFTER INSERT trigger on leagues: the creator becomes owner in the same transaction
--   - handle_profile_deletion also moves owner rows to the archive user and removes other memberships
-- rules:
--   - leagues.user_id stays the creator and the source of truth for existing policies in this release
--     (S56 moves authorization to league_members); no existing policy or table is changed here
--   - the applied baseline is not edited; handle_profile_deletion is replaced with create or replace
--     (same signature, same grants, same security definer and search_path)

--
-- enum
--
create type league_role as enum ('owner', 'admin', 'viewer');
comment on type league_role is 'Role of a user inside one league (S54). referee is not a league role: it is scoped to one match (match_referees, S63). Team managers live in team_managers (decision 0008).';

--
-- table
-- user_id follows leagues.user_id: references profiles(id), no ON DELETE action. Deleting a profile
-- first hands its owner rows to the archive user and removes the rest (handle_profile_deletion).
-- league_id cascades: deleting a league removes its memberships.
--
create table league_members (
  league_id  uuid not null references leagues(id) on delete cascade,
  user_id    uuid not null references profiles(id),
  role       league_role not null,
  created_at timestamp with time zone not null default now(),
  primary key (league_id, user_id)
);
comment on table league_members is 'Membership of a user in a league with a league_role (S54). Owner rows mirror leagues.user_id; authorization switches to this table in S56.';

create index idx_league_members_user_id on league_members(user_id);

-- exactly one owner per league (at most one here; at least one is kept by the backfill and the insert trigger)
create unique index league_members_one_owner_idx on league_members(league_id) where role = 'owner';

--
-- RLS: enabled, no policy for anon, one minimal policy for authenticated users.
-- A member reads only their own membership rows. S56 replaces this with the real league policies.
--
alter table league_members enable row level security;

create policy league_members_select_own on league_members for select to authenticated
  using (user_id = auth.uid());

-- privileges: the Supabase default privileges give anon and authenticated full access; revoke, then grant read only
revoke all on league_members from anon, authenticated;
grant select on league_members to authenticated;

--
-- backfill: one owner row per existing league (idempotent: ON CONFLICT DO NOTHING)
--
insert into league_members (league_id, user_id, role)
select id, user_id, 'owner'
from leagues
on conflict do nothing;

-- verification (run by hand after the migration, both expected to return 0 / true):
--   select count(*) from leagues l
--    where not exists (select 1 from league_members m
--                      where m.league_id = l.id and m.user_id = l.user_id and m.role = 'owner');
--   select (select count(*) from leagues) = (select count(*) from league_members where role = 'owner');

--
-- owner row for new leagues: AFTER INSERT on leagues, same transaction as the league insert.
-- SECURITY DEFINER: clients have no insert privilege on league_members.
--
create function add_league_owner_member()
returns trigger
language plpgsql
security definer
set search_path = public
as $$
begin
  insert into league_members (league_id, user_id, role)
  values (new.id, new.user_id, 'owner')
  on conflict do nothing;
  return new;
end;
$$;
comment on function add_league_owner_member() is 'Inserts the owner membership (leagues.user_id) for a newly created league (S54).';

revoke execute on function add_league_owner_member() from public, anon, authenticated;

create trigger trigger_add_league_owner_member
  after insert on leagues
  for each row execute function add_league_owner_member();

--
-- profile deletion (replaces the baseline function, same signature and grants):
--   - leagues move to the archive user (unchanged behaviour)
--   - owner memberships move to the archive user
--   - all other memberships of the deleted user are removed
-- The archive user holds no membership before S55 adds member management. If it already has a
-- non-owner row in a league that is handed over, that row is replaced by the owner row.
--
create or replace function handle_profile_deletion()
returns trigger
language plpgsql
security definer
set search_path = public
as $$
declare
  archive_user_id constant uuid := '00000000-0000-0000-0000-000000000002';
begin
  -- memberships of the deleted user that are not owner rows go away
  delete from league_members
  where user_id = old.id and role <> 'owner';

  if exists (select 1 from auth.users where id = archive_user_id) then
    perform set_config('app.archiving_profile', 'on', true);  -- transaction-local, read by handle_audit_fields
    update leagues
    set user_id = archive_user_id,
        created_by = archive_user_id,
        updated_by = archive_user_id
    where user_id = old.id;
    perform set_config('app.archiving_profile', 'off', true);

    -- owner rows follow the leagues; the archive user's stale row (if any) must not block the move
    delete from league_members
    where user_id = archive_user_id
      and league_id in (select league_id from league_members where user_id = old.id and role = 'owner');
    update league_members
    set user_id = archive_user_id
    where user_id = old.id and role = 'owner';
  end if;
  return old;
end;
$$;
comment on function handle_profile_deletion() is 'transfers ownership of leagues and owner memberships from a deleted user to the archive user; removes the other memberships of the deleted user (S54).';
