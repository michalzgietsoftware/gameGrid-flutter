-- migration: 20261217110000_team_links.sql
-- purpose: S94. A league entry (teams) may link to a team profile (S92): type-ahead search of every team profile,
--          and the two-sided link flow (design record S90 D2). A team with a manager needs a manager's acceptance;
--          a team without a manager is linked at once. Either side may unlink. Link and unlink change metadata
--          only, so they are allowed in every league status.
-- spec: specification/2026-12-09_1320-team-search-and-league-links.md (S94), design record S90 sections 1, 2, 3, 5
-- contents:
--   1. extension pg_trgm (schema extensions), GIN index team_profiles_name_trgm on lower(name)
--   2. teams.team_profile_id (nullable, on delete set null) + index
--   3. table team_link_requests (RLS select only, no write grant) + indexes (one pending per entry)
--   4. helper team_link_mail_text(text): control characters to spaces, 200 characters (worker text rule)
--   5. RPCs: search_team_profiles, request_team_link, respond_team_link, revoke_team_link_request, unlink_team
--   6. guards on teams: guard_team_league_planned is replaced (a link-only change passes in every league status,
--      through the RPC flag or the cascade of a deleted profile); new BEFORE UPDATE guard_team_profile_link refuses
--      any other change of team_profile_id (42501 team_profile_link_forbidden)
-- rules:
--   - every function: security definer (except the guards and the helper, invoker), set search_path = ''; every
--     name qualified; execute revoked from public and anon (and authenticated for the helper and the guards)
--   - RPC bypass: set_config('app.team_link_rpc', 'on', true) only around the single write, and the guard honours
--     it only for a non-client current_user (the RPC runs as the function owner, postgres)
--   - errors: raise exception '<code>' using errcode = 'P0001' (business rules), 42501 (privilege), P0002 (missing row)
--   - grants: team_link_requests gets SELECT for authenticated only; no TRUNCATE, REFERENCES or TRIGGER (S120)
-- rollback: drop function public.search_team_profiles(text, int), public.request_team_link(uuid, uuid),
--           public.respond_team_link(uuid, boolean), public.revoke_team_link_request(uuid), public.unlink_team(uuid),
--           public.guard_team_profile_link(), public.team_link_mail_text(text);
--           drop table public.team_link_requests; drop index public.teams_team_profile_id_idx;
--           alter table public.teams drop column team_profile_id; drop index public.team_profiles_name_trgm;
--           drop extension pg_trgm; restore guard_team_league_planned from 20261214140000_rls_league_members.sql

--
-- 1. extension and search index
--
create extension if not exists pg_trgm with schema extensions;

create index team_profiles_name_trgm on public.team_profiles using gin (lower(name) extensions.gin_trgm_ops);

--
-- 2. the link on the league entry
--
alter table public.teams
  add column team_profile_id uuid null references public.team_profiles(id) on delete set null;
comment on column public.teams.team_profile_id is 'S94: the team profile this league entry is linked to (accepted by a manager, or set at once when the team has no manager). Null = unlinked, the entry behaves as before. Set and cleared only by the S94 RPCs.';

create index teams_team_profile_id_idx on public.teams (team_profile_id);

--
-- 3. link requests (one row per request; clients read, RPCs write)
--
create table public.team_link_requests (
  id uuid primary key default gen_random_uuid(),
  team_id uuid not null references public.teams(id) on delete cascade,
  team_profile_id uuid not null references public.team_profiles(id) on delete cascade,
  status text not null default 'pending' check (status in ('pending', 'accepted', 'declined', 'revoked')),
  requested_by uuid null references auth.users(id) on delete set null,
  decided_by uuid null references auth.users(id) on delete set null,
  created_at timestamptz not null default now(),
  decided_at timestamptz null,
  constraint team_link_requests_decided_consistent check ((status = 'pending') = (decided_at is null))
);
comment on table public.team_link_requests is 'S94: a request to link a league entry (teams) to a team profile. Pending until a manager accepts or declines, or the league admin revokes it. Clients read it (RLS); only the RPCs write it. requested_by is null after the requester account was deleted.';

create unique index team_link_requests_one_pending on public.team_link_requests (team_id) where status = 'pending';
create index team_link_requests_team_profile_id_idx on public.team_link_requests (team_profile_id);
create index team_link_requests_team_id_idx on public.team_link_requests (team_id);

alter table public.team_link_requests enable row level security;

revoke all on public.team_link_requests from anon, authenticated;
grant select on public.team_link_requests to authenticated;

create policy team_link_requests_select on public.team_link_requests
  for select
  to authenticated
  using (
    public.is_team_manager(team_profile_id)
    or exists (
      select 1
      from public.teams t
      where t.id = team_link_requests.team_id
        and public.has_league_role(t.league_id, array['owner', 'admin']::public.league_role[])
    )
  );

--
-- 4. helper: text for the e-mail payload (control characters to a space, at most 200 characters)
--
create function public.team_link_mail_text(p_value text)
returns text
language sql
immutable
set search_path = ''
as $$
  select left(regexp_replace(coalesce(p_value, ''), '[[:cntrl:]]', ' ', 'g'), 200);
$$;
comment on function public.team_link_mail_text(text) is 'S94: payload text for team_link_requested: control characters become spaces, at most 200 characters (the worker text rule). Invoker, search_path empty.';

revoke execute on function public.team_link_mail_text(text) from public, anon, authenticated;

--
-- 5. RPCs
--

-- 5a. type-ahead search (any authenticated caller; private teams included, S90 D6)
create function public.search_team_profiles(p_query text, p_limit int default 10)
returns table (id uuid, name text, city text, logo_url text, has_manager boolean)
language plpgsql
stable
security definer
set search_path = ''
as $$
declare
  v_query text := lower(btrim(coalesce(p_query, '')));
  v_pattern text;
  v_limit int := least(greatest(coalesce(p_limit, 10), 1), 20);
begin
  if auth.uid() is null then
    raise exception 'not_authenticated' using errcode = '42501';
  end if;
  -- the 3-character rule is enforced here, not only in the client
  if char_length(v_query) < 3 then
    return;
  end if;
  -- LIKE wildcards and the escape character are literal in the user's text
  v_pattern := replace(replace(replace(v_query, '\', '\\'), '%', '\%'), '_', '\_');

  return query
    select tp.id, tp.name, tp.city, tp.logo_url,
           exists (select 1 from public.team_managers tm where tm.team_profile_id = tp.id) as has_manager
    from public.team_profiles tp
    where lower(tp.name) like '%' || v_pattern || '%' escape '\'
    order by (lower(tp.name) like v_pattern || '%' escape '\') desc,
             extensions.similarity(lower(tp.name), v_query) desc,
             tp.name
    limit v_limit;
end;
$$;
comment on function public.search_team_profiles(text, int) is 'S94: type-ahead search of team profiles by name (every team, public or private, S90 D6). Fewer than 3 trimmed characters returns no rows; limit clamped to 1..20; returns id, name, city, logo_url and has_manager only. Security definer, search_path empty.';

-- 5b. request a link (league owner or admin of the entry)
create function public.request_team_link(p_team_id uuid, p_team_profile_id uuid)
returns table (request_id uuid, status text)
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_uid uuid := auth.uid();
  v_league_id uuid;
  v_linked_profile uuid;
  v_profile_name text;
  v_league_name text;
  v_season text;
  v_request_id uuid := gen_random_uuid();
  v_status text;
  v_manager record;
begin
  if v_uid is null then
    raise exception 'not_authenticated' using errcode = '42501';
  end if;

  -- the entry is locked: two concurrent requests for one entry run one after the other
  select t.league_id, t.team_profile_id into v_league_id, v_linked_profile
  from public.teams t
  where t.id = p_team_id
  for update;
  if not found then
    raise exception 'team_not_found' using errcode = 'P0002';
  end if;

  if not public.has_league_role(v_league_id, array['owner', 'admin']::public.league_role[]) then
    raise exception 'not_league_admin' using errcode = '42501';
  end if;

  if v_linked_profile is not null then
    raise exception 'team_already_linked' using errcode = 'P0001';
  end if;

  if exists (select 1 from public.team_link_requests r where r.team_id = p_team_id and r.status = 'pending') then
    raise exception 'link_request_pending' using errcode = 'P0001';
  end if;

  select tp.name into v_profile_name
  from public.team_profiles tp
  where tp.id = p_team_profile_id;
  if not found then
    raise exception 'team_profile_not_found' using errcode = 'P0001';
  end if;

  select l.name, l.season_name into v_league_name, v_season
  from public.leagues l
  where l.id = v_league_id;

  -- a team with a manager needs that manager's acceptance; a team without one is linked at once
  if exists (select 1 from public.team_managers tm where tm.team_profile_id = p_team_profile_id) then
    v_status := 'pending';
  else
    v_status := 'accepted';
  end if;

  insert into public.team_link_requests (id, team_id, team_profile_id, status, requested_by, decided_by, decided_at)
  values (
    v_request_id,
    p_team_id,
    p_team_profile_id,
    v_status,
    v_uid,
    null,
    case when v_status = 'accepted' then now() end
  );

  if v_status = 'pending' then
    -- one outbox row per manager, in this transaction: a rollback removes the request and every mail
    for v_manager in
      select tm.user_id from public.team_managers tm where tm.team_profile_id = p_team_profile_id
    loop
      perform public.enqueue_email(
        'team_link_requested',
        v_manager.user_id,
        null::text,
        jsonb_build_object(
          'teamName', public.team_link_mail_text(v_profile_name),
          'leagueName', public.team_link_mail_text(v_league_name),
          'season', public.team_link_mail_text(v_season)
        ),
        'team_link_requested:' || v_request_id::text || ':' || v_manager.user_id::text
      );
    end loop;
  else
    perform set_config('app.team_link_rpc', 'on', true);
    update public.teams t
    set team_profile_id = p_team_profile_id
    where t.id = p_team_id;
    perform set_config('app.team_link_rpc', 'off', true);
  end if;

  return query select v_request_id, v_status;
end;
$$;
comment on function public.request_team_link(uuid, uuid) is 'S94: league owner or admin requests a link of an entry to a team profile. A team with managers: pending request and one team_link_requested mail per manager (idempotency key team_link_requested:<request id>:<user id>). A team without managers: accepted and linked at once, no mail. Errors: not_authenticated (42501), not_league_admin (42501), team_not_found (P0002), team_already_linked, link_request_pending, team_profile_not_found (P0001). Security definer, search_path empty.';

-- 5c. respond to a request (a manager of the profile)
create function public.respond_team_link(p_request_id uuid, p_accept boolean)
returns table (request_id uuid, status text)
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_uid uuid := auth.uid();
  v_req public.team_link_requests%rowtype;
  v_linked_profile uuid;
  v_new_status text;
begin
  if v_uid is null then
    raise exception 'not_authenticated' using errcode = '42501';
  end if;
  if p_accept is null then
    raise exception 'decision_required' using errcode = '22023';
  end if;

  select * into v_req
  from public.team_link_requests r
  where r.id = p_request_id
  for update;
  if not found then
    raise exception 'link_request_not_found' using errcode = 'P0002';
  end if;

  if not public.is_team_manager(v_req.team_profile_id) then
    raise exception 'not_team_manager' using errcode = '42501';
  end if;
  if v_req.status <> 'pending' then
    raise exception 'link_request_not_pending' using errcode = 'P0001';
  end if;

  if p_accept then
    -- the entry may have been linked meanwhile (another request accepted): refuse, leave the request pending
    select t.team_profile_id into v_linked_profile
    from public.teams t
    where t.id = v_req.team_id
    for update;
    if not found then
      raise exception 'team_not_found' using errcode = 'P0002';
    end if;
    if v_linked_profile is not null then
      raise exception 'team_already_linked' using errcode = 'P0001';
    end if;

    perform set_config('app.team_link_rpc', 'on', true);
    update public.teams t
    set team_profile_id = v_req.team_profile_id
    where t.id = v_req.team_id;
    perform set_config('app.team_link_rpc', 'off', true);

    v_new_status := 'accepted';
  else
    v_new_status := 'declined';
  end if;

  update public.team_link_requests r
  set status = v_new_status,
      decided_by = v_uid,
      decided_at = now()
  where r.id = p_request_id;

  return query select p_request_id, v_new_status;
end;
$$;
comment on function public.respond_team_link(uuid, boolean) is 'S94: a manager of the requested profile accepts (sets teams.team_profile_id) or declines a pending request. Errors: not_authenticated and not_team_manager (42501), link_request_not_found (P0002), link_request_not_pending and team_already_linked (P0001), decision_required (22023). Security definer, search_path empty.';

-- 5d. revoke a pending request (league owner or admin)
create function public.revoke_team_link_request(p_request_id uuid)
returns table (request_id uuid, status text)
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_uid uuid := auth.uid();
  v_req public.team_link_requests%rowtype;
  v_league_id uuid;
begin
  if v_uid is null then
    raise exception 'not_authenticated' using errcode = '42501';
  end if;

  select * into v_req
  from public.team_link_requests r
  where r.id = p_request_id
  for update;
  if not found then
    raise exception 'link_request_not_found' using errcode = 'P0002';
  end if;

  select t.league_id into v_league_id
  from public.teams t
  where t.id = v_req.team_id;

  if not public.has_league_role(v_league_id, array['owner', 'admin']::public.league_role[]) then
    raise exception 'not_league_admin' using errcode = '42501';
  end if;
  if v_req.status <> 'pending' then
    raise exception 'link_request_not_pending' using errcode = 'P0001';
  end if;

  update public.team_link_requests r
  set status = 'revoked',
      decided_by = v_uid,
      decided_at = now()
  where r.id = p_request_id;

  return query select p_request_id, 'revoked'::text;
end;
$$;
comment on function public.revoke_team_link_request(uuid) is 'S94: league owner or admin revokes a pending request (status revoked). Errors: not_authenticated and not_league_admin (42501), link_request_not_found (P0002), link_request_not_pending (P0001). Security definer, search_path empty.';

-- 5e. unlink (league owner or admin of the entry, or a manager of the linked profile)
create function public.unlink_team(p_team_id uuid)
returns void
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_uid uuid := auth.uid();
  v_league_id uuid;
  v_linked_profile uuid;
begin
  if v_uid is null then
    raise exception 'not_authenticated' using errcode = '42501';
  end if;

  select t.league_id, t.team_profile_id into v_league_id, v_linked_profile
  from public.teams t
  where t.id = p_team_id
  for update;
  if not found then
    raise exception 'team_not_found' using errcode = 'P0002';
  end if;

  if not (
    public.has_league_role(v_league_id, array['owner', 'admin']::public.league_role[])
    or public.is_team_manager(v_linked_profile)
  ) then
    raise exception 'not_allowed' using errcode = '42501';
  end if;
  if v_linked_profile is null then
    raise exception 'team_not_linked' using errcode = 'P0001';
  end if;

  perform set_config('app.team_link_rpc', 'on', true);
  update public.teams t
  set team_profile_id = null
  where t.id = p_team_id;
  perform set_config('app.team_link_rpc', 'off', true);
end;
$$;
comment on function public.unlink_team(uuid) is 'S94: unlinks an entry; allowed for the league owner or admin of the entry and for a manager of the linked profile, in every league status. Errors: not_authenticated and not_allowed (42501), team_not_found (P0002), team_not_linked (P0001). Security definer, search_path empty.';

-- execute: the five RPCs for authenticated only
revoke all on function public.search_team_profiles(text, int) from public, anon;
revoke all on function public.request_team_link(uuid, uuid) from public, anon;
revoke all on function public.respond_team_link(uuid, boolean) from public, anon;
revoke all on function public.revoke_team_link_request(uuid) from public, anon;
revoke all on function public.unlink_team(uuid) from public, anon;
grant execute on function public.search_team_profiles(text, int) to authenticated;
grant execute on function public.request_team_link(uuid, uuid) to authenticated;
grant execute on function public.respond_team_link(uuid, boolean) to authenticated;
grant execute on function public.revoke_team_link_request(uuid) to authenticated;
grant execute on function public.unlink_team(uuid) to authenticated;

--
-- 6. guards on teams
--

-- 6a. replaces the S56 guard: a link-only change passes in every league status, through the RPC flag (a non-client
--     current_user) or as the ON DELETE SET NULL cascade of a deleted profile; all other rules are unchanged
create or replace function public.guard_team_league_planned()
returns trigger
language plpgsql
set search_path = ''
as $$
declare
  v_league_id uuid;
  v_status public.league_status;
begin
  if tg_op = 'UPDATE' and new.league_id is distinct from old.league_id then
    raise exception 'team_league_immutable' using errcode = '42501';
  end if;

  -- S94: a change of team_profile_id alone is metadata. Allowed through the RPC flag, or as the cascade of a
  -- deleted profile (the profile row is already gone, so the link points nowhere).
  if tg_op = 'UPDATE'
     and new.team_profile_id is distinct from old.team_profile_id
     and (to_jsonb(new) - 'team_profile_id') = (to_jsonb(old) - 'team_profile_id')
     and (
       (coalesce(current_setting('app.team_link_rpc', true), '') = 'on'
        and current_user not in ('authenticated', 'anon'))
       or (new.team_profile_id is null
           and not exists (select 1 from public.team_profiles tp where tp.id = old.team_profile_id))
     ) then
    return new;
  end if;

  v_league_id := case when tg_op = 'DELETE' then old.league_id else new.league_id end;

  select l.status into v_status
  from public.leagues l
  where l.id = v_league_id;

  if not found then
    if tg_op = 'DELETE' then
      return old;  -- cascade from a league delete: the league row is already removed
    end if;
    raise exception 'league_not_planned' using errcode = '42501';
  end if;

  if v_status <> 'PLANNED' then
    raise exception 'league_not_planned' using errcode = '42501';
  end if;

  if tg_op = 'DELETE' then
    return old;
  end if;
  return new;
end;
$$;
comment on function public.guard_team_league_planned() is 'S56, extended S94: refuses insert, update and delete of a team unless its league is PLANNED (errcode 42501, league_not_planned), except a change of team_profile_id alone (RPC flag app.team_link_rpc for a non-client current_user, or the cascade of a deleted profile). A team may not move to another league (team_league_immutable). Invoker, search_path empty.';

-- 6b. refuses any change of team_profile_id made outside the RPCs (client update, even by the league owner)
create function public.guard_team_profile_link()
returns trigger
language plpgsql
set search_path = ''
as $$
begin
  if new.team_profile_id is distinct from old.team_profile_id then
    if coalesce(current_setting('app.team_link_rpc', true), '') = 'on'
       and current_user not in ('authenticated', 'anon') then
      return new;
    end if;
    -- ON DELETE SET NULL cascade of a deleted profile: the referenced row is gone
    if new.team_profile_id is null
       and not exists (select 1 from public.team_profiles tp where tp.id = old.team_profile_id) then
      return new;
    end if;
    raise exception 'team_profile_link_forbidden' using errcode = '42501';
  end if;
  return new;
end;
$$;
comment on function public.guard_team_profile_link() is 'S94: BEFORE UPDATE on teams. A change of team_profile_id passes only through the S94 RPCs (app.team_link_rpc = on and a non-client current_user) or as the ON DELETE SET NULL cascade; otherwise 42501 team_profile_link_forbidden. Invoker, search_path empty.';

revoke execute on function public.guard_team_profile_link() from public, anon, authenticated;

create trigger teams_guard_team_profile_link
  before update on public.teams
  for each row execute function public.guard_team_profile_link();
