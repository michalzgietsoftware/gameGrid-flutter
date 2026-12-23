-- migration: 20261222190000_match_statistics.sql
-- purpose: S110 VolleyRef match access and statistics from statisticians (owner requirement C, 2026-12-09).
--          Access check for the referee app, one versioned JSON document per match and team, read rules for the
--          statistics (team statisticians, team managers, grants), grants of read access, and the statistician
--          list of upcoming matches.
-- spec: specification/2026-12-09_1420-match-statistics-and-volleyref-access.md (S110)
-- contents:
--   1. tables: match_statistics (RLS, select policy only), team_statistics_grants (RLS on, no policy)
--   2. internal helpers (no client execute): is_team_statistician, match_stats_window_open, and the read rule
--      can_view_team_statistics (authenticated only: RLS policies run as the caller)
--   3. RPCs: my_match_access, get_match_statistics, submit_match_statistics, grant_statistics_access,
--      revoke_statistics_access, list_statistics_access, my_statistician_matches
--   4. set_match_stats_status (S65 body): callers widened to the statisticians of either team; the window
--      logic moves to match_stats_window_open (same rules)
-- rules:
--   - every function: security definer, set search_path = '' (fully qualified names, as S108)
--   - execute revoked from public and anon; authenticated only where a client or an RLS policy calls it
--   - business refusals raise P0001 with the spec's code, auth refusals 42501, missing rows P0002; grant
--     refusals that are answers, not errors (user_not_found, already_has_access), return {"error": ...}
--   - no client write privilege on the new tables; S120: no TRUNCATE, REFERENCES or TRIGGER for the API roles
-- rollback: drop policy match_statistics_select on public.match_statistics; drop function the seven RPCs, the
--           three helpers and public.can_view_team_statistics(uuid, uuid); restore set_match_stats_status from
--           20261222140000_referee_result_proposals.sql; drop table public.team_statistics_grants,
--           public.match_statistics.

--
-- 1. tables
--

-- one document per match and team (the statistics of the league entry); written only by submit_match_statistics
create table public.match_statistics (
  match_id uuid not null references public.matches(id) on delete cascade,
  team_id uuid not null references public.teams(id) on delete cascade,  -- league entry, home or away
  format_version smallint not null check (format_version between 1 and 100),
  payload jsonb not null
    check (jsonb_typeof(payload) = 'object' and pg_column_size(payload) <= 262144),
  rev integer not null check (rev between 0 and 1000000),
  submitted_by uuid null references auth.users(id) on delete set null,
  updated_at timestamptz not null default now(),
  primary key (match_id, team_id)
);
comment on table public.match_statistics is 'S110: statistics of one match and league entry as one versioned JSON object (opaque to GameGrid, format owned by VolleyRef). Written by submit_match_statistics only; read through RLS (can_view_team_statistics). Deleted with the match.';
comment on column public.match_statistics.submitted_by is 'S110: the statistician who stored the row. Null after the account is deleted (set null, not a blocking foreign key; the statistics stay with the match).';

alter table public.match_statistics enable row level security;

-- access grants to read the statistics of a team (owner decision 2026-12-09): one grant per user, team and optional match
create table public.team_statistics_grants (
  id uuid primary key default gen_random_uuid(),
  team_profile_id uuid not null references public.team_profiles(id) on delete cascade,
  user_id uuid not null references auth.users(id) on delete cascade,   -- registered users only
  match_id uuid null references public.matches(id) on delete cascade,  -- null = every match of the team
  granted_by uuid null references auth.users(id) on delete set null,
  granted_at timestamptz not null default now()
);
comment on table public.team_statistics_grants is 'S110: users authorised to read the statistics of a team (all matches, or one match). Written and read by the S110 RPCs only (RLS on, no policy, no API privilege). Managers and statisticians of the team need no grant.';
comment on column public.team_statistics_grants.granted_by is 'S110: the user who granted the access. Null after that account is deleted (set null); the grant stays until revoked or the grantee goes.';

create unique index team_statistics_grants_unique_idx on public.team_statistics_grants (
  team_profile_id, user_id, coalesce(match_id, '00000000-0000-0000-0000-000000000000'::uuid));
create index team_statistics_grants_user_id_idx on public.team_statistics_grants (user_id);

alter table public.team_statistics_grants enable row level security;

-- grants: the API roles read match_statistics through RLS only; no write privilege anywhere
revoke all on public.match_statistics from anon, authenticated;
grant select on public.match_statistics to authenticated;
revoke all on public.team_statistics_grants from anon, authenticated;

--
-- 2. internal helpers and the read rule
--

-- true when auth-independent p_user is a statistician of the team profile (S108 rules: a linked statistician entry,
-- and the team has a manager). Internal: called by other security definer functions only.
create function public.is_team_statistician(p_team_profile_id uuid, p_user uuid)
returns boolean
language sql
stable
security definer
set search_path = ''
as $$
  select p_user is not null
    and p_team_profile_id is not null
    and exists (
      select 1
      from public.team_people p
      where p.team_profile_id = p_team_profile_id
        and p.user_id = p_user
        and 'statistician' = any (p.roles)
    )
    and exists (
      select 1
      from public.team_managers m
      where m.team_profile_id = p_team_profile_id
    );
$$;
comment on function public.is_team_statistician(uuid, uuid) is 'S110: true when p_user is a statistician of the team profile (S108 rules: linked statistician entry and a manager on the team). Internal; no API execute. Security definer, search_path empty.';

-- the statistics window (S65 rules, shared by set_match_stats_status and submit_match_statistics): open while the match
-- is started and not FINISHED, and for 24 hours after the match's result proposal (pending or approved) or, without one,
-- after the finish (match_result_log). Internal; the caller holds the row lock on the match.
create function public.match_stats_window_open(p_match public.matches)
returns boolean
language plpgsql
stable
security definer
set search_path = ''
as $$
declare
  v_window_start timestamptz;
begin
  if p_match.status = 'FINISHED' then
    select p.submitted_at into v_window_start
      from public.match_result_proposals p
     where p.match_id = p_match.id and p.status in ('pending', 'approved');
    if v_window_start is null then
      select max(l.changed_at) into v_window_start
        from public.match_result_log l
       where l.match_id = p_match.id and l.new_status = 'FINISHED';
    end if;
    return coalesce(v_window_start > now() - interval '24 hours', false);
  end if;
  return p_match.started_at is not null;
end;
$$;
comment on function public.match_stats_window_open(public.matches) is 'S110: the statistics window of a match (S63 and S65 rules): started and not FINISHED, or FINISHED less than 24 hours after the proposal submission (pending or approved) or the finish. False when a FINISHED match has no start point. Internal; no API execute. Security definer, search_path empty.';

-- the read rule of match_statistics (and of get_match_statistics, my_match_access): p_team_id is the home or away entry
-- of p_match_id, its profile has a statistician, a manager (owner or manager, implicit) or a grant for this match or
-- for every match. Managers and statisticians never need a grant. Null, anon and strangers are false.
create function public.can_view_team_statistics(p_match_id uuid, p_team_id uuid)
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
      join public.teams t on t.id = p_team_id and (t.id = m.home_team_id or t.id = m.away_team_id)
      where m.id = p_match_id
        and t.team_profile_id is not null
        and (
          public.is_team_statistician(t.team_profile_id, auth.uid())
          or exists (
            select 1
            from public.team_managers tm
            where tm.team_profile_id = t.team_profile_id
              and tm.user_id = auth.uid()
          )
          or exists (
            select 1
            from public.team_statistics_grants g
            where g.team_profile_id = t.team_profile_id
              and g.user_id = auth.uid()
              and (g.match_id is null or g.match_id = p_match_id)
          )
        )
    );
$$;
comment on function public.can_view_team_statistics(uuid, uuid) is 'S110: true when auth.uid() may read the statistics of p_team_id in p_match_id: statistician, manager (owner or manager) or grant (team-wide or this match) of the team profile linked to that home or away entry. False for anon and for any other team. Used by the match_statistics policy and my_match_access. Security definer, search_path empty.';

-- policy: the RLS select policy of match_statistics
create policy match_statistics_select on public.match_statistics
  for select to authenticated
  using (public.can_view_team_statistics(match_id, team_id));

revoke all on function public.is_team_statistician(uuid, uuid) from public, anon, authenticated;
revoke all on function public.match_stats_window_open(public.matches) from public, anon, authenticated;
revoke all on function public.can_view_team_statistics(uuid, uuid) from public, anon;
grant execute on function public.can_view_team_statistics(uuid, uuid) to authenticated;

--
-- 3. RPCs
--

-- 3a. what the signed-in user may do for a match (VolleyRef tabs; GameGrid enforces every write)
create function public.my_match_access(p_match_id uuid)
returns jsonb
language plpgsql
stable
security definer
set search_path = ''
as $$
declare
  v_uid uuid := auth.uid();
  v_referee_status text;
  v_view_ids jsonb;
begin
  if v_uid is null then
    raise exception 'not_authenticated' using errcode = '42501';
  end if;

  -- the caller's active assignment (one active referee per match, S63)
  select r.status::text into v_referee_status
  from public.match_referees r
  where r.match_id = p_match_id and r.referee_user_id = v_uid
    and r.status in ('pending', 'confirmed');

  select coalesce(jsonb_agg(x.team_id order by x.team_id), '[]'::jsonb) into v_view_ids
  from (
    select m.home_team_id as team_id from public.matches m where m.id = p_match_id
    union all
    select m.away_team_id from public.matches m where m.id = p_match_id
  ) x
  where public.can_view_team_statistics(p_match_id, x.team_id);

  return jsonb_build_object(
    'can_referee', coalesce(v_referee_status = 'confirmed', false),
    'can_record_stats', public.is_match_statistician(p_match_id),
    'referee_status', v_referee_status,
    'can_view_stats_team_ids', v_view_ids
  );
end;
$$;
comment on function public.my_match_access(uuid) is 'S110: {can_referee, can_record_stats, referee_status (pending, confirmed or null), can_view_stats_team_ids}. can_referee: confirmed assignment (S63); can_record_stats: statistician of the home or away team (S108); can_view_stats_team_ids: the entries whose statistics the caller may read. Strangers and unknown matches get false, null and []. Raises not_authenticated (42501) for anon. Security definer, search_path empty.';

-- 3b. read the statistics of one entry (the stored row, or null when nothing was submitted yet)
create function public.get_match_statistics(p_match_id uuid, p_team_id uuid)
returns jsonb
language plpgsql
stable
security definer
set search_path = ''
as $$
declare
  v_result jsonb;
begin
  if auth.uid() is null then
    raise exception 'not_authenticated' using errcode = '42501';
  end if;
  if not public.can_view_team_statistics(p_match_id, p_team_id) then
    raise exception 'not_authorised_for_statistics' using errcode = '42501';
  end if;

  select jsonb_build_object(
           'format_version', s.format_version,
           'rev', s.rev,
           'payload', s.payload,
           'updated_at', s.updated_at)
    into v_result
  from public.match_statistics s
  where s.match_id = p_match_id and s.team_id = p_team_id;

  return v_result;
end;
$$;
comment on function public.get_match_statistics(uuid, uuid) is 'S110: the statistics of one entry of a match as {format_version, rev, payload, updated_at}, or null when none was submitted. Raises not_authorised_for_statistics (42501) without can_view_team_statistics. Security definer, search_path empty.';

-- 3c. a statistician of the entry stores the statistics (versioned; stale revisions change nothing)
create function public.submit_match_statistics(
  p_match_id uuid,
  p_team_id uuid,
  p_format_version smallint,
  p_rev integer,
  p_payload jsonb
)
returns jsonb
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_uid uuid := auth.uid();
  v_match public.matches%rowtype;
  v_team_profile_id uuid;
  v_result jsonb;
begin
  if v_uid is null then
    raise exception 'not_authenticated' using errcode = '42501';
  end if;

  select * into v_match
  from public.matches m
  where m.id = p_match_id
  for update;
  if not found then
    raise exception 'not_match_statistician' using errcode = '42501';
  end if;

  -- the caller must be a statistician of the entry they submit for (a statistician of the other team is refused)
  select t.team_profile_id into v_team_profile_id
  from public.teams t
  where t.id = p_team_id;
  if not public.is_team_statistician(v_team_profile_id, v_uid) then
    raise exception 'not_match_statistician' using errcode = '42501';
  end if;

  if p_team_id is distinct from v_match.home_team_id and p_team_id is distinct from v_match.away_team_id then
    raise exception 'invalid_statistics_payload';
  end if;

  if v_match.started_at is null then
    raise exception 'match_not_started';
  end if;
  if not public.match_stats_window_open(v_match) then
    raise exception 'stats_window_closed';
  end if;

  if p_format_version is null or p_format_version not between 1 and 100 then
    raise exception 'invalid_statistics_payload';
  end if;
  if p_rev is null or p_rev < 0 or p_rev > 1000000 then
    raise exception 'invalid_statistics_payload';
  end if;
  if p_payload is null or jsonb_typeof(p_payload) <> 'object' or pg_column_size(p_payload) > 262144 then
    raise exception 'invalid_statistics_payload';
  end if;

  -- stored only when p_rev is higher than the stored rev (push_match_live pattern); otherwise the stored row is returned
  insert into public.match_statistics as s (match_id, team_id, format_version, payload, rev, submitted_by, updated_at)
  values (p_match_id, p_team_id, p_format_version, p_payload, p_rev, v_uid, now())
  on conflict (match_id, team_id) do update
    set format_version = excluded.format_version,
        payload = excluded.payload,
        rev = excluded.rev,
        submitted_by = excluded.submitted_by,
        updated_at = excluded.updated_at
    where s.rev < excluded.rev;

  select jsonb_build_object(
           'format_version', s.format_version,
           'rev', s.rev,
           'payload', s.payload,
           'updated_at', s.updated_at)
    into v_result
  from public.match_statistics s
  where s.match_id = p_match_id and s.team_id = p_team_id;

  return v_result;
end;
$$;
comment on function public.submit_match_statistics(uuid, uuid, smallint, integer, jsonb) is 'S110: a statistician of p_team_id stores the statistics of that entry when p_rev is higher than the stored rev; otherwise returns the stored row. Allowed from the start until the statistics window closes (24 hours after the proposal or the finish). Errors: not_authenticated and not_match_statistician (42501), match_not_started and stats_window_closed (P0001), invalid_statistics_payload (P0001: entry not in the match, format_version, rev, payload not an object or over 256 KB). Returns {format_version, rev, payload, updated_at}. Security definer, search_path empty.';

-- 3d. grant read access to a registered user (statistician of the team or its owner only)
create function public.grant_statistics_access(
  p_team_profile_id uuid,
  p_email text,
  p_match_id uuid default null
)
returns jsonb
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_uid uuid := auth.uid();
  v_email text := lower(btrim(coalesce(p_email, '')));
  v_grantee uuid;
  v_matches integer;
  v_grant_id uuid;
  v_row public.team_statistics_grants%rowtype;
begin
  if v_uid is null then
    raise exception 'not_authenticated' using errcode = '42501';
  end if;
  if not exists (select 1 from public.team_profiles tp where tp.id = p_team_profile_id) then
    raise exception 'team_profile_not_found' using errcode = 'P0002';
  end if;
  if not (
    public.is_team_statistician(p_team_profile_id, v_uid)
    or exists (
      select 1 from public.team_managers m
      where m.team_profile_id = p_team_profile_id and m.user_id = v_uid and m.role = 'owner'
    )
  ) then
    raise exception 'not_allowed' using errcode = '42501';
  end if;

  if v_email = '' then
    raise exception 'email_required' using errcode = '22023';
  end if;

  -- confirmed, not banned accounts only; the answer is the same for unknown and ambiguous addresses
  select (array_agg(u.id))[1], count(*) into v_grantee, v_matches
  from auth.users u
  where lower(u.email) = v_email
    and u.email_confirmed_at is not null
    and (u.banned_until is null or u.banned_until <= now());
  if v_matches is distinct from 1 then
    return jsonb_build_object('error', 'user_not_found');
  end if;

  if p_match_id is not null and not exists (
    select 1
    from public.matches m
    join public.teams t on t.id = m.home_team_id or t.id = m.away_team_id
    where m.id = p_match_id and t.team_profile_id = p_team_profile_id
  ) then
    raise exception 'match_not_for_team' using errcode = 'P0001';
  end if;

  if public.is_team_statistician(p_team_profile_id, v_grantee) or exists (
    select 1 from public.team_managers m
    where m.team_profile_id = p_team_profile_id and m.user_id = v_grantee
  ) then
    return jsonb_build_object('error', 'already_has_access');
  end if;

  insert into public.team_statistics_grants (team_profile_id, user_id, match_id, granted_by)
  values (p_team_profile_id, v_grantee, p_match_id, v_uid)
  on conflict do nothing
  returning id into v_grant_id;
  if v_grant_id is null then
    return jsonb_build_object('error', 'already_has_access');
  end if;

  select g.* into v_row from public.team_statistics_grants g where g.id = v_grant_id;
  return jsonb_build_object(
    'id', v_row.id,
    'team_profile_id', v_row.team_profile_id,
    'user_id', v_row.user_id,
    'match_id', v_row.match_id,
    'granted_at', v_row.granted_at,
    'display_name', (select pr.full_name from public.profiles pr where pr.id = v_row.user_id)
  );
end;
$$;
comment on function public.grant_statistics_access(uuid, text, uuid) is 'S110: a statistician of the team or its owner grants read access to a confirmed, not banned account found by exact e-mail (trimmed, case-insensitive), for every match (null) or one match of the team. Returns the grant {id, team_profile_id, user_id, match_id, granted_at, display_name} or {"error": "user_not_found"} (unknown, unconfirmed, banned or ambiguous address) or {"error": "already_has_access"} (a manager or statistician of the team, or a grant that exists). Errors: not_authenticated and not_allowed (42501), team_profile_not_found (P0002), email_required (22023), match_not_for_team (P0001). Security definer, search_path empty.';

-- 3e. revoke a grant: a statistician of the team or its owner, or the grantee for their own grant
create function public.revoke_statistics_access(p_grant_id uuid)
returns void
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_uid uuid := auth.uid();
  v_grant public.team_statistics_grants%rowtype;
begin
  if v_uid is null then
    raise exception 'not_authenticated' using errcode = '42501';
  end if;

  select * into v_grant
  from public.team_statistics_grants g
  where g.id = p_grant_id
  for update;
  if not found then
    raise exception 'grant_not_found' using errcode = 'P0002';
  end if;

  if not (
    v_grant.user_id = v_uid
    or public.is_team_statistician(v_grant.team_profile_id, v_uid)
    or exists (
      select 1 from public.team_managers m
      where m.team_profile_id = v_grant.team_profile_id and m.user_id = v_uid and m.role = 'owner'
    )
  ) then
    raise exception 'not_allowed' using errcode = '42501';
  end if;

  delete from public.team_statistics_grants g where g.id = p_grant_id;
end;
$$;
comment on function public.revoke_statistics_access(uuid) is 'S110: removes a grant. Allowed for a statistician of the team, its owner and the grantee (own grant). Errors: not_authenticated and not_allowed (42501), grant_not_found (P0002). Security definer, search_path empty.';

-- 3f. who can read the statistics of a team: the grants and the implicit readers (managers and statisticians)
create function public.list_statistics_access(p_team_profile_id uuid)
returns table (
  grant_id uuid,
  user_id uuid,
  display_name text,
  match_id uuid,
  via_role text,
  granted_at timestamptz
)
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
  if not (
    public.is_team_statistician(p_team_profile_id, v_uid)
    or exists (
      select 1 from public.team_managers m
      where m.team_profile_id = p_team_profile_id and m.user_id = v_uid
    )
  ) then
    raise exception 'not_allowed' using errcode = '42501';
  end if;

  return query
    select g.id,
           g.user_id,
           pr.full_name::text,
           g.match_id,
           null::text,
           g.granted_at
    from public.team_statistics_grants g
    left join public.profiles pr on pr.id = g.user_id
    where g.team_profile_id = p_team_profile_id

    union all

    select null::uuid,
           tm.user_id,
           pr.full_name::text,
           null::uuid,
           tm.role::text,
           null::timestamptz
    from public.team_managers tm
    left join public.profiles pr on pr.id = tm.user_id
    where tm.team_profile_id = p_team_profile_id

    union all

    select null::uuid,
           tp.user_id,
           pr.full_name::text,
           null::uuid,
           'statistician'::text,
           null::timestamptz
    from public.team_people tp
    left join public.profiles pr on pr.id = tp.user_id
    where tp.team_profile_id = p_team_profile_id
      and tp.user_id is not null
      and 'statistician' = any (tp.roles)
      and exists (select 1 from public.team_managers m where m.team_profile_id = p_team_profile_id);
end;
$$;
comment on function public.list_statistics_access(uuid) is 'S110: the grants of a team and its implicit readers (via_role owner, manager or statistician; no grant row) with display names, never e-mails. Callers: a manager or statistician of the team (42501 not_allowed otherwise). Security definer, search_path empty.';

-- 3g. the statistician''s upcoming matches for VolleyRef (not FINISHED, teams the caller is a statistician of)
create function public.my_statistician_matches()
returns table (
  match_id uuid,
  league_name text,
  home_team text,
  away_team text,
  scheduled_at timestamptz,
  status text,
  my_team_id uuid
)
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
    select m.id,
           l.name::text,
           ht.name::text,
           aw.name::text,
           m.scheduled_at,
           m.status::text,
           mt.id
    from public.matches m
    join public.leagues l on l.id = m.league_id
    join public.teams ht on ht.id = m.home_team_id
    join public.teams aw on aw.id = m.away_team_id
    join public.teams mt on mt.id = m.home_team_id or mt.id = m.away_team_id
    where m.status <> 'FINISHED'
      and public.is_team_statistician(mt.team_profile_id, v_uid)
    order by m.scheduled_at, m.id, mt.id;
end;
$$;
comment on function public.my_statistician_matches() is 'S110: the not FINISHED matches of the teams the caller is a statistician of (S108), one row per such entry: league name, both entry names, schedule, status and my_team_id. Security definer, search_path empty.';

-- 4. set_match_stats_status (S65 body, same grant): the confirmed referee or a statistician of either team.
--    search_path stays public (the S86 catalogue test pins it for the seven referee RPCs); every name is qualified.
create or replace function public.set_match_stats_status(p_match_id uuid, p_status text)
returns void
language plpgsql
security definer
set search_path = public
as $$
declare
  v_uid uuid := auth.uid();
  v_match public.matches%rowtype;
begin
  if v_uid is null then
    raise exception 'not_authenticated' using errcode = '42501';
  end if;

  select * into v_match from public.matches m where m.id = p_match_id for update;
  if not found or not (
    exists (
      select 1 from public.match_referees r
      where r.match_id = p_match_id and r.referee_user_id = v_uid and r.status = 'confirmed'
    )
    or public.is_match_statistician(p_match_id)
  ) then
    raise exception 'not_match_participant' using errcode = '42501';
  end if;

  if p_status is null or p_status not in ('recording', 'available') then
    raise exception 'invalid_stats_status';
  end if;

  -- S65 window: started and live, or within 24 hours of the proposal submission (or of the finish without one)
  if not public.match_stats_window_open(v_match) then
    raise exception 'stats_status_window_closed';
  end if;

  perform set_config('app.referee_rpc', 'on', true);
  update public.matches m set stats_status = p_status where m.id = p_match_id;
  perform set_config('app.referee_rpc', 'off', true);
end;
$$;
comment on function public.set_match_stats_status(uuid, text) is 'S110 (S63, S65 window): flags statistics as recording or available. Callers: the confirmed referee of the match or a statistician of its home or away team (S108). Errors: not_match_participant (42501) for anyone else, invalid_stats_status, stats_status_window_closed. Security definer, search_path public (S86 pin kept).';

-- grants of the RPCs: authenticated only (anon and PUBLIC refused)
revoke all on function public.my_match_access(uuid) from public, anon;
revoke all on function public.get_match_statistics(uuid, uuid) from public, anon;
revoke all on function public.submit_match_statistics(uuid, uuid, smallint, integer, jsonb) from public, anon;
revoke all on function public.grant_statistics_access(uuid, text, uuid) from public, anon;
revoke all on function public.revoke_statistics_access(uuid) from public, anon;
revoke all on function public.list_statistics_access(uuid) from public, anon;
revoke all on function public.my_statistician_matches() from public, anon;
revoke all on function public.set_match_stats_status(uuid, text) from public, anon;

grant execute on function public.my_match_access(uuid) to authenticated;
grant execute on function public.get_match_statistics(uuid, uuid) to authenticated;
grant execute on function public.submit_match_statistics(uuid, uuid, smallint, integer, jsonb) to authenticated;
grant execute on function public.grant_statistics_access(uuid, text, uuid) to authenticated;
grant execute on function public.revoke_statistics_access(uuid) to authenticated;
grant execute on function public.list_statistics_access(uuid) to authenticated;
grant execute on function public.my_statistician_matches() to authenticated;
grant execute on function public.set_match_stats_status(uuid, text) to authenticated;
