-- migration: 20261222130000_referee_assignment_notifications.sql
-- purpose: S106 referee assignment e-mails through the S104 outbox and the "My refereeing" list, spec
--          specification/2026-12-06_1415a-referee-assignment-notifications.md
-- contents:
--   1. referee_assignment_enqueue(match, referee, status, changed_at): private helper, one outbox row per call
--      - pending    -> referee_assignment_requested to the referee
--      - revoked    -> referee_assignment_cancelled to the referee
--      - declined or expired -> referee_assignment_declined to assigned_by, else the league owner
--   2. assign, unassign, respond (decline and withdraw), set_referee_capability and the expiry job are replaced
--      (same signatures, same grants, same behaviour) with one enqueue call each
--   3. my_referee_assignments(): the caller's pending and confirmed matches of unfinished matches with the league
--      name and team names (private leagues are not readable by a referee who is not a member, so RLS does not
--      suffice)
-- rules:
--   - S104 outbox: enqueue_email keeps the locale rule (recipient's preferred locale, else en); the idempotency key
--     is referee_assignment:<match>:<referee>:<status>:<status_changed_at epoch>, so a retry never sends twice
--   - a QR claim (claim_match_referee) enqueues nothing: the referee acted on the spot
--   - the mail is in the same transaction as the change: a rolled-back RPC leaves no outbox row
--   - text in the payload is sanitised like the S94 team link mails (control characters to spaces, 200 characters)
--   - scheduledAt is sent in UTC (ISO, minute precision); the worker template renders it in Europe/Warsaw
--   - security definer, search_path public (as the S63 RPCs), execute revoked from public and anon, granted to
--     authenticated only for the client RPCs; the helper has no client execute

--
-- 1. helper: one outbox row for one assignment state change
--
create function public.referee_assignment_enqueue(
  p_match_id uuid,
  p_referee_user_id uuid,
  p_status text,
  p_changed_at timestamp with time zone
)
returns void
language plpgsql
security definer
set search_path = public
as $$
declare
  v_league_id uuid;
  v_league_name text;
  v_season text;
  v_team_a text;
  v_team_b text;
  v_scheduled timestamp with time zone;
  v_assigned_by uuid;
  v_template text;
  v_to uuid;
  v_payload jsonb;
begin
  select m.league_id,
         left(regexp_replace(l.name, '[[:cntrl:]]', ' ', 'g'), 200),
         left(regexp_replace(l.season_name, '[[:cntrl:]]', ' ', 'g'), 200),
         left(regexp_replace(h.name, '[[:cntrl:]]', ' ', 'g'), 200),
         left(regexp_replace(a.name, '[[:cntrl:]]', ' ', 'g'), 200),
         m.scheduled_at
    into v_league_id, v_league_name, v_season, v_team_a, v_team_b, v_scheduled
    from matches m
    join leagues l on l.id = m.league_id
    join teams h on h.id = m.home_team_id
    join teams a on a.id = m.away_team_id
   where m.id = p_match_id;

  if p_status = 'pending' then
    v_template := 'referee_assignment_requested';
    v_to := p_referee_user_id;
  elsif p_status = 'revoked' then
    v_template := 'referee_assignment_cancelled';
    v_to := p_referee_user_id;
  elsif p_status in ('declined', 'expired') then
    v_template := 'referee_assignment_declined';
    select mr.assigned_by into v_assigned_by
      from match_referees mr
     where mr.match_id = p_match_id and mr.referee_user_id = p_referee_user_id;
    v_to := coalesce(v_assigned_by, (
      select lm.user_id from league_members lm
       where lm.league_id = v_league_id and lm.role = 'owner'
    ));
  else
    raise exception 'referee_assignment_status_unknown';
  end if;

  v_payload := jsonb_build_object(
    'leagueName', v_league_name,
    'season', v_season,
    'teamA', v_team_a,
    'teamB', v_team_b,
    'scheduledAt', to_char(v_scheduled at time zone 'UTC', 'YYYY-MM-DD"T"HH24:MI"Z"'),
    'outcome', p_status
  );

  perform public.enqueue_email(
    v_template,
    v_to,
    null::text,
    v_payload,
    'referee_assignment:' || p_match_id::text || ':' || p_referee_user_id::text || ':' || p_status || ':'
      || floor(extract(epoch from p_changed_at))::bigint::text
  );
end;
$$;
comment on function public.referee_assignment_enqueue(uuid, uuid, text, timestamp with time zone) is 'S106: queues one referee assignment mail in the S104 outbox. pending -> requested (referee), revoked -> cancelled (referee), declined or expired -> declined (assigned_by, else the league owner). Private: called by the assignment RPCs and the expiry job only.';

revoke execute on function public.referee_assignment_enqueue(uuid, uuid, text, timestamp with time zone) from public, anon, authenticated;

--
-- 2. assignment RPCs (S63 bodies plus one enqueue call each)
--

-- assign_match_referee: pending row, mail to the referee
create or replace function assign_match_referee(p_match_id uuid, p_referee_user_id uuid)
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

  perform public.referee_assignment_enqueue(p_match_id, p_referee_user_id, 'pending', now());

  return (select to_jsonb(mr) from match_referees mr
          where mr.match_id = p_match_id and mr.referee_user_id = p_referee_user_id);
end;
$$;
comment on function assign_match_referee(uuid, uuid) is 'Owner or admin (S63): assigns a user with the referee role to a match as pending. Raises not_league_admin, match_finished, match_already_started, not_a_referee, match_already_has_referee. Returns the assignment row. S106: queues referee_assignment_requested to the referee.';

-- respond_match_referee: decline or withdraw queues referee_assignment_declined to the owner; accept queues nothing
create or replace function respond_match_referee(p_match_id uuid, p_accept boolean)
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

  if not p_accept then
    perform public.referee_assignment_enqueue(p_match_id, v_uid, 'declined', now());
  end if;

  return (select to_jsonb(mr) from match_referees mr
          where mr.match_id = p_match_id and mr.referee_user_id = v_uid);
end;
$$;
comment on function respond_match_referee(uuid, boolean) is 'Assigned referee (S63): accept a pending assignment (confirmed) or decline (declined), or withdraw a confirmed one before the start. Raises not_match_referee, assignment_not_pending, match_already_started, invalid_argument. Returns the assignment row. S106: a decline or withdrawal queues referee_assignment_declined to the owner.';

-- unassign_match_referee: cancelled mail to the referee
create or replace function unassign_match_referee(p_match_id uuid)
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

  perform public.referee_assignment_enqueue(p_match_id, v_referee, 'revoked', now());

  return (select to_jsonb(mr) from match_referees mr
          where mr.match_id = p_match_id and mr.referee_user_id = v_referee);
end;
$$;
comment on function unassign_match_referee(uuid) is 'Owner or admin (S63): revokes the active referee of a match. Raises not_league_admin, no_active_referee, match_is_live. Returns the assignment row. S106: queues referee_assignment_cancelled to the referee.';

-- set_referee_capability: every declined assignment queues referee_assignment_declined to the owner
create or replace function set_referee_capability(p_on boolean)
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

    perform public.referee_assignment_enqueue(v_match_id, v_uid, 'declined', now());
  end loop;
end;
$$;
comment on function set_referee_capability(boolean) is 'Any signed-in user (S63): declares (true) or withdraws (false) the referee role. Withdrawing declines the pending and the confirmed not-started assignments of the user. Raises invalid_argument for null. S106: each declined assignment queues referee_assignment_declined to the owner.';

-- expiry: each expired assignment queues referee_assignment_declined (outcome expired) to the owner
create or replace function expire_pending_match_referees()
returns integer
language plpgsql
security definer
set search_path = public
as $$
declare
  v_count integer := 0;
  v_row record;
begin
  for v_row in
    with expired as (
      update match_referees mr
      set status = 'expired',
          status_changed_at = now()
      from matches m
      where m.id = mr.match_id
        and mr.status = 'pending'
        and m.scheduled_at <= now()
      returning mr.match_id, mr.referee_user_id, mr.status_changed_at
    )
    select * from expired
  loop
    perform public.referee_assignment_enqueue(v_row.match_id, v_row.referee_user_id, 'expired', v_row.status_changed_at);
    v_count := v_count + 1;
  end loop;
  return v_count;
end;
$$;
comment on function expire_pending_match_referees() is 'Cron (S63, every 15 minutes): pending assignments whose match scheduled_at has passed become expired. Returns the number of rows expired. Not granted to clients. S106: each expired assignment queues referee_assignment_declined (outcome expired) to the owner.';

--
-- 3. my_referee_assignments: the caller's list on "My refereeing"
--
create function public.my_referee_assignments()
returns table (
  match_id uuid,
  league_name text,
  season_name text,
  home_team_name text,
  away_team_name text,
  scheduled_at timestamp with time zone,
  status text
)
language plpgsql
stable
security definer
set search_path = public
as $$
begin
  if auth.uid() is null then
    raise exception 'not_authenticated' using errcode = '42501';
  end if;

  return query
  select mr.match_id,
         l.name::text,
         l.season_name::text,
         h.name::text,
         a.name::text,
         m.scheduled_at,
         mr.status::text
    from public.match_referees mr
    join public.matches m on m.id = mr.match_id
    join public.leagues l on l.id = m.league_id
    join public.teams h on h.id = m.home_team_id
    join public.teams a on a.id = m.away_team_id
   where mr.referee_user_id = auth.uid()
     and mr.status in ('pending', 'confirmed')
     and m.status <> 'FINISHED'
   order by m.scheduled_at, mr.match_id;
end;
$$;
comment on function public.my_referee_assignments() is 'S106: the caller''s pending and confirmed assignments of unfinished matches, with league, season and team names (private leagues included). Errors: 42501 not_authenticated. Security definer, search_path public.';

--
-- 4. grants (create or replace keeps the S63 grants; the new function is granted here)
--
revoke all on function my_referee_assignments() from public, anon;
grant execute on function my_referee_assignments() to authenticated;
