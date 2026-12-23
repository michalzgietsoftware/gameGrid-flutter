-- migration: 20261222170000_statistician_role.sql
-- purpose: S108. The statistician is a system role that is derived, not stored: a user holds it while a team staff
--          entry with role statistician (team_people, S93) is linked to the user's account and the team has a manager.
--          Adds the account link on team_people, the link rules, the single-use staff link (hash only, rate limited),
--          the RPCs for both link paths, and has_capability(user, 'statistician') delegating to is_statistician.
-- spec: specification/2026-12-09_1410-statistician-role-schema.md (S108), design record S90 section 8 (account link row)
-- contents:
--   1. team_people: user_id, user_linked_at, user_declaration_version; constraints (statistician only, consistent
--      fields, one link per account and team); trigger that clears the link when the role is removed
--   2. helpers: is_statistician(uuid), is_match_statistician(uuid); has_capability replaced (same signature, grants
--      kept, statistician delegates, unknown names stay false)
--   3. tables team_staff_links (hash only, single use, 7 days) and team_staff_link_attempts (rate limit); RLS on,
--      no policy, no API privilege
--   4. RPCs: link_staff_self, create_staff_link, claim_staff_link, unlink_staff, my_staff_links
-- rules:
--   - every function: security definer, set search_path = '' (has_capability keeps search_path = public, as in S63);
--     execute revoked from public and anon; authenticated only where a client calls it; trigger function: no API role
--   - no new value in the stored enum user_capability (the statistician role is derived, see the spec Backtrack)
--   - business refusals raise P0001 with the spec's code, auth refusals 42501, missing rows P0002; the claim returns
--     {"error": ...} for an invalid token or the rate limit, so a failed attempt survives (S86 pattern)
--   - personal data (S90 section 8): the account link is never shown by a public projection; the linked user reads
--     only their own entries through my_staff_links(), with no read policy on team_people
--   - S120: no TRUNCATE, REFERENCES or TRIGGER for anon or authenticated on the new tables
-- rollback: drop function public.my_staff_links(), public.unlink_staff(uuid), public.claim_staff_link(text, text),
--           public.create_staff_link(uuid), public.link_staff_self(uuid, text), public.is_match_statistician(uuid),
--           public.team_people_clear_link();
--           restore has_capability from 20261222100000_referee_role_and_assignment_states.sql;
--           drop function public.is_statistician(uuid);
--           drop table public.team_staff_link_attempts; drop table public.team_staff_links;
--           alter table public.team_people drop constraint team_people_user_link_fields,
--             drop constraint team_people_user_link_statistician, drop constraint team_people_user_unique,
--             drop column user_declaration_version, drop column user_linked_at, drop column user_id;

--
-- 1. team_people: the account link (not writable by clients; the S108 RPCs set it)
--
alter table public.team_people
  add column user_id uuid null references auth.users(id) on delete set null,
  add column user_linked_at timestamptz null,
  add column user_declaration_version text null;

alter table public.team_people
  add constraint team_people_user_link_statistician check (user_id is null or 'statistician' = any (roles)),
  add constraint team_people_user_link_fields check (
    (user_id is null) = (user_linked_at is null)
    and (user_id is null) = (user_declaration_version is null)
    and (user_declaration_version is null or char_length(btrim(user_declaration_version)) between 1 and 64)),
  add constraint team_people_user_unique unique (team_profile_id, user_id);

comment on column public.team_people.user_id is 'S108: the account of a statistician entry (the only entry kind that may carry one). Set only by the S108 RPCs (link_staff_self, claim_staff_link), cleared by unlink_staff, by the account deletion (set null) and by team_people_clear_link when the statistician role is removed. Never writable by clients (no column grant).';
comment on column public.team_people.user_linked_at is 'S108: when the account was linked. Null exactly when user_id is null.';
comment on column public.team_people.user_declaration_version is 'S108: version of the statement the account accepted ("I am the statistician of this team"). Null exactly when user_id is null.';

-- a removed statistician role clears the link instead of failing the edit (the S93 editor only changes roles)
create function public.team_people_clear_link()
returns trigger
language plpgsql
security definer
set search_path = ''
as $$
begin
  if new.user_id is not null and not ('statistician' = any (new.roles)) then
    new.user_id := null;
    new.user_linked_at := null;
    new.user_declaration_version := null;
  end if;
  return new;
end;
$$;
comment on function public.team_people_clear_link() is 'S108: BEFORE UPDATE on team_people. When the row is linked but no longer has the statistician role, clears user_id, user_linked_at and user_declaration_version, so the update succeeds and the link is revoked at once. Security definer, search_path empty.';

create trigger trigger_team_people_clear_link
  before update on public.team_people
  for each row execute function public.team_people_clear_link();

revoke execute on function public.team_people_clear_link() from public, anon, authenticated;

--
-- 2. helpers
--

-- the statistician role of a user: a linked statistician entry whose team has at least one manager
create function public.is_statistician(p_user uuid default auth.uid())
returns boolean
language sql
stable
security definer
set search_path = ''
as $$
  select p_user is not null
    and exists (
      select 1
      from public.team_people p
      where p.user_id = p_user
        and 'statistician' = any (p.roles)
        and exists (
          select 1
          from public.team_managers m
          where m.team_profile_id = p.team_profile_id
        )
    );
$$;
comment on function public.is_statistician(uuid) is 'S108: true while p_user (default auth.uid()) is linked to a team_people entry with role statistician whose team has a manager. Computed on every call (no stored grant). False for null. Security definer, search_path empty.';

-- statistics of a match come from a statistician of the home or away team (S110 uses this as its access check)
create function public.is_match_statistician(p_match_id uuid)
returns boolean
language sql
stable
security definer
set search_path = ''
as $$
  select auth.uid() is not null
    and exists (
      select 1
      from public.matches m
      join public.teams t on t.id = m.home_team_id or t.id = m.away_team_id
      join public.team_people p on p.team_profile_id = t.team_profile_id
      where m.id = p_match_id
        and t.team_profile_id is not null
        and p.user_id = auth.uid()
        and 'statistician' = any (p.roles)
        and exists (
          select 1
          from public.team_managers tm
          where tm.team_profile_id = t.team_profile_id
        )
    );
$$;
comment on function public.is_match_statistician(uuid) is 'S108: true when auth.uid() is a statistician (is_statistician rules) of the team profile linked (teams.team_profile_id, S94) to the home or away entry of the match. False for anon, an unknown match or an unlinked entry. Security definer, search_path empty.';

-- has_capability keeps its S63 signature, grants and never-raise behaviour; only the statistician name changes
create or replace function public.has_capability(p_user uuid, p_cap text)
returns boolean
language sql
stable
security definer
set search_path = public
as $$
  select case
    when p_cap = 'statistician' then public.is_statistician(p_user)
    else exists (
      select 1 from user_capabilities uc
      where uc.user_id = p_user and uc.capability::text = p_cap
    )
  end;
$$;
comment on function has_capability(uuid, text) is 'True when the user holds the capability (S63). statistician (S108) is derived: it delegates to is_statistician and is not stored. Unknown names are false, not an error. Used by RPCs and later policies.';

revoke execute on function public.is_statistician(uuid) from public, anon;
revoke execute on function public.is_match_statistician(uuid) from public, anon;
grant execute on function public.is_statistician(uuid) to authenticated;
grant execute on function public.is_match_statistician(uuid) to authenticated;

revoke execute on function has_capability(uuid, text) from public, anon;
grant execute on function has_capability(uuid, text) to authenticated;

--
-- 3. staff links and their rate limit (RLS on, no policy, no API privilege: RPC access only)
--
create table public.team_staff_links (
  id uuid primary key default gen_random_uuid(),
  person_id uuid not null references public.team_people(id) on delete cascade,
  token_hash bytea not null unique,
  created_by uuid null references auth.users(id) on delete set null,
  created_at timestamptz not null default now(),
  expires_at timestamptz not null,
  claimed_at timestamptz null,
  claimed_by uuid null references auth.users(id) on delete set null,
  revoked_at timestamptz null,
  constraint team_staff_links_seven_days check (expires_at = created_at + interval '7 days')
);
comment on table public.team_staff_links is 'S108: single-use links that let a statistician accept a staff entry (the token is shown once, only its sha256 is stored). Written and read by the S108 RPCs only. Open means not claimed and not revoked; a new link revokes the open ones of the same entry.';

create index team_staff_links_person_id_idx on public.team_staff_links (person_id);

alter table public.team_staff_links enable row level security;

create table public.team_staff_link_attempts (
  id uuid primary key default gen_random_uuid(),
  user_id uuid not null references auth.users(id) on delete cascade,
  attempted_at timestamptz not null default now()
);
comment on table public.team_staff_link_attempts is 'S108: failed claim_staff_link attempts, used for the rate limit (5 per user per 10 minutes). Written by claim_staff_link only. No client access.';

create index team_staff_link_attempts_lookup on public.team_staff_link_attempts (user_id, attempted_at);

alter table public.team_staff_link_attempts enable row level security;

revoke all on public.team_staff_links from anon, authenticated;
revoke all on public.team_staff_link_attempts from anon, authenticated;

--
-- 4. RPCs
--

-- 4a. a manager of the team marks their own statistician entry as "this is me" (no token)
create function public.link_staff_self(p_person_id uuid, p_declaration_version text)
returns void
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_uid uuid := auth.uid();
  v_person public.team_people%rowtype;
begin
  if v_uid is null then
    raise exception 'not_authenticated' using errcode = '42501';
  end if;
  if p_declaration_version is null or char_length(btrim(p_declaration_version)) not between 1 and 64 then
    raise exception 'declaration_version_required' using errcode = '22023';
  end if;

  select * into v_person
  from public.team_people p
  where p.id = p_person_id
  for update;
  if not found then
    raise exception 'person_not_found' using errcode = 'P0002';
  end if;

  if not public.is_team_manager(v_person.team_profile_id) then
    raise exception 'not_team_manager' using errcode = '42501';
  end if;
  if not ('statistician' = any (v_person.roles)) then
    raise exception 'not_a_statistician_entry' using errcode = 'P0001';
  end if;
  if v_person.user_id is not null then
    raise exception 'already_linked' using errcode = 'P0001';
  end if;
  -- one entry per account and team (unique index on team_people)
  if exists (
    select 1 from public.team_people p
    where p.team_profile_id = v_person.team_profile_id and p.user_id = v_uid
  ) then
    raise exception 'already_linked' using errcode = 'P0001';
  end if;

  update public.team_people p
  set user_id = v_uid,
      user_linked_at = now(),
      user_declaration_version = p_declaration_version
  where p.id = p_person_id;
end;
$$;
comment on function public.link_staff_self(uuid, text) is 'S108: a manager of the team links their own account to a statistician entry (declaration version recorded). Errors: not_authenticated and not_team_manager (42501), declaration_version_required (22023), person_not_found (P0002), not_a_statistician_entry and already_linked (P0001). Security definer, search_path empty.';

-- 4b. a manager creates a single-use link for a statistician entry; open links of the entry are revoked first
create function public.create_staff_link(p_person_id uuid)
returns jsonb
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_uid uuid := auth.uid();
  v_person public.team_people%rowtype;
  v_token text := encode(extensions.gen_random_bytes(24), 'hex');
  v_expires timestamptz := now() + interval '7 days';
begin
  if v_uid is null then
    raise exception 'not_authenticated' using errcode = '42501';
  end if;

  select * into v_person
  from public.team_people p
  where p.id = p_person_id
  for update;
  if not found then
    raise exception 'person_not_found' using errcode = 'P0002';
  end if;

  if not public.is_team_manager(v_person.team_profile_id) then
    raise exception 'not_team_manager' using errcode = '42501';
  end if;
  if not ('statistician' = any (v_person.roles)) then
    raise exception 'not_a_statistician_entry' using errcode = 'P0001';
  end if;
  if v_person.user_id is not null then
    raise exception 'already_linked' using errcode = 'P0001';
  end if;

  update public.team_staff_links l
  set revoked_at = now()
  where l.person_id = p_person_id
    and l.claimed_at is null
    and l.revoked_at is null;

  insert into public.team_staff_links (person_id, token_hash, created_by, created_at, expires_at)
  values (
    p_person_id,
    extensions.digest(convert_to(v_token, 'UTF8'), 'sha256'),
    v_uid,
    now(),
    v_expires
  );

  return jsonb_build_object('token', v_token, 'expires_at', v_expires);
end;
$$;
comment on function public.create_staff_link(uuid) is 'S108: a manager creates a single-use staff link (7 days) for a statistician entry and gets {token, expires_at} once; only the sha256 is stored. Open links of the entry are revoked. Errors: not_authenticated and not_team_manager (42501), person_not_found (P0002), not_a_statistician_entry and already_linked (P0001). Security definer, search_path empty.';

-- 4c. the statistician accepts a link while signed in. Invalid or expired tokens and a missing role return
--     {"error": "invalid_or_expired_claim"} and record an attempt; more than 5 failed attempts in 10 minutes return
--     {"error": "rate_limited"} without recording. A valid token for an entry that already has an account raises.
create function public.claim_staff_link(p_token text, p_declaration_version text)
returns jsonb
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_uid uuid := auth.uid();
  v_link public.team_staff_links%rowtype;
  v_person public.team_people%rowtype;
  v_hash bytea;
  v_valid boolean;
  v_failures integer;
  v_team_name text;
begin
  if v_uid is null then
    raise exception 'not_authenticated' using errcode = '42501';
  end if;
  if p_declaration_version is null or char_length(btrim(p_declaration_version)) not between 1 and 64 then
    raise exception 'declaration_version_required' using errcode = '22023';
  end if;

  -- opportunistic cleanup of old attempts
  delete from public.team_staff_link_attempts a where a.attempted_at < now() - interval '1 hour';

  select count(*) into v_failures
  from public.team_staff_link_attempts a
  where a.user_id = v_uid and a.attempted_at > now() - interval '10 minutes';
  if v_failures >= 5 then
    return jsonb_build_object('error', 'rate_limited');
  end if;

  v_hash := extensions.digest(convert_to(coalesce(p_token, ''), 'UTF8'), 'sha256');

  select * into v_link
  from public.team_staff_links l
  where l.token_hash = v_hash
  for update;
  v_valid := found
    and v_link.claimed_at is null
    and v_link.revoked_at is null
    and v_link.expires_at > now();

  if v_valid then
    select * into v_person
    from public.team_people p
    where p.id = v_link.person_id
    for update;
    v_valid := found and 'statistician' = any (v_person.roles);
  end if;

  if not v_valid then
    insert into public.team_staff_link_attempts (user_id) values (v_uid);
    return jsonb_build_object('error', 'invalid_or_expired_claim');
  end if;

  if v_person.user_id is not null then
    raise exception 'already_linked' using errcode = 'P0001';
  end if;
  if exists (
    select 1 from public.team_people p
    where p.team_profile_id = v_person.team_profile_id and p.user_id = v_uid
  ) then
    raise exception 'already_linked' using errcode = 'P0001';
  end if;

  update public.team_people p
  set user_id = v_uid,
      user_linked_at = now(),
      user_declaration_version = p_declaration_version
  where p.id = v_person.id;

  update public.team_staff_links l
  set claimed_at = now(),
      claimed_by = v_uid
  where l.id = v_link.id;

  update public.team_staff_links l
  set revoked_at = now()
  where l.person_id = v_person.id
    and l.claimed_at is null
    and l.revoked_at is null;

  select tp.name into v_team_name
  from public.team_profiles tp
  where tp.id = v_person.team_profile_id;

  return jsonb_build_object('team_name', v_team_name);
end;
$$;
comment on function public.claim_staff_link(text, text) is 'S108: signed-in user accepts a staff link: the entry is linked to the caller (single use, 7 days, hash lookup). Returns {"team_name": ...}, {"error": "invalid_or_expired_claim"} for an invalid, used, revoked or expired token or an entry without the statistician role (attempt recorded), or {"error": "rate_limited"} after 5 failed attempts in 10 minutes. Raises not_authenticated and declaration_version_required, and already_linked (P0001) when the entry or the team already has this account. Security definer, search_path empty.';

-- 4d. unlink: a manager of the team or the linked account itself
create function public.unlink_staff(p_person_id uuid)
returns void
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_uid uuid := auth.uid();
  v_person public.team_people%rowtype;
begin
  if v_uid is null then
    raise exception 'not_authenticated' using errcode = '42501';
  end if;

  select * into v_person
  from public.team_people p
  where p.id = p_person_id
  for update;
  if not found then
    raise exception 'person_not_found' using errcode = 'P0002';
  end if;

  if not (v_person.user_id = v_uid or public.is_team_manager(v_person.team_profile_id)) then
    raise exception 'not_allowed' using errcode = '42501';
  end if;
  if v_person.user_id is null then
    raise exception 'not_linked' using errcode = 'P0001';
  end if;

  update public.team_people p
  set user_id = null,
      user_linked_at = null,
      user_declaration_version = null
  where p.id = p_person_id;
end;
$$;
comment on function public.unlink_staff(uuid) is 'S108: unlinks a statistician entry; allowed for a manager of the team and for the linked account. Errors: not_authenticated and not_allowed (42501), person_not_found (P0002), not_linked (P0001). Security definer, search_path empty.';

-- 4e. the caller reads their own links (no read policy on team_people is opened for them)
create function public.my_staff_links()
returns table (person_id uuid, team_profile_id uuid, team_name text, user_linked_at timestamptz, is_active boolean)
language plpgsql
stable
security definer
set search_path = ''
as $$
declare
  v_uid uuid := auth.uid();
begin
  if v_uid is null then
    raise exception 'not_authenticated' using errcode = '42501';
  end if;

  return query
    select p.id,
           p.team_profile_id,
           tp.name,
           p.user_linked_at,
           exists (select 1 from public.team_managers m where m.team_profile_id = p.team_profile_id)
    from public.team_people p
    join public.team_profiles tp on tp.id = p.team_profile_id
    where p.user_id = v_uid
      and 'statistician' = any (p.roles)
    order by p.user_linked_at, p.id;
end;
$$;
comment on function public.my_staff_links() is 'S108: the caller''s own statistician links: entry id, team profile id and name, link time, and is_active (the team has a manager). Returns no other roster data. Security definer, search_path empty.';

revoke all on function public.link_staff_self(uuid, text) from public, anon;
revoke all on function public.create_staff_link(uuid) from public, anon;
revoke all on function public.claim_staff_link(text, text) from public, anon;
revoke all on function public.unlink_staff(uuid) from public, anon;
revoke all on function public.my_staff_links() from public, anon;
grant execute on function public.link_staff_self(uuid, text) to authenticated;
grant execute on function public.create_staff_link(uuid) to authenticated;
grant execute on function public.claim_staff_link(text, text) to authenticated;
grant execute on function public.unlink_staff(uuid) to authenticated;
grant execute on function public.my_staff_links() to authenticated;
