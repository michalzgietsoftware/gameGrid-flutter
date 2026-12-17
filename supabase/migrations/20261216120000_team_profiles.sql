-- migration: 20261216120000_team_profiles.sql
-- purpose: S92. Manager-owned team identity (team_profiles), team-scoped membership (team_managers, role owner or
--          manager), the per-user team limit from app_config (S91), the RLS for both tables and the triggers that
--          keep the owner row, the last owner and the public flag consistent. No change to leagues, teams or matches.
-- spec: specification/2026-12-09_1310-team-profiles-and-managers-schema.md (S92), design record S90 sections 2 to 4
-- contents:
--   1. enum team_manager_role ('owner', 'manager'); tables team_profiles and team_managers; index on team_managers(user_id)
--   2. grants (S120 rule, column-level for team_profiles writes; no grant at all on team_managers writes)
--   3. helpers: is_team_manager(team, roles), current_user_email_confirmed()
--   4. RLS policies for both tables (no insert or update policy on team_managers)
--   5. triggers: owner row on create, team limit (advisory lock), guard on update (declaration and creator fixed,
--      updated_at), last owner guard on delete, private when the last manager leaves
-- rules:
--   - every function: security definer, set search_path = '' (every name qualified); execute revoked from public,
--     trigger functions also from anon and authenticated (a trigger needs no EXECUTE at fire time)
--   - anon holds nothing on either table; authenticated holds SELECT and DELETE on both, INSERT and UPDATE on the
--     client columns of team_profiles only; no TRUNCATE, REFERENCES or TRIGGER (S120)
--   - created_by is nullable with on delete set null: a deleted account must not block on its teams (same as the
--     S86 referee fixes); the guard lets created_by become null only when the creator no longer exists in auth.users
-- rollback: drop table public.team_managers; drop table public.team_profiles; drop type public.team_manager_role;
--           drop function public.is_team_manager(uuid, public.team_manager_role[]);
--           drop function public.current_user_email_confirmed();
--           drop function public.team_profiles_add_owner(), public.team_managers_enforce_limit(),
--           public.team_profiles_guard_update(), public.team_managers_guard_delete(),
--           public.team_managers_sync_public()

--
-- 1. enum, tables, index
--
create type public.team_manager_role as enum ('owner', 'manager');

create table public.team_profiles (
  id uuid primary key default gen_random_uuid(),
  name text not null check (char_length(btrim(name)) between 2 and 80),
  city text null check (city is null or char_length(btrim(city)) between 2 and 60),
  description text null check (description is null or char_length(description) <= 2000),
  logo_url text null,
  is_public boolean not null default false,
  declaration_version text not null check (char_length(btrim(declaration_version)) > 0),
  declared_at timestamptz not null default now(),
  created_by uuid null references auth.users(id) on delete set null default auth.uid(),
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);
comment on table public.team_profiles is 'S92: manager-owned team identity, independent of leagues. A league entry (teams.team_profile_id, S94) links to it. Readable and writable by its managers only; is_public is the owner chosen default (S95 computes the effective value).';
comment on column public.team_profiles.declaration_version is 'S92: version of the text the creator accepted ("I represent this team"), e.g. team-declaration-2027-01. Fixed after creation.';
comment on column public.team_profiles.declared_at is 'S92: when the creator accepted the declaration. Fixed after creation.';
comment on column public.team_profiles.created_by is 'S92: the creator; null after the creator account was deleted (on delete set null). Fixed while the creator exists.';

alter table public.team_profiles enable row level security;

create table public.team_managers (
  team_profile_id uuid not null references public.team_profiles(id) on delete cascade,
  user_id uuid not null references auth.users(id) on delete cascade,
  role public.team_manager_role not null,
  acknowledged_public boolean not null default false,
  created_at timestamptz not null default now(),
  primary key (team_profile_id, user_id)
);
comment on table public.team_managers is 'S92: who manages a team profile and with which role (owner: creator, may delete the team; manager: may edit it). Clients read and delete; rows are inserted by the trigger on team_profiles and the limit trigger (S92), never by a client. acknowledged_public is the seen state for S95.';

create index team_managers_user_id_idx on public.team_managers (user_id);

alter table public.team_managers enable row level security;

--
-- 2. grants (S120: no TRUNCATE, REFERENCES or TRIGGER; default privileges of postgres would give arwdm)
--
revoke all on public.team_profiles from anon, authenticated;
revoke all on public.team_managers from anon, authenticated;

grant select, delete on public.team_profiles to authenticated;
grant insert (name, city, description, logo_url, is_public, declaration_version, created_by) on public.team_profiles to authenticated;
grant update (name, city, description, logo_url, is_public) on public.team_profiles to authenticated;

grant select, delete on public.team_managers to authenticated;

--
-- 3. helpers (security definer: they read team_managers and auth.users without the caller's RLS)
--
create function public.is_team_manager(p_team uuid, p_roles public.team_manager_role[] default '{owner,manager}'::public.team_manager_role[])
returns boolean
language sql
stable
security definer
set search_path = ''
as $$
  select auth.uid() is not null
    and exists (
      select 1
      from public.team_managers m
      where m.team_profile_id = p_team
        and m.user_id = auth.uid()
        and m.role = any (p_roles)
    );
$$;
comment on function public.is_team_manager(uuid, public.team_manager_role[]) is 'S92: true when auth.uid() manages the team with one of p_roles (default owner or manager). False for anon, null team or no row. Never raises; security definer so policies do not recurse into team_managers RLS.';

create function public.current_user_email_confirmed()
returns boolean
language sql
stable
security definer
set search_path = ''
as $$
  select exists (
    select 1
    from auth.users u
    where u.id = auth.uid()
      and u.email_confirmed_at is not null
  );
$$;
comment on function public.current_user_email_confirmed() is 'S92: true when the account of auth.uid() has a confirmed e-mail (read from auth.users, not from the JWT). False for anon. Security definer, search_path empty.';

revoke execute on function public.is_team_manager(uuid, public.team_manager_role[]) from public;
revoke execute on function public.current_user_email_confirmed() from public;
grant execute on function public.is_team_manager(uuid, public.team_manager_role[]) to authenticated, anon;
grant execute on function public.current_user_email_confirmed() to authenticated, anon;

--
-- 4. policies (no insert or update policy on team_managers: the triggers insert, the S95 RPC updates acknowledged_public)
--
create policy team_profiles_select on public.team_profiles
  for select
  to authenticated
  using (
    public.is_team_manager(id)
    or created_by = auth.uid()
  );

create policy team_profiles_insert on public.team_profiles
  for insert
  to authenticated
  with check (
    created_by = auth.uid()
    and public.current_user_email_confirmed()
  );

create policy team_profiles_update on public.team_profiles
  for update
  to authenticated
  using (public.is_team_manager(id))
  with check (public.is_team_manager(id));

create policy team_profiles_delete on public.team_profiles
  for delete
  to authenticated
  using (public.is_team_manager(id, '{owner}'::public.team_manager_role[]));

create policy team_managers_select on public.team_managers
  for select
  to authenticated
  using (public.is_team_manager(team_profile_id));

create policy team_managers_delete_own on public.team_managers
  for delete
  to authenticated
  using (user_id = auth.uid());

--
-- 5. triggers
--

-- 5a. the creator becomes the owner in the same transaction
create function public.team_profiles_add_owner()
returns trigger
language plpgsql
security definer
set search_path = ''
as $$
begin
  insert into public.team_managers (team_profile_id, user_id, role)
  values (new.id, new.created_by, 'owner');
  return null;
end;
$$;
comment on function public.team_profiles_add_owner() is 'S92: AFTER INSERT on team_profiles, adds the creator as owner (through the limit trigger). Security definer, search_path empty.';

create trigger trigger_team_profiles_add_owner
  after insert on public.team_profiles
  for each row execute function public.team_profiles_add_owner();

-- 5b. per-user limit (app_config max_teams_per_manager, default 3); every managed team counts (owner or manager)
create function public.team_managers_enforce_limit()
returns trigger
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_limit int;
  v_count int;
begin
  -- serialises the count and the insert per user: two concurrent creates at the limit cannot both pass
  perform pg_advisory_xact_lock(hashtextextended(new.user_id::text, 0));
  v_limit := public.app_config_int('max_teams_per_manager', 3);
  select count(*) into v_count from public.team_managers m where m.user_id = new.user_id;
  if v_count >= v_limit then
    raise exception 'team_limit_reached' using errcode = 'P0001';
  end if;
  return new;
end;
$$;
comment on function public.team_managers_enforce_limit() is 'S92: BEFORE INSERT on team_managers. Takes a transaction lock per user, then raises team_limit_reached (P0001) when the user already manages max_teams_per_manager teams (app_config_int, default 3). Security definer: app_config_int is service_role only, the owner runs it.';

create trigger trigger_team_managers_enforce_limit
  before insert on public.team_managers
  for each row execute function public.team_managers_enforce_limit();

-- 5c. declaration fields and creator are fixed; updated_at is kept current
create function public.team_profiles_guard_update()
returns trigger
language plpgsql
security definer
set search_path = ''
as $$
begin
  if new.declaration_version is distinct from old.declaration_version
     or new.declared_at is distinct from old.declared_at then
    raise exception 'team_declaration_immutable' using errcode = '42501';
  end if;
  -- created_by may become null only through on delete set null, once the creator no longer exists
  if new.created_by is distinct from old.created_by
     and not (new.created_by is null and not exists (select 1 from auth.users u where u.id = old.created_by)) then
    raise exception 'team_creator_immutable' using errcode = '42501';
  end if;
  new.updated_at := now();
  return new;
end;
$$;
comment on function public.team_profiles_guard_update() is 'S92: BEFORE UPDATE on team_profiles. Refuses changes to declaration_version, declared_at and created_by (42501); sets updated_at. Security definer, search_path empty.';

create trigger trigger_team_profiles_guard_update
  before update on public.team_profiles
  for each row execute function public.team_profiles_guard_update();

-- 5d. the last owner cannot leave; a cascade from a deleted team or account passes (the parent rows are already gone)
create function public.team_managers_guard_delete()
returns trigger
language plpgsql
security definer
set search_path = ''
as $$
begin
  if old.role = 'owner'
     and exists (select 1 from public.team_profiles tp where tp.id = old.team_profile_id)
     and exists (select 1 from auth.users u where u.id = old.user_id)
     and not exists (
       select 1
       from public.team_managers m
       where m.team_profile_id = old.team_profile_id
         and m.role = 'owner'
         and m.user_id <> old.user_id
     ) then
    raise exception 'last_team_owner' using errcode = '42501';
  end if;
  return old;
end;
$$;
comment on function public.team_managers_guard_delete() is 'S92: BEFORE DELETE on team_managers. Raises last_team_owner (42501) when the deleted row is the only owner of a team that still exists and whose account still exists. Cascades from a deleted team or account pass. Security definer, search_path empty.';

create trigger trigger_team_managers_guard_delete
  before delete on public.team_managers
  for each row execute function public.team_managers_guard_delete();

-- 5e. a team without managers is private (it stays findable by search, S90 D6 and D8)
create function public.team_managers_sync_public()
returns trigger
language plpgsql
security definer
set search_path = ''
as $$
begin
  if not exists (select 1 from public.team_managers m where m.team_profile_id = old.team_profile_id) then
    update public.team_profiles
    set is_public = false
    where id = old.team_profile_id
      and is_public;
  end if;
  return null;
end;
$$;
comment on function public.team_managers_sync_public() is 'S92: AFTER DELETE on team_managers. When the team has no managers left (account deleted, cascade), sets is_public to false. The team row stays. Security definer, search_path empty.';

create trigger trigger_team_managers_sync_public
  after delete on public.team_managers
  for each row execute function public.team_managers_sync_public();

-- trigger functions: no EXECUTE for API roles (a trigger runs them as the owner)
revoke execute on function public.team_profiles_add_owner() from public, anon, authenticated;
revoke execute on function public.team_managers_enforce_limit() from public, anon, authenticated;
revoke execute on function public.team_profiles_guard_update() from public, anon, authenticated;
revoke execute on function public.team_managers_guard_delete() from public, anon, authenticated;
revoke execute on function public.team_managers_sync_public() from public, anon, authenticated;
