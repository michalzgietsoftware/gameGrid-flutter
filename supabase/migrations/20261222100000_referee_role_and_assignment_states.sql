-- migration: 20261222100000_referee_role_and_assignment_states.sql
-- purpose: S63 referee role, assignment confirmation states and RLS, spec
--          specification/2026-12-06_1410-match-referee-assignment-schema.md (design notes, RPC table, S86 changes).
-- contents:
--   1. user_capabilities (referee role, self-declared only) with its RLS, has_capability helper
--   2. match_referees: status (pending, confirmed, declined, expired, revoked), responded_at, status_changed_at,
--      backfill (existing S86 rows are confirmed), default pending for new rows, one active row per match
--   3. helpers: is_match_referee narrowed to confirmed, is_match_referee_any (pending or confirmed)
--   4. policies: match reads of an assigned referee use is_match_referee_any; match_referees_delete_owner dropped
--   5. RPCs: assign_match_referee, respond_match_referee, unassign_match_referee, set_referee_capability
--   6. S86 RPCs replaced (same signature): claim_match_referee (role check, status aware), start_match,
--      push_match_live, submit_match_result, set_match_stats_status (confirmed referee only),
--      referee_invite_claimable (confirmed rows only)
--   7. expire_pending_match_referees() and its pg_cron job every 15 minutes
-- rules:
--   - applied migrations are not edited; S86 functions are replaced with create or replace (grants are kept)
--   - every security definer function: search_path = public, revoke from public and anon, execute for authenticated
--     only; the expiry function has no client execute (cron runs it as postgres)
--   - business refusals raise P0001 with the spec's error code as the message; auth refusals raise 42501
--   - claim_match_referee returns {"error":"referee_role_required"} (a return, like invalid_or_expired_claim)
--     so that no failed attempt is recorded

--
-- 1. referee role
--
create type user_capability as enum ('referee');
comment on type user_capability is 'System-level capability of a user (S63). Only referee exists. Granted by the user in the profile (set_referee_capability), never by a claim, an assignment or an admin.';

create table user_capabilities (
  user_id     uuid not null references auth.users(id) on delete cascade,
  capability  user_capability not null,
  source      text not null default 'self_declared' check (source = 'self_declared'),
  granted_at  timestamp with time zone not null default now(),
  primary key (user_id, capability)
);
comment on table user_capabilities is 'Capabilities a user declared for themself (S63). Read by the user only; written only by set_referee_capability.';

alter table user_capabilities enable row level security;

create policy user_capabilities_select_own on user_capabilities for select to authenticated
  using (user_id = auth.uid());

revoke all on user_capabilities from anon, authenticated;
grant select on user_capabilities to authenticated;

-- true when the user holds the capability; never raises (an unknown capability name is simply false)
create function has_capability(p_user uuid, p_cap text)
returns boolean
language sql
stable
security definer
set search_path = public
as $$
  select exists (
    select 1 from user_capabilities uc
    where uc.user_id = p_user and uc.capability::text = p_cap
  );
$$;
comment on function has_capability(uuid, text) is 'True when the user holds the capability (S63). Used by RPCs and later policies (the statistician role, S108).';

revoke execute on function has_capability(uuid, text) from public, anon;
grant execute on function has_capability(uuid, text) to authenticated;

--
-- 2. assignment states on match_referees
--
create type match_referee_status as enum ('pending', 'confirmed', 'declined', 'expired', 'revoked');
comment on type match_referee_status is 'State of one referee assignment (S63). pending and confirmed are active; the others free the slot.';

-- existing rows are S86 QR claims, so the backfill value is confirmed; the default for new rows is pending
alter table match_referees
  add column status match_referee_status not null default 'confirmed',
  add column responded_at timestamp with time zone,
  add column status_changed_at timestamp with time zone not null default now();
alter table match_referees alter column status set default 'pending';

comment on column match_referees.status is 'Assignment state (S63): pending (owner or admin assigned), confirmed (referee agreed, may start, push, submit), declined, expired (no answer at the scheduled start), revoked (owner removed). Written only by RPCs and expire_pending_match_referees.';
comment on column match_referees.responded_at is 'When the referee answered (accept, decline, withdraw or QR claim). Null while pending.';
comment on column match_referees.status_changed_at is 'When status last changed.';

-- one active referee per match (pending or confirmed)
create unique index match_referees_one_active_idx on match_referees (match_id)
  where status in ('pending', 'confirmed');

--
-- 3. helpers for the policies and RPCs
--
create or replace function is_match_referee(p_match_id uuid)
returns boolean
language sql
stable
security definer
set search_path = public
as $$
  select exists (
    select 1 from match_referees mr
    where mr.match_id = p_match_id
      and mr.referee_user_id = auth.uid()
      and mr.status = 'confirmed'
  );
$$;
comment on function is_match_referee(uuid) is 'True when the caller is the CONFIRMED referee of the match (S63). Gates start, push, submit and stats. Used by RLS policies and RPCs.';

create function is_match_referee_any(p_match_id uuid)
returns boolean
language sql
stable
security definer
set search_path = public
as $$
  select exists (
    select 1 from match_referees mr
    where mr.match_id = p_match_id
      and mr.referee_user_id = auth.uid()
      and mr.status in ('pending', 'confirmed')
  );
$$;
comment on function is_match_referee_any(uuid) is 'True when the caller holds an active (pending or confirmed) assignment to the match (S63). Used by read policies so that a pending referee can see the match to decide.';

revoke execute on function is_match_referee_any(uuid) from public, anon;
grant execute on function is_match_referee_any(uuid) to authenticated;

--
-- 4. policies
--
-- an assigned referee reads the match and its live state in any active state
drop policy matches_select_assigned on matches;
create policy matches_select_assigned on matches for select to authenticated
  using (public.is_match_referee_any(matches.id));

drop policy match_live_select_assigned on match_live;
create policy match_live_select_assigned on match_live for select to authenticated
  using (public.is_match_referee_any(match_live.match_id));

-- history is kept: unassign sets revoked, nobody deletes an assignment row
drop policy match_referees_delete_owner on match_referees;
revoke delete on match_referees from authenticated;

-- match_referees_select_self (own rows, every state) and match_referees_select_owner (owner or admin of the
-- league, through is_match_owner = has_league_role(..., {owner, admin}) since S56) stay unchanged.

--
-- 5. RPCs for the assignment
--

-- assign_match_referee: owner or admin gives the slot to a user who holds the referee role. Pending until the
-- referee answers. A declined, expired or revoked row of the same user is set back to pending.
create function assign_match_referee(p_match_id uuid, p_referee_user_id uuid)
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

  select m.* into v_match
  from matches m
  where m.id = p_match_id
    and public.has_league_role(m.league_id, array['owner', 'admin']::public.league_role[])
  for update;
  if not found then
    raise exception 'not_league_admin' using errcode = '42501';
  end if;

  if v_match.status = 'FINISHED' then
    raise exception 'match_finished';
  end if;
  -- a match whose scheduled start has passed counts as started: a pending row could never be accepted
  if v_match.started_at is not null or v_match.scheduled_at <= now() then
    raise exception 'match_already_started';
  end if;
  if not public.has_capability(p_referee_user_id, 'referee') then
    raise exception 'not_a_referee';
  end if;
  if exists (
    select 1 from match_referees mr
    where mr.match_id = p_match_id and mr.status in ('pending', 'confirmed')
  ) then
    raise exception 'match_already_has_referee';
  end if;

  insert into match_referees (match_id, referee_user_id, assigned_by, assigned_at, source, status, status_changed_at)
  values (p_match_id, p_referee_user_id, v_uid, now(), 'owner', 'pending', now())
  on conflict (match_id, referee_user_id) do update
    set assigned_by = excluded.assigned_by,
        assigned_at = excluded.assigned_at,
        source = excluded.source,
        status = excluded.status,
        status_changed_at = excluded.status_changed_at,
        responded_at = null;

  return (select to_jsonb(mr) from match_referees mr
          where mr.match_id = p_match_id and mr.referee_user_id = p_referee_user_id);
end;
$$;
comment on function assign_match_referee(uuid, uuid) is 'Owner or admin (S63): assigns a user with the referee role to a match as pending. Raises not_league_admin, match_finished, match_already_started, not_a_referee, match_already_has_referee. Returns the assignment row.';

-- respond_match_referee: the referee accepts a pending assignment (confirmed) or declines it (declined). A confirmed
-- assignment can be withdrawn (declined) only before the match starts. Accepting is refused once the scheduled
-- start has passed (the expiry job may not have run yet).
create function respond_match_referee(p_match_id uuid, p_accept boolean)
returns jsonb
language plpgsql
security definer
set search_path = public
as $$
declare
  v_uid uuid := auth.uid();
  v_match matches%rowtype;
  v_row match_referees%rowtype;
  v_status match_referee_status;
begin
  if v_uid is null then
    raise exception 'not_authenticated' using errcode = '42501';
  end if;
  if p_accept is null then
    raise exception 'invalid_argument';
  end if;

  select * into v_match from matches where id = p_match_id for update;
  if not found then
    raise exception 'not_match_referee' using errcode = '42501';
  end if;

  select * into v_row from match_referees
  where match_id = p_match_id and referee_user_id = v_uid
  for update;
  if not found then
    raise exception 'not_match_referee' using errcode = '42501';
  end if;

  if v_match.started_at is not null then
    raise exception 'match_already_started';
  end if;

  if p_accept then
    if v_row.status <> 'pending' or v_match.status = 'FINISHED' or v_match.scheduled_at <= now() then
      raise exception 'assignment_not_pending';
    end if;
    v_status := 'confirmed';
  else
    if v_row.status not in ('pending', 'confirmed') then
      raise exception 'assignment_not_pending';
    end if;
    v_status := 'declined';
  end if;

  update match_referees
  set status = v_status,
      responded_at = now(),
      status_changed_at = now()
  where match_id = p_match_id and referee_user_id = v_uid;

  return (select to_jsonb(mr) from match_referees mr
          where mr.match_id = p_match_id and mr.referee_user_id = v_uid);
end;
$$;
comment on function respond_match_referee(uuid, boolean) is 'Assigned referee (S63): accept a pending assignment (confirmed) or decline (declined), or withdraw a confirmed one before the start. Raises not_match_referee, assignment_not_pending, match_already_started, invalid_argument. Returns the assignment row.';

-- unassign_match_referee: owner or admin removes the active referee. The row becomes revoked and the slot is free.
-- Refused while the match is live: abort_live_match is the owner's undo of a start (S86).
create function unassign_match_referee(p_match_id uuid)
returns jsonb
language plpgsql
security definer
set search_path = public
as $$
declare
  v_uid uuid := auth.uid();
  v_match matches%rowtype;
  v_referee uuid;
begin
  if v_uid is null then
    raise exception 'not_authenticated' using errcode = '42501';
  end if;

  select m.* into v_match
  from matches m
  where m.id = p_match_id
    and public.has_league_role(m.league_id, array['owner', 'admin']::public.league_role[])
  for update;
  if not found then
    raise exception 'not_league_admin' using errcode = '42501';
  end if;

  if v_match.started_at is not null and v_match.status <> 'FINISHED' then
    raise exception 'match_is_live';
  end if;

  select mr.referee_user_id into v_referee
  from match_referees mr
  where mr.match_id = p_match_id and mr.status in ('pending', 'confirmed')
  for update;
  if not found then
    raise exception 'no_active_referee';
  end if;

  update match_referees
  set status = 'revoked',
      status_changed_at = now()
  where match_id = p_match_id and referee_user_id = v_referee;

  return (select to_jsonb(mr) from match_referees mr
          where mr.match_id = p_match_id and mr.referee_user_id = v_referee);
end;
$$;
comment on function unassign_match_referee(uuid) is 'Owner or admin (S63): revokes the active referee of a match. Raises not_league_admin, no_active_referee, match_is_live. Returns the assignment row.';

-- set_referee_capability: the user declares (or withdraws) the referee role for themself. Switching it off declines
-- every pending assignment and every confirmed assignment of a match that has not started.
create function set_referee_capability(p_on boolean)
returns void
language plpgsql
security definer
set search_path = public
as $$
declare
  v_uid uuid := auth.uid();
  v_match_id uuid;
begin
  if v_uid is null then
    raise exception 'not_authenticated' using errcode = '42501';
  end if;
  if p_on is null then
    raise exception 'invalid_argument';
  end if;

  if p_on then
    insert into user_capabilities (user_id, capability, source)
    values (v_uid, 'referee', 'self_declared')
    on conflict (user_id, capability) do nothing;
    return;
  end if;

  delete from user_capabilities where user_id = v_uid and capability = 'referee';

  -- lock the matches in id order, then decline the open assignments of the user that have not started
  for v_match_id in
    select m.id
    from matches m
    join match_referees mr on mr.match_id = m.id
    where mr.referee_user_id = v_uid
      and mr.status in ('pending', 'confirmed')
      and m.started_at is null
    order by m.id
    for update of m
  loop
    update match_referees
    set status = 'declined',
        responded_at = now(),
        status_changed_at = now()
    where match_id = v_match_id
      and referee_user_id = v_uid
      and status in ('pending', 'confirmed');
  end loop;
end;
$$;
comment on function set_referee_capability(boolean) is 'Any signed-in user (S63): declares (true) or withdraws (false) the referee role. Withdrawing declines the pending and the confirmed not-started assignments of the user. Raises invalid_argument for null.';

revoke all on function
  has_capability(uuid, text),
  assign_match_referee(uuid, uuid),
  respond_match_referee(uuid, boolean),
  unassign_match_referee(uuid),
  set_referee_capability(boolean)
from public, anon;

grant execute on function
  assign_match_referee(uuid, uuid),
  respond_match_referee(uuid, boolean),
  unassign_match_referee(uuid),
  set_referee_capability(boolean)
to authenticated;

--
-- 6. S86 RPCs and the claim helper, replaced with the states (same signatures; grants are kept)
--

-- claim helper: a repeated claim is valid only while the user holds the CONFIRMED assignment
create or replace function referee_invite_claimable(p_invite match_referee_invites, p_uid uuid, p_match_id uuid)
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
                    where mr.match_id = p_match_id and mr.referee_user_id = p_uid
                      and mr.status = 'confirmed')
      else
        p_invite.expires_at > now()
      end
    ),
    false
  );
$$;
comment on function referee_invite_claimable(match_referee_invites, uuid, uuid) is 'Internal (S86, S63): true when the invite is unrevoked and either unclaimed and unexpired, or claimed by this user while the user is still a confirmed referee of the match. Used by claim_match_referee only.';

-- claim_match_referee: the referee role is checked first (S63). Without it the call returns referee_role_required
-- and records no attempt, so the token stays claimable. A valid claim creates a confirmed assignment, or confirms
-- the caller's own pending or declined row. Another user's active row still raises match_already_has_referee.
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

  if not public.has_capability(v_uid, 'referee') then
    return jsonb_build_object('error', 'referee_role_required');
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
    if exists (select 1 from match_referees mr
               where mr.match_id = p_match_id and mr.referee_user_id <> v_uid
                 and mr.status in ('pending', 'confirmed')) then
      raise exception 'match_already_has_referee';
    end if;

    insert into match_referees (match_id, referee_user_id, assigned_by, source, status, status_changed_at)
    values (p_match_id, v_uid, v_invite.created_by, 'qr_claim', 'confirmed', now())
    on conflict (match_id, referee_user_id) do update
      set status = 'confirmed',
          responded_at = now(),
          status_changed_at = now()
      where match_referees.status <> 'confirmed';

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
comment on function claim_match_referee(uuid, text) is 'Signed-in user with the referee role (S63): claims the match with a referee token (single use, 30 min to 24 h TTL) and becomes a confirmed referee. Returns the match header, {"error":"referee_role_required"} without the role (no attempt recorded), or {"error":"invalid_or_expired_claim"} for any invalid token. Raises match_already_has_referee, match_finished, claim_rate_limited.';

-- start_match: only the CONFIRMED referee (S63)
create or replace function start_match(p_match_id uuid, p_home_is_team_a boolean)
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
    select 1 from match_referees
    where match_id = p_match_id and referee_user_id = v_uid and status = 'confirmed'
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
comment on function start_match(uuid, boolean) is 'Confirmed referee (S63): starts a scheduled match (sets started_at, creates match_live rev 0). Returns the live row.';

-- push_match_live: only the CONFIRMED referee (S63); the rest as in S86 (fixes2)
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
    select 1 from match_referees
    where match_id = p_match_id and referee_user_id = v_uid and status = 'confirmed'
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
  -- the sets before the current one (current_set - 1); or, in the final state before submit_match_result
  -- (one side has won 3 sets), all sets including the current one (current_set)
  if not (
    jsonb_array_length(v_sets) = (p_live ->> 'current_set')::integer - 1
    or (jsonb_array_length(v_sets) = (p_live ->> 'current_set')::integer
        and greatest((p_live ->> 'home_sets')::integer, (p_live ->> 'away_sets')::integer) = 3)
  ) then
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
comment on function push_match_live(uuid, integer, jsonb) is 'Confirmed referee (S63): stores the live state when p_rev is higher than the stored rev (cap 1000000), otherwise returns the stored row. Raises invalid_live_payload for out-of-range or malformed values, or completed_sets whose length is not current_set - 1 (or current_set when one side has 3 sets).';

-- submit_match_result: only the CONFIRMED referee (S63); the rest as in S86
create or replace function submit_match_result(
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
    select 1 from match_referees
    where match_id = p_match_id and referee_user_id = v_uid and status = 'confirmed'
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
comment on function submit_match_result(uuid, smallint, smallint, jsonb) is 'Confirmed referee (S63): write-once final result of a started match. Validated by validate_set_scores; removes match_live.';

-- set_match_stats_status: only the CONFIRMED referee (S63); the rest as in S86
create or replace function set_match_stats_status(p_match_id uuid, p_status text)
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
    select 1 from match_referees
    where match_id = p_match_id and referee_user_id = v_uid and status = 'confirmed'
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
comment on function set_match_stats_status(uuid, text) is 'Confirmed referee (S63): flags statistics as recording or available, only while live or within 24 hours after the finish.';

--
-- 7. expiry: pending assignments whose match has reached its scheduled start expire (no reminders in v0.9.0).
-- Run by pg_cron as postgres; no client execute privilege.
--
create function expire_pending_match_referees()
returns integer
language plpgsql
security definer
set search_path = public
as $$
declare
  v_count integer;
begin
  update match_referees mr
  set status = 'expired',
      status_changed_at = now()
  from matches m
  where m.id = mr.match_id
    and mr.status = 'pending'
    and m.scheduled_at <= now();
  get diagnostics v_count = row_count;
  return v_count;
end;
$$;
comment on function expire_pending_match_referees() is 'Cron (S63, every 15 minutes): pending assignments whose match scheduled_at has passed become expired. Returns the number of rows expired. Not granted to clients.';

revoke all on function expire_pending_match_referees() from public, anon, authenticated, service_role;

select cron.schedule('referee-assignment-expiry', '*/15 * * * *', $$ select public.expire_pending_match_referees(); $$);
