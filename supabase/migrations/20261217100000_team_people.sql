-- migration: 20261217100000_team_people.sql
-- purpose: S93. Roster and staff of a team profile (team_people): enums, the row rules (roles, player fields,
--          one captain, jersey numbers unique per team), the public-display consent fields, the minor helper,
--          the roster cap (40 people per team), RLS for managers only and the triggers that keep consent,
--          team_profile_id and updated_at consistent. No change to team_profiles, team_managers, teams or leagues.
-- spec: specification/2026-12-09_1315-team-roster-schema.md (S93), design record S90 sections 7 and 8, decisions D4, D5, D9
-- contents:
--   1. enums team_role, volleyball_position, person_gender; function team_roles_distinct(team_role[]); table team_people
--   2. constraints and unique indexes (roles, player fields, one captain, jersey per team, consent fields)
--   3. helper team_person_is_minor(team_people) (security definer, reads app_config_int, S91 / S90 D5)
--   4. grants (S120 rule; column-level writes, consent_by and the keys not writable by clients)
--   5. RLS: enabled; policies for authenticated managers only (is_team_manager, S92)
--   6. triggers: consent attestation (consent_by = caller), roster cap (advisory lock, 40), guard on update
--      (team_profile_id fixed, updated_at)
-- rules:
--   - every function: security definer, set search_path = '' (every name qualified); trigger functions and
--     team_person_is_minor get no EXECUTE for PUBLIC or anon; trigger functions also none for authenticated
--   - anon holds nothing on team_people; authenticated holds SELECT and DELETE, INSERT and UPDATE on the listed
--     columns only; no TRUNCATE, REFERENCES or TRIGGER (S120)
--   - personal data (S90 section 8): only managers of the team read or write rows; public projection is S95
-- rollback: drop table public.team_people; drop function public.team_person_is_minor(public.team_people);
--           drop function public.team_roles_distinct(public.team_role[]), public.team_roles_no_null(public.team_role[]);
--           drop function public.team_people_set_consent(), public.team_people_enforce_cap(),
--           public.team_people_guard_update();
--           drop type public.team_role; drop type public.volleyball_position; drop type public.person_gender;

--
-- 1. enums, helper for the distinct rule, table
--
create type public.team_role as enum ('player', 'captain', 'head_coach', 'assistant_coach', 'statistician',
  'physiotherapist', 'doctor', 'team_manager', 'board_member', 'president');

create type public.volleyball_position as enum ('setter', 'outside_hitter', 'opposite', 'middle_blocker',
  'libero', 'defensive_specialist');

create type public.person_gender as enum ('female', 'male', 'other');

-- pure rule: no duplicate role in the array (a plain check cannot do this without a helper)
create function public.team_roles_distinct(p_roles public.team_role[])
returns boolean
language sql
immutable
set search_path = ''
as $$
  select cardinality(p_roles) = cardinality(array(select distinct unnest(p_roles)));
$$;
comment on function public.team_roles_distinct(public.team_role[]) is 'S93: true when the role array holds no duplicate. Immutable, pure, search_path empty.';

-- a NULL element makes the other checks evaluate to NULL, which a CHECK accepts: refuse NULL elements explicitly
create function public.team_roles_no_null(p_roles public.team_role[])
returns boolean
language sql
immutable
set search_path = ''
as $$
  select not exists (select 1 from unnest(p_roles) r where r is null);
$$;
comment on function public.team_roles_no_null(public.team_role[]) is 'S93: true when no element of the role array is NULL. Immutable, pure, search_path empty.';

create table public.team_people (
  id uuid primary key default gen_random_uuid(),
  team_profile_id uuid not null references public.team_profiles(id) on delete cascade,
  first_name text not null check (char_length(btrim(first_name)) between 1 and 60),
  last_name text not null check (char_length(btrim(last_name)) between 1 and 80),
  alias text null check (alias is null or char_length(btrim(alias)) between 1 and 40),
  height_cm smallint null check (height_cm is null or height_cm between 100 and 250),
  gender public.person_gender null,
  birth_year smallint null check (birth_year is null or birth_year between 1900 and 2100),
  is_minor boolean not null default false,
  roles public.team_role[] not null,
  jersey_number smallint null check (jersey_number is null or jersey_number between 0 and 99),
  position public.volleyball_position null,
  public_consent_at timestamptz null,
  public_consent_by uuid null references auth.users(id) on delete set null,
  consent_text_version text null,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  constraint team_people_roles_not_empty check (cardinality(roles) >= 1),
  constraint team_people_roles_distinct check (public.team_roles_distinct(roles)),
  constraint team_people_roles_no_null check (public.team_roles_no_null(roles)),
  constraint team_people_player_fields check (
    ('player' = any (roles)) = (jersey_number is not null and position is not null)
    and (jersey_number is null) = (position is null)),
  constraint team_people_captain_is_player check (not ('captain' = any (roles)) or 'player' = any (roles)),
  constraint team_people_consent_fields check ((public_consent_at is null) = (consent_text_version is null))
);
comment on table public.team_people is 'S93: roster and staff of a team profile (S90 sections 7 and 8). Personal data: read and written by the managers of the team only (is_team_manager); nobody else reads it, public projection is S95. Hard delete on erasure, no history table.';
comment on column public.team_people.is_minor is 'S93: checkbox, always honoured (D5). Use team_person_is_minor for the full rule (checkbox or age below app_config minor_age_threshold).';
comment on column public.team_people.birth_year is 'S93: year of birth (D5); a full birth date is never stored (S90 section 8).';
comment on column public.team_people.public_consent_by is 'S93: the account that attested the public consent; set by trigger team_people_set_consent to auth.uid(), never by the client.';
comment on column public.team_people.consent_text_version is 'S93: version of the consent text shown to the manager, required with public_consent_at.';

create unique index team_people_jersey_unique on public.team_people (team_profile_id, jersey_number)
  where jersey_number is not null;
create unique index team_people_one_captain on public.team_people (team_profile_id)
  where 'captain' = any (roles);

alter table public.team_people enable row level security;

--
-- 2. grants (S120: no TRUNCATE, REFERENCES or TRIGGER; default privileges of postgres would give arwdm)
--    public_consent_by, id, created_at and updated_at are not writable by clients; the trigger sets the consent fields
--
revoke all on public.team_people from anon, authenticated;

grant select, delete on public.team_people to authenticated;
grant insert (team_profile_id, first_name, last_name, alias, height_cm, gender, birth_year, is_minor, roles,
  jersey_number, position, public_consent_at, consent_text_version) on public.team_people to authenticated;
grant update (team_profile_id, first_name, last_name, alias, height_cm, gender, birth_year, is_minor, roles,
  jersey_number, position, public_consent_at, consent_text_version) on public.team_people to authenticated;

--
-- 3. minor helper (S90 D5): checkbox, or a birth year whose age is at or below the threshold
--    security definer: app_config_int is service_role only (S91), so the function runs as its owner.
--    Executable by authenticated only (S95 and S103 call it from definer code; the grant serves direct callers).
--
create function public.team_person_is_minor(p public.team_people)
returns boolean
language sql
stable
security definer
set search_path = ''
as $$
  select p.is_minor
    or (
      p.birth_year is not null
      and extract(year from now())::int - p.birth_year <= public.app_config_int('minor_age_threshold', 15)
    );
$$;
comment on function public.team_person_is_minor(public.team_people) is 'S93: true when the checkbox is set, or the birth year gives an age at or below app_config minor_age_threshold (default 15). A birth year alone is an approximation, so the rule uses <= (a person who may still be below the threshold counts as a minor). Stable, security definer, search_path empty. Executable by authenticated only.';

revoke execute on function public.team_person_is_minor(public.team_people) from public, anon;
grant execute on function public.team_person_is_minor(public.team_people) to authenticated;

--
-- 4. RLS: managers of the team (owner or manager, S92) read and write; nobody else
--
create policy team_people_select on public.team_people
  for select
  to authenticated
  using (public.is_team_manager(team_profile_id));

create policy team_people_insert on public.team_people
  for insert
  to authenticated
  with check (public.is_team_manager(team_profile_id));

create policy team_people_update on public.team_people
  for update
  to authenticated
  using (public.is_team_manager(team_profile_id))
  with check (public.is_team_manager(team_profile_id));

create policy team_people_delete on public.team_people
  for delete
  to authenticated
  using (public.is_team_manager(team_profile_id));

--
-- 5. triggers (security definer, search_path empty; a trigger runs as its owner, so no EXECUTE for API roles)
--

-- 5a. the attestation is stamped by the server: a new consent or a new text version sets public_consent_at to now()
--     and public_consent_by to the caller; withdrawal clears both (D9: the manager attests)
create function public.team_people_set_consent()
returns trigger
language plpgsql
security definer
set search_path = ''
as $$
begin
  if new.public_consent_at is null then
    new.public_consent_at := null;
    new.public_consent_by := null;
  elsif tg_op = 'INSERT'
     or new.public_consent_at is distinct from old.public_consent_at
     or new.consent_text_version is distinct from old.consent_text_version then
    new.public_consent_at := now();
    new.public_consent_by := auth.uid();
  end if;
  return new;
end;
$$;
comment on function public.team_people_set_consent() is 'S93: BEFORE INSERT OR UPDATE on team_people. On a new consent (insert, or a changed public_consent_at or consent_text_version) sets public_consent_at to now() and public_consent_by to auth.uid(), so a client-sent timestamp or attester is never stored; withdrawal (public_consent_at null) clears both. Security definer, search_path empty.';

create trigger trigger_team_people_set_consent
  before insert or update on public.team_people
  for each row execute function public.team_people_set_consent();

-- 5b. roster cap: 40 people per team, counted under a transaction lock per team
create function public.team_people_enforce_cap()
returns trigger
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_count int;
begin
  -- serialises concurrent inserts into the same roster: the count below sees the committed rows
  perform pg_advisory_xact_lock(hashtextextended(new.team_profile_id::text, 0));
  select count(*) into v_count from public.team_people p where p.team_profile_id = new.team_profile_id;
  if v_count >= 40 then
    raise exception 'team_roster_full' using errcode = 'P0001';
  end if;
  return new;
end;
$$;
comment on function public.team_people_enforce_cap() is 'S93: BEFORE INSERT on team_people. Takes a transaction lock per team, then raises team_roster_full (P0001) when the team already has 40 people. Security definer, search_path empty.';

create trigger trigger_team_people_enforce_cap
  before insert on public.team_people
  for each row execute function public.team_people_enforce_cap();

-- 5c. team_profile_id is fixed; updated_at is kept current
create function public.team_people_guard_update()
returns trigger
language plpgsql
security definer
set search_path = ''
as $$
begin
  if new.team_profile_id is distinct from old.team_profile_id then
    raise exception 'team_profile_immutable' using errcode = '42501';
  end if;
  new.updated_at := now();
  return new;
end;
$$;
comment on function public.team_people_guard_update() is 'S93: BEFORE UPDATE on team_people. Refuses a change of team_profile_id (42501 team_profile_immutable); sets updated_at. Security definer, search_path empty.';

create trigger trigger_team_people_guard_update
  before update on public.team_people
  for each row execute function public.team_people_guard_update();

-- trigger functions: no EXECUTE for API roles
revoke execute on function public.team_people_set_consent() from public, anon, authenticated;
revoke execute on function public.team_people_enforce_cap() from public, anon, authenticated;
revoke execute on function public.team_people_guard_update() from public, anon, authenticated;
