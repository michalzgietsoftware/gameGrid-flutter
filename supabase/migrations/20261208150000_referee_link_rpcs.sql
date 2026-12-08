-- migration: 20261208150000_referee_link_rpcs.sql
-- purpose: S86 slice A1b (RPCs), spec specification/2026-12-08_0950-referee-app-link-contract.md
--          sections 4 (transitions), 5 (RPCs), security; deviations are in the spec's Backtrack.
-- contents:
--   - match_referee_claim_attempts: failed claim attempts (rate limit), RLS on, no policy, no client privilege
--   - referee_json_int_in_range: internal range check for the live payload (not callable by clients)
--   - seven RPCs: create_referee_invite, claim_match_referee, start_match, push_match_live,
--     submit_match_result, set_match_stats_status, abort_live_match
-- rules:
--   - every RPC: security definer, search_path = public, revoke from public and anon, execute for authenticated,
--     auth.uid() checked first, ownership or assignment re-checked on the match row locked for update
--   - writes to matches are wrapped in set_config('app.referee_rpc', 'on') / 'off' (transaction-local) so the
--     lock trigger guard_live_match (A1a) accepts them and nothing else
--   - no dynamic SQL; pgcrypto lives in schema extensions (Supabase), so it is called with its schema
-- The applied migrations are not edited.

--
-- claim attempts: failed claims per user and match (rate limit). Written by claim_match_referee only.
--
create table match_referee_claim_attempts (
  id           uuid primary key default gen_random_uuid(),
  user_id      uuid not null references auth.users(id) on delete cascade,
  match_id     uuid not null references matches(id) on delete cascade,
  attempted_at timestamptz not null default now()
);
comment on table match_referee_claim_attempts is 'Failed claim_match_referee attempts (S86), used for the rate limit (5 per user and match per 10 minutes). No client access.';

create index idx_match_referee_claim_attempts_lookup on match_referee_claim_attempts(user_id, match_id, attempted_at);

alter table match_referee_claim_attempts enable row level security;
revoke all on match_referee_claim_attempts from anon, authenticated;

--
-- range check for one JSON number of the live payload: an integer between p_min and p_max.
-- Not an RPC: clients get no execute privilege; the RPCs call it as the function owner.
--
create function referee_json_int_in_range(p_value jsonb, p_min integer, p_max integer)
returns boolean
language plpgsql
immutable
set search_path = public
as $$
begin
  if p_value is null or jsonb_typeof(p_value) <> 'number' then
    return false;
  end if;
  if (p_value #>> '{}') !~ '^-?[0-9]{1,3}$' then
    return false;
  end if;
  return (p_value #>> '{}')::integer between p_min and p_max;
end;
$$;
comment on function referee_json_int_in_range(jsonb, integer, integer) is 'True when the JSON value is an integer (at most 3 digits) between p_min and p_max. Used by push_match_live only.';

revoke execute on function referee_json_int_in_range(jsonb, integer, integer) from public, anon, authenticated;

--
-- create_referee_invite: league owner issues a claim token for a match that has not started.
-- Returns the plain token once; only its sha256 is stored.
--
create function create_referee_invite(p_match_id uuid)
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
  join leagues l on l.id = m.league_id
  where m.id = p_match_id and l.user_id = v_uid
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
comment on function create_referee_invite(uuid) is 'League owner: issues a referee claim token (returned once, sha256 stored) for a match that has not started. Revokes older open invites of the match.';

--
-- claim_match_referee: a signed-in user claims the match with the token from the owner's referee QR.
-- An invalid, expired, revoked, already claimed or wrong token returns {"error":"invalid_or_expired_claim"}.
-- That return (not a raise) is deliberate: a raise would roll back the attempt that the rate limit counts.
-- Rate limit: after 5 failed attempts by one user on one match within 10 minutes, the call raises claim_rate_limited.
--
create function claim_match_referee(p_match_id uuid, p_token text)
returns jsonb
language plpgsql
security definer
set search_path = public
as $$
declare
  v_uid uuid := auth.uid();
  v_match matches%rowtype;
  v_invite match_referee_invites%rowtype;
  v_hash bytea;
  v_failures integer;
  v_valid boolean := false;
  v_header jsonb;
begin
  if v_uid is null then
    raise exception 'not_authenticated' using errcode = '42501';
  end if;

  -- opportunistic cleanup of old attempts
  delete from match_referee_claim_attempts where attempted_at < now() - interval '1 hour';

  -- the match row lock serialises claims of one match (one active referee)
  select * into v_match from matches where id = p_match_id for update;
  if not found then
    return jsonb_build_object('error', 'invalid_or_expired_claim');
  end if;

  select count(*) into v_failures
  from match_referee_claim_attempts
  where user_id = v_uid and match_id = p_match_id and attempted_at > now() - interval '10 minutes';
  if v_failures >= 5 then
    raise exception 'claim_rate_limited';
  end if;

  v_hash := extensions.digest(convert_to(coalesce(p_token, ''), 'UTF8'), 'sha256');
  select * into v_invite
  from match_referee_invites
  where token_hash = v_hash and match_id = p_match_id;

  if found and v_invite.revoked_at is null then
    if v_invite.claimed_at is not null then
      -- single use; the same user may repeat the claim while still assigned (idempotent)
      v_valid := v_invite.claimed_by = v_uid
                 and exists (select 1 from match_referees
                             where match_id = p_match_id and referee_user_id = v_uid);
    else
      v_valid := v_invite.expires_at > now();
    end if;
  end if;

  if not v_valid then
    insert into match_referee_claim_attempts (user_id, match_id) values (v_uid, p_match_id);
    return jsonb_build_object('error', 'invalid_or_expired_claim');
  end if;

  if v_invite.claimed_at is null then
    if v_match.status = 'FINISHED' then
      raise exception 'match_finished';
    end if;
    if exists (select 1 from match_referees
               where match_id = p_match_id and referee_user_id <> v_uid) then
      raise exception 'match_already_has_referee';
    end if;

    insert into match_referees (match_id, referee_user_id, assigned_by, source)
    values (p_match_id, v_uid, v_invite.created_by, 'qr_claim')
    on conflict (match_id, referee_user_id) do nothing;

    update match_referee_invites
    set claimed_by = v_uid, claimed_at = now()
    where id = v_invite.id;
  end if;

  select jsonb_build_object(
    'match_id', m.id,
    'league_id', l.id,
    'league_name', l.name,
    'scheduled_at', m.scheduled_at,
    'home', jsonb_build_object('id', th.id, 'name', th.name),
    'away', jsonb_build_object('id', ta.id, 'name', ta.name),
    'status', m.status
  ) into v_header
  from matches m
  join leagues l on l.id = m.league_id
  join teams th on th.id = m.home_team_id
  join teams ta on ta.id = m.away_team_id
  where m.id = p_match_id;

  return v_header;
end;
$$;
comment on function claim_match_referee(uuid, text) is 'Any signed-in user: claims the match with a referee token (single use, 30 min to 24 h TTL). Returns the match header, or {"error":"invalid_or_expired_claim"} for any invalid token. Raises match_already_has_referee, match_finished, claim_rate_limited.';

--
-- start_match: the assigned referee starts a scheduled match. Creates match_live at rev 0.
--
create function start_match(p_match_id uuid, p_home_is_team_a boolean)
returns jsonb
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

  select * into v_match from matches where id = p_match_id for update;
  if not found or not exists (
    select 1 from match_referees where match_id = p_match_id and referee_user_id = v_uid
  ) then
    raise exception 'not_match_referee' using errcode = '42501';
  end if;

  if v_match.status = 'FINISHED' then
    raise exception 'match_finished';
  end if;
  if v_match.started_at is not null then
    raise exception 'match_already_started';
  end if;
  if p_home_is_team_a is null then
    raise exception 'invalid_live_payload';
  end if;

  perform set_config('app.referee_rpc', 'on', true);
  update matches set started_at = now(), started_by = v_uid where id = p_match_id;
  perform set_config('app.referee_rpc', 'off', true);

  insert into match_live (
    match_id, rev, home_is_team_a, current_set, home_points, away_points,
    home_sets, away_sets, completed_sets, serving, updated_by
  ) values (
    p_match_id, 0, p_home_is_team_a, 1, 0, 0, 0, 0, '[]'::jsonb, null, v_uid
  );

  return (select to_jsonb(ml) from match_live ml where ml.match_id = p_match_id);
end;
$$;
comment on function start_match(uuid, boolean) is 'Assigned referee: starts a scheduled match (sets started_at, creates match_live rev 0). Returns the live row.';

--
-- push_match_live: the assigned referee pushes the live state. Only a higher rev is stored;
-- a stale or equal rev returns the stored row unchanged (retries after reconnect are safe).
--
create function push_match_live(p_match_id uuid, p_rev integer, p_live jsonb)
returns jsonb
language plpgsql
security definer
set search_path = public
as $$
declare
  v_uid uuid := auth.uid();
  v_match matches%rowtype;
  v_serving text;
  v_sets jsonb;
  v_set jsonb;
begin
  if v_uid is null then
    raise exception 'not_authenticated' using errcode = '42501';
  end if;

  select * into v_match from matches where id = p_match_id for update;
  if not found or not exists (
    select 1 from match_referees where match_id = p_match_id and referee_user_id = v_uid
  ) then
    raise exception 'not_match_referee' using errcode = '42501';
  end if;

  if v_match.status = 'FINISHED' then
    raise exception 'match_finished';
  end if;
  if v_match.started_at is null then
    raise exception 'match_not_started';
  end if;

  -- payload validation (every range, the shape of completed_sets, serving)
  if p_rev is null or p_rev < 0 then
    raise exception 'invalid_live_payload';
  end if;
  if p_live is null or jsonb_typeof(p_live) <> 'object' then
    raise exception 'invalid_live_payload';
  end if;
  if not (referee_json_int_in_range(p_live -> 'current_set', 1, 5)
          and referee_json_int_in_range(p_live -> 'home_points', 0, 99)
          and referee_json_int_in_range(p_live -> 'away_points', 0, 99)
          and referee_json_int_in_range(p_live -> 'home_sets', 0, 3)
          and referee_json_int_in_range(p_live -> 'away_sets', 0, 3)) then
    raise exception 'invalid_live_payload';
  end if;

  v_serving := p_live ->> 'serving';
  if v_serving is not null and v_serving not in ('home', 'away') then
    raise exception 'invalid_live_payload';
  end if;

  v_sets := p_live -> 'completed_sets';
  if v_sets is null or jsonb_typeof(v_sets) <> 'array' or jsonb_array_length(v_sets) > 5 then
    raise exception 'invalid_live_payload';
  end if;
  for v_set in select value from jsonb_array_elements(v_sets)
  loop
    if jsonb_typeof(v_set) <> 'object'
       or not (v_set ? 'home' and v_set ? 'away')
       or (select count(*) from jsonb_object_keys(v_set)) <> 2
       or not referee_json_int_in_range(v_set -> 'home', 0, 99)
       or not referee_json_int_in_range(v_set -> 'away', 0, 99) then
      raise exception 'invalid_live_payload';
    end if;
  end loop;

  -- the row is created by start_match, so only an update can happen here
  update match_live
  set rev = p_rev,
      current_set = (p_live ->> 'current_set')::smallint,
      home_points = (p_live ->> 'home_points')::smallint,
      away_points = (p_live ->> 'away_points')::smallint,
      home_sets = (p_live ->> 'home_sets')::smallint,
      away_sets = (p_live ->> 'away_sets')::smallint,
      completed_sets = v_sets,
      serving = v_serving,
      updated_at = now(),
      updated_by = v_uid
  where match_id = p_match_id and rev < p_rev;

  return (select to_jsonb(ml) from match_live ml where ml.match_id = p_match_id);
end;
$$;
comment on function push_match_live(uuid, integer, jsonb) is 'Assigned referee: stores the live state when p_rev is higher than the stored rev, otherwise returns the stored row. Raises invalid_live_payload for out-of-range or malformed values.';

--
-- submit_match_result: the assigned referee finishes the match (write-once). Goes through the normal
-- UPDATE path, so validate_set_scores, match_result_log (changed_by = referee) and the league
-- status trigger run as for an owner entry. Then match_live is removed.
--
create function submit_match_result(
  p_match_id uuid,
  p_home_score smallint,
  p_away_score smallint,
  p_set_scores jsonb
)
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

  select * into v_match from matches where id = p_match_id for update;
  if not found or not exists (
    select 1 from match_referees where match_id = p_match_id and referee_user_id = v_uid
  ) then
    raise exception 'not_match_referee' using errcode = '42501';
  end if;

  if v_match.status = 'FINISHED' then
    raise exception 'match_finished';
  end if;
  if v_match.started_at is null then
    raise exception 'match_not_started';
  end if;
  if p_home_score is null or p_away_score is null or p_set_scores is null then
    raise exception 'invalid_result';
  end if;

  perform set_config('app.referee_rpc', 'on', true);
  update matches
  set status = 'FINISHED',
      home_score = p_home_score,
      away_score = p_away_score,
      set_scores = p_set_scores
  where id = p_match_id;
  perform set_config('app.referee_rpc', 'off', true);

  delete from match_live where match_id = p_match_id;
end;
$$;
comment on function submit_match_result(uuid, smallint, smallint, jsonb) is 'Assigned referee: write-once final result of a started match. Validated by validate_set_scores; removes match_live.';

--
-- set_match_stats_status: flag only (none is set by abort). Allowed while the match is live, or
-- within 24 hours after its last transition to FINISHED (match_result_log.changed_at, the log has no
-- finish column on matches).
--
create function set_match_stats_status(p_match_id uuid, p_status text)
returns void
language plpgsql
security definer
set search_path = public
as $$
declare
  v_uid uuid := auth.uid();
  v_match matches%rowtype;
  v_finished_at timestamptz;
begin
  if v_uid is null then
    raise exception 'not_authenticated' using errcode = '42501';
  end if;

  select * into v_match from matches where id = p_match_id for update;
  if not found or not exists (
    select 1 from match_referees where match_id = p_match_id and referee_user_id = v_uid
  ) then
    raise exception 'not_match_referee' using errcode = '42501';
  end if;

  if p_status is null or p_status not in ('recording', 'available') then
    raise exception 'invalid_stats_status';
  end if;

  select max(changed_at) into v_finished_at
  from match_result_log
  where match_id = p_match_id and new_status = 'FINISHED';

  if not (
    (v_match.started_at is not null and v_match.status = 'SCHEDULED')
    or (v_match.status = 'FINISHED' and v_finished_at > now() - interval '24 hours')
  ) then
    raise exception 'stats_status_window_closed';
  end if;

  perform set_config('app.referee_rpc', 'on', true);
  update matches set stats_status = p_status where id = p_match_id;
  perform set_config('app.referee_rpc', 'off', true);
end;
$$;
comment on function set_match_stats_status(uuid, text) is 'Assigned referee: flags statistics as recording or available, only while live or within 24 hours after the finish.';

--
-- abort_live_match: the league owner undoes a mistaken start. Clears the live state, removes the
-- referees and revokes the open invites of the match. Nothing else is logged.
--
create function abort_live_match(p_match_id uuid)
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
  join leagues l on l.id = m.league_id
  where m.id = p_match_id and l.user_id = v_uid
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
comment on function abort_live_match(uuid) is 'League owner: undoes a start (clears started_at, started_by, stats_status), deletes match_live and match_referees, revokes open invites.';

--
-- grants: functions are executable by PUBLIC by default; clients get authenticated only.
--
revoke all on function
  create_referee_invite(uuid),
  claim_match_referee(uuid, text),
  start_match(uuid, boolean),
  push_match_live(uuid, integer, jsonb),
  submit_match_result(uuid, smallint, smallint, jsonb),
  set_match_stats_status(uuid, text),
  abort_live_match(uuid)
from public, anon;

grant execute on function
  create_referee_invite(uuid),
  claim_match_referee(uuid, text),
  start_match(uuid, boolean),
  push_match_live(uuid, integer, jsonb),
  submit_match_result(uuid, smallint, smallint, jsonb),
  set_match_stats_status(uuid, text),
  abort_live_match(uuid)
to authenticated;
