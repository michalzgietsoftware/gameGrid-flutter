-- migration: 20261208150100_referee_link_fixes.sql
-- purpose: S86 slice A1b verifier fixes (iteration 2), applied on top of 20261208150000_referee_link_rpcs.sql
--          and the A1a files (not edited).
-- contents:
--   1. handle_audit_fields (baseline): a league status change made inside a referee RPC keeps
--      leagues.updated_by (the owner). Without it the referee became updated_by, so deleting that
--      referee failed (NOT NULL FK without ON DELETE). create or replace keeps trigger and grants.
--   2. guard_live_match (A1a): the lock applies only while the match is live (started and not FINISHED).
--      Owner correction of a finished referee match stays allowed (decision 0002 overwrite policy).
--      started_at, started_by and stats_status stay protected at all times.
--   3. guard_live_match bypass also requires current_user not to be a client role, so a plain
--      set_config('app.referee_rpc', 'on') made by authenticated does not bypass the lock.
--   4. claim_match_referee: existence and rate-limit checks read without a lock; the match and the
--      invite are locked only after the token hash matched an open invite, then re-checked.
--   5. index on match_referee_claim_attempts(attempted_at) for the hourly cleanup.
--   6. push_match_live: completed_sets must hold current_set - 1 sets; p_rev is capped at 1000000.
--
-- The helper referee_invite_claimable (new, internal) is shared by the two checks in claim_match_referee.

--
-- 1. audit columns: keep the owner as updated_by when a referee RPC changes a league
--
create or replace function handle_audit_fields()
returns trigger
language plpgsql
security definer
set search_path = public
as $$
begin
  if tg_op = 'INSERT' then
    if auth.uid() is not null then
      new.created_by := auth.uid();
      new.updated_by := auth.uid();
    elsif new.created_by is null or new.updated_by is null then
      raise exception 'created_by and updated_by must be provided when not authenticated';
    end if;
  elsif tg_op = 'UPDATE' then
    if current_setting('app.archiving_profile', true) = 'on' then
      -- set by handle_profile_deletion: keep the audit columns it assigned
      null;
    elsif tg_table_name = 'leagues' and current_setting('app.referee_rpc', true) = 'on' then
      -- S86: the league status trigger runs inside a referee RPC; the referee must not become updated_by
      new.updated_by := old.updated_by;
    elsif auth.uid() is not null then
      new.updated_by := auth.uid();
    elsif new.updated_by is null then
      raise exception 'updated_by must be provided when not authenticated';
    end if;
  end if;
  return new;
end;
$$;
comment on function handle_audit_fields() is 'Sets created_by/updated_by from auth.uid() when authenticated, otherwise keeps (and requires) the values supplied by the caller. Inside a referee RPC (app.referee_rpc = on) a league keeps its updated_by.';

--
-- 2 and 3. live lock: live = started and not FINISHED. The bypass needs the RPC setting AND a non-client
-- current_user (inside the definer RPCs current_user is the function owner, postgres).
--
create or replace function guard_live_match()
returns trigger
language plpgsql
set search_path = public
as $$
begin
  if coalesce(current_setting('app.referee_rpc', true), '') = 'on'
     and current_user not in ('authenticated', 'anon') then
    return new;
  end if;

  if tg_op = 'INSERT' then
    if new.started_at is not null or new.started_by is not null or new.stats_status <> 'none' then
      raise exception 'match_state_rpc_only';
    end if;
    return new;
  end if;

  -- UPDATE. started_by may only be cleared (FK set null when the auth user is deleted); no other change
  -- of started_by, and no change of started_at or stats_status, is allowed without the RPC.
  if new.started_at is distinct from old.started_at
     or new.stats_status is distinct from old.stats_status
     or (new.started_by is distinct from old.started_by
         and not (new.started_by is null and old.started_by is not null)) then
    raise exception 'match_state_rpc_only';
  end if;

  -- live only: a FINISHED referee match can be corrected by the owner (decision 0002, S69 may tighten)
  if old.started_at is not null
     and old.status <> 'FINISHED'
     and (new.status is distinct from old.status
          or new.home_score is distinct from old.home_score
          or new.away_score is distinct from old.away_score
          or new.set_scores is distinct from old.set_scores) then
    raise exception 'match_is_live';
  end if;

  return new;
end;
$$;
comment on function guard_live_match() is 'BEFORE INSERT OR UPDATE on matches. Without the RPC bypass (app.referee_rpc = on and a non-client current_user): rejects setting started_at, started_by or stats_status, and status, home_score, away_score, set_scores while a match is live (started and not FINISHED).';

revoke execute on function guard_live_match() from public, anon, authenticated;

--
-- 4. claim helper: is this invite a usable claim for this user and match (no lock, no side effect)
--
create function referee_invite_claimable(p_invite match_referee_invites, p_uid uuid, p_match_id uuid)
returns boolean
language sql
stable
set search_path = public
as $$
  select coalesce(
    p_invite.id is not null
    and p_invite.revoked_at is null
    and (
      case when p_invite.claimed_at is not null then
        p_invite.claimed_by = p_uid
        and exists (select 1 from match_referees mr
                    where mr.match_id = p_match_id and mr.referee_user_id = p_uid)
      else
        p_invite.expires_at > now()
      end
    ),
    false
  );
$$;
comment on function referee_invite_claimable(match_referee_invites, uuid, uuid) is 'Internal (S86): true when the invite is unrevoked and either unclaimed and unexpired, or claimed by this user while still assigned. Used by claim_match_referee only.';

revoke execute on function referee_invite_claimable(match_referee_invites, uuid, uuid) from public, anon, authenticated;

create or replace function claim_match_referee(p_match_id uuid, p_token text)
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
  v_valid boolean;
  v_header jsonb;
begin
  if v_uid is null then
    raise exception 'not_authenticated' using errcode = '42501';
  end if;

  -- opportunistic cleanup of old attempts
  delete from match_referee_claim_attempts where attempted_at < now() - interval '1 hour';

  -- existence and rate limit are read without a lock
  select * into v_match from matches where id = p_match_id;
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

  v_valid := referee_invite_claimable(v_invite, v_uid, p_match_id);
  if v_valid then
    -- the token matched a usable invite: lock the match and the invite, then re-check both
    select * into v_match from matches where id = p_match_id for update;
    select * into v_invite from match_referee_invites where id = v_invite.id for update;
    v_valid := referee_invite_claimable(v_invite, v_uid, p_match_id);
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
-- 6. push_match_live: completed sets must equal current_set - 1; p_rev capped at 1000000
--
create or replace function push_match_live(p_match_id uuid, p_rev integer, p_live jsonb)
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

  -- payload validation (rev cap, every range, completed_sets shape and count, serving)
  if p_rev is null or p_rev < 0 or p_rev > 1000000 then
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
  -- the sets before the current one, one per completed set
  if jsonb_array_length(v_sets) <> (p_live ->> 'current_set')::integer - 1 then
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
comment on function push_match_live(uuid, integer, jsonb) is 'Assigned referee: stores the live state when p_rev is higher than the stored rev (cap 1000000), otherwise returns the stored row. Raises invalid_live_payload for out-of-range or malformed values, or completed_sets not equal to current_set - 1.';

--
-- 5. index for the hourly cleanup and the time window
--
create index idx_match_referee_claim_attempts_attempted_at on match_referee_claim_attempts(attempted_at);
