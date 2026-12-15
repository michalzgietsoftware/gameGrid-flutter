-- migration: 20261214140100_harden_league_rpcs.sql
-- purpose: S56 slice B. The five league RPCs that checked ownership by leagues.user_id (or not at all)
--          check the league role (owner or admin, league_members, S55 helpers) instead.
-- spec: specification/2026-12-06_1335-rls-policies-rewrite.md (S56), docs/rbac.md (permission matrix)
-- contents (CREATE OR REPLACE, same signature, return type, volatility, security mode, search_path and grants;
--           only the authorization part changes, the rest of each body is copied unchanged):
--   - generate_league_schedule(uuid, jsonb): SECURITY INVOKER. role check before the inner exception handler
--   - transition_league_status_safe(uuid, integer, league_status, timestamptz): SECURITY INVOKER. role check first
--   - anonymize_team(uuid): SECURITY INVOKER. role check on the team's league
--   - abort_live_match(uuid) and create_referee_invite(uuid): SECURITY DEFINER. the match lookup requires
--     owner or admin of the match's league instead of leagues.user_id = auth.uid()
-- rules:
--   - a refusal raises 42501 'not_league_admin' (the two referee RPCs keep 'not_league_owner', the text the
--     Dart client and the referee tests already expect)
--   - has_league_role never raises and is false for anon (auth.uid() is null), so anon gets the same 42501
--   - leagues.user_id no longer appears in these five functions
--   - no policy, table or other function changes in this migration
-- rollback: the previous definitions are in the S56 rollback SQL (attached to the PR description)

--
-- 1. generate_league_schedule: owner or admin only. The check is outside the inner exception handler, so a
--    refusal is raised to the caller and not reported as success = false.
--
create or replace function generate_league_schedule(
  p_league_id uuid,
  p_matches jsonb
)
returns table(success boolean, matches_created integer, error_message text)
language plpgsql
set search_path = public
as $$
declare
  v_inserted_count integer;
begin
  if not public.has_league_role(p_league_id, array['owner', 'admin']::public.league_role[]) then
    raise exception 'not_league_admin' using errcode = '42501';
  end if;

  begin
    delete from matches
    where league_id = p_league_id
      and status = 'SCHEDULED';

    insert into matches (league_id, home_team_id, away_team_id, scheduled_at, status)
    select
      p_league_id,
      (m->>'home_team_id')::uuid,
      (m->>'away_team_id')::uuid,
      (m->>'scheduled_at')::timestamp with time zone,
      'SCHEDULED'::match_status
    from jsonb_array_elements(p_matches) as m;

    get diagnostics v_inserted_count = row_count;

    return query select true, v_inserted_count, null::text;
  exception when others then
    -- the inner block is rolled back as a unit; report the error to the caller
    return query select false, 0::integer, sqlerrm;
  end;
end;
$$;

--
-- 2. transition_league_status_safe: owner or admin only, checked before the row is read or locked.
--    A non-member used to get success = true with a NULL version when the update matched no row; now it raises.
--
create or replace function transition_league_status_safe(
  p_league_id uuid,
  p_expected_version integer,
  p_new_status league_status,
  p_finished_at timestamp with time zone default null
)
returns table(success boolean, new_version integer, error_message text)
language plpgsql
set search_path = public
as $$
declare
  v_current_version integer;
  v_current_status league_status;
  v_new_version integer;
begin
  if not public.has_league_role(p_league_id, array['owner', 'admin']::public.league_role[]) then
    raise exception 'not_league_admin' using errcode = '42501';
  end if;

  select version, status into v_current_version, v_current_status
  from leagues
  where id = p_league_id
  for update;

  if not found then
    return query select false, 0, 'League not found'::text;
    return;
  end if;

  if v_current_version != p_expected_version then
    return query select false, v_current_version, 'Version mismatch - league was updated by another process'::text;
    return;
  end if;

  if v_current_status = p_new_status then
    return query select false, v_current_version, 'League is already in target status'::text;
    return;
  end if;

  if (v_current_status = 'STARTED' and p_new_status = 'PLANNED') or
     (v_current_status = 'FINISHED' and p_new_status in ('PLANNED', 'STARTED')) then
    return query select false, v_current_version, 'Invalid status transition - cannot move backward'::text;
    return;
  end if;

  update leagues
  set
    status = p_new_status,
    finished_at = case when p_new_status = 'FINISHED' then coalesce(p_finished_at, now()) else finished_at end,
    updated_at = now()
  where id = p_league_id
  returning version into v_new_version;

  return query select true, v_new_version, null::text;
end;
$$;

--
-- 3. anonymize_team: owner or admin of the team's league. A team that does not exist is refused the same way.
--
create or replace function anonymize_team(team_id uuid) returns void
language plpgsql
set search_path = public
as $$
declare
  v_league_id uuid;
begin
  select t.league_id into v_league_id
  from teams t
  where t.id = team_id;

  if not public.has_league_role(v_league_id, array['owner', 'admin']::public.league_role[]) then
    raise exception 'not_league_admin' using errcode = '42501';
  end if;

  update teams
  set name = 'Team_' || team_id,
      logo_url = null
  where id = team_id;
end;
$$;

--
-- 4. create_referee_invite: owner or admin of the match's league (SECURITY DEFINER, same error text as before).
--
create or replace function create_referee_invite(p_match_id uuid)
returns jsonb
language plpgsql
security definer
set search_path = public
as $$
declare
  v_uid uuid := auth.uid();
  v_match matches%rowtype;
  v_token text;
  v_expires timestamptz;
begin
  if v_uid is null then
    raise exception 'not_authenticated' using errcode = '42501';
  end if;

  select m.* into v_match
  from matches m
  where m.id = p_match_id
    and public.has_league_role(m.league_id, array['owner', 'admin']::public.league_role[])
  for update of m;
  if not found then
    raise exception 'not_league_owner' using errcode = '42501';
  end if;

  if v_match.status = 'FINISHED' then
    raise exception 'match_finished';
  end if;
  if v_match.started_at is not null then
    raise exception 'match_already_started';
  end if;

  -- older open invites of this match stop working when a new one is issued
  update match_referee_invites
  set revoked_at = now()
  where match_id = p_match_id and revoked_at is null and claimed_at is null;

  -- 16 random bytes, base64url without padding (22 characters)
  v_token := translate(rtrim(encode(extensions.gen_random_bytes(16), 'base64'), '='), '+/', '-_');

  -- TTL: until scheduled_at + 6 h, at most 24 h from now, at least 30 minutes from now
  v_expires := greatest(
    least(v_match.scheduled_at + interval '6 hours', now() + interval '24 hours'),
    now() + interval '30 minutes'
  );

  insert into match_referee_invites (match_id, token_hash, created_by, expires_at)
  values (p_match_id, extensions.digest(convert_to(v_token, 'UTF8'), 'sha256'), v_uid, v_expires);

  return jsonb_build_object('token', v_token, 'expires_at', v_expires);
end;
$$;

--
-- 5. abort_live_match: owner or admin of the match's league (SECURITY DEFINER, same error text as before).
--
create or replace function abort_live_match(p_match_id uuid)
returns void
language plpgsql
security definer
set search_path = public
as $$
declare
  v_uid uuid := auth.uid();
  v_match matches%rowtype;
begin
  if v_uid is null then
    raise exception 'not_authenticated' using errcode = '42501';
  end if;

  select m.* into v_match
  from matches m
  where m.id = p_match_id
    and public.has_league_role(m.league_id, array['owner', 'admin']::public.league_role[])
  for update of m;
  if not found then
    raise exception 'not_league_owner' using errcode = '42501';
  end if;

  if v_match.status = 'FINISHED' then
    raise exception 'match_finished';
  end if;
  if v_match.started_at is null then
    raise exception 'match_not_started';
  end if;

  perform set_config('app.referee_rpc', 'on', true);
  update matches
  set started_at = null,
      started_by = null,
      stats_status = 'none'
  where id = p_match_id;
  perform set_config('app.referee_rpc', 'off', true);

  delete from match_live where match_id = p_match_id;
  delete from match_referees where match_id = p_match_id;
  update match_referee_invites
  set revoked_at = now()
  where match_id = p_match_id and revoked_at is null and claimed_at is null;
end;
$$;
