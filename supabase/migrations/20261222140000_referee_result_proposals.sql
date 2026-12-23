-- migration: 20261222140000_referee_result_proposals.sql
-- purpose: S65 referee result proposal and owner approval, spec
--          specification/2026-12-06_1420-referee-result-submission.md (design notes, rescoped 2026-12-09).
-- contents:
--   1. check_set_scores(jsonb, smallint, smallint): the validate_set_scores rules, shared by the trigger and
--      submit_match_result (messages identical)
--   2. validate_set_scores() trigger function: thin wrapper around check_set_scores (same trigger, same messages)
--   3. match_result_proposals: one proposal per match (pending, approved, rejected), RLS (owner, admin and the
--      submitting referee read; no client write), grants
--   4. match_result_log: source and referee_user_id (who the approved result came from)
--   5. guard_live_match: a match stays live until its proposal is decided as rejected or approved
--   6. RPCs: submit_match_result (proposal, returns jsonb, no longer finishes the match), approve_match_result,
--      reject_match_result (new); push_match_live, set_match_stats_status and abort_live_match replaced
-- rules:
--   - applied migrations are not edited; S63 and S86 functions are replaced here (grants kept, except the
--     submit RPC, whose return type changes: dropped and created again with the same grants)
--   - every security definer function: search_path = public, revoke from public and anon, grant to authenticated
--     only where a client calls it; check_set_scores is internal (no client execute)
--   - business refusals raise P0001 with the spec's error code as the message; auth refusals raise 42501
--   - the approved result is written through the normal path (status, scores and set_scores on matches under the
--     app.referee_rpc bypass), so the standings, league status and match_result_log triggers run as before

--
-- 1. shared set-score rules (the body of the S89 validate_set_scores, with the row values as parameters)
--
create function check_set_scores(p_set_scores jsonb, p_home_score smallint, p_away_score smallint)
returns void
language plpgsql
set search_path = public
as $$
declare
  v_set jsonb;
  v_home_sets_won integer;
  v_away_sets_won integer;
  v_total_sets integer;
  v_set_index integer := 0;
  v_is_fifth_set boolean;
  v_win_threshold integer;
begin
  if p_set_scores is null then
    return;
  end if;

  if jsonb_typeof(p_set_scores) != 'object' then
    raise exception 'set_scores must be a JSON object';
  end if;

  if not (p_set_scores ? 'sets') then
    raise exception 'set_scores must contain "sets" property';
  end if;

  if jsonb_typeof(p_set_scores -> 'sets') != 'array' then
    raise exception 'set_scores.sets must be an array';
  end if;

  for v_set in select jsonb_array_elements(p_set_scores -> 'sets')
  loop
    if jsonb_typeof(v_set) != 'object' then
      raise exception 'each set in set_scores.sets must be an object';
    end if;

    if not (v_set ? 'home' and v_set ? 'away') then
      raise exception 'each set must have "home" and "away" properties';
    end if;

    if (v_set ->> 'home')::integer < 0 or (v_set ->> 'home')::integer > 99 then
      raise exception 'home set score must be between 0 and 99';
    end if;

    if (v_set ->> 'away')::integer < 0 or (v_set ->> 'away')::integer > 99 then
      raise exception 'away set score must be between 0 and 99';
    end if;
  end loop;

  v_total_sets := jsonb_array_length(p_set_scores -> 'sets');
  v_home_sets_won := (
    select count(*)
    from jsonb_array_elements(p_set_scores -> 'sets') as s
    where (s ->> 'home')::integer > (s ->> 'away')::integer
  );
  v_away_sets_won := v_total_sets - v_home_sets_won;

  if v_total_sets < 3 or v_total_sets > 5 then
    raise exception 'total sets must be between 3 and 5';
  end if;

  if not ((v_home_sets_won = 3 and v_away_sets_won between 0 and 2) or
          (v_away_sets_won = 3 and v_home_sets_won between 0 and 2)) then
    raise exception 'winner must have 3 sets and loser must have 0-2 sets';
  end if;

  if p_home_score is not null and p_away_score is not null then
    if p_home_score != v_home_sets_won or p_away_score != v_away_sets_won then
      raise exception 'set_scores must match final home_score (%) and away_score (%)', v_home_sets_won, v_away_sets_won;
    end if;
  end if;

  -- per-set rules: 25 points (15 in a 5th set), 2 point margin, exactly 2 after the threshold
  for v_set in select jsonb_array_elements(p_set_scores -> 'sets')
  loop
    v_set_index := v_set_index + 1;
    v_is_fifth_set := (v_set_index = 5 and v_total_sets = 5);
    v_win_threshold := case when v_is_fifth_set then 15 else 25 end;

    declare
      v_home integer := (v_set ->> 'home')::integer;
      v_away integer := (v_set ->> 'away')::integer;
      v_winner_score integer;
      v_loser_score integer;
    begin
      if v_home = v_away then
        raise exception 'set scores cannot be equal for set %', v_set_index;
      end if;

      if v_home > v_away then
        v_winner_score := v_home;
        v_loser_score := v_away;
      else
        v_winner_score := v_away;
        v_loser_score := v_home;
      end if;

      if v_winner_score < v_win_threshold then
        raise exception 'set winner must score at least % points in set %', v_win_threshold, v_set_index;
      end if;

      if v_winner_score >= v_win_threshold and (v_winner_score - v_loser_score) < 2 then
        raise exception 'set must be won by at least 2 points in set %', v_set_index;
      end if;

      if v_winner_score > v_win_threshold and (v_winner_score - v_loser_score) <> 2 then
        raise exception 'deuce sets must be won by exactly 2 points in set %', v_set_index;
      end if;
    end;
  end loop;
end;
$$;
comment on function check_set_scores(jsonb, smallint, smallint) is 'S65: validates set_scores against the final scores (structure, 3-5 sets, winner has 3, consistency with home and away score, per-set volleyball rules). Shared by validate_set_scores (trigger) and submit_match_result, so the messages are identical. Internal: no client execute.';

revoke execute on function check_set_scores(jsonb, smallint, smallint) from public, anon, authenticated;

--
-- 2. the trigger keeps its name and behaviour; the rules live in check_set_scores
--
-- security definer: the client invoking the trigger holds no execute on check_set_scores
create or replace function validate_set_scores()
returns trigger
language plpgsql
security definer
set search_path = public
as $$
begin
  if new.set_scores is null then
    return new;
  end if;

  perform public.check_set_scores(new.set_scores, new.home_score, new.away_score);
  return new;
end;
$$;
comment on function validate_set_scores() is 'Validates matches.set_scores through check_set_scores (S65): structure, 3-5 sets, winner has 3, consistency with home/away score, per-set volleyball rules.';

--
-- 3. match_result_proposals
--
create table match_result_proposals (
  match_id uuid primary key references matches(id) on delete cascade,  -- one proposal per match: pending, then decided
  home_score smallint not null,
  away_score smallint not null,
  set_scores jsonb not null,
  -- null when the referee account is deleted: the proposal stays for the league (account deletion is not blocked)
  submitted_by uuid null references auth.users(id) on delete set null,
  submitted_at timestamp with time zone not null default now(),
  status text not null default 'pending' check (status in ('pending', 'approved', 'rejected')),
  decided_by uuid null references auth.users(id) on delete set null,
  decided_at timestamp with time zone null,
  reject_reason text null check (reject_reason is null or char_length(reject_reason) <= 500)
);
comment on table match_result_proposals is 'S65: a result submitted by the confirmed referee of a match, waiting for the league owner or admin (approve_match_result or reject_match_result). The match stays unfinished until approval. Written only by RPCs.';
comment on column match_result_proposals.submitted_by is 'The referee who submitted (null after the account is deleted). Set null, not restricted, so account deletion is not blocked by a pending proposal.';

alter table match_result_proposals enable row level security;

-- the league owner or admin, and the submitting referee, read the proposal; nobody writes it directly
create policy match_result_proposals_select on match_result_proposals for select to authenticated
  using (submitted_by = (select auth.uid()) or public.is_match_owner(match_id));

revoke all on match_result_proposals from anon, authenticated;
grant select on match_result_proposals to authenticated;

--
-- 4. the log names the referee of an approved proposal
--
alter table match_result_log
  add column source text null check (source in ('referee_proposal')),
  add column referee_user_id uuid null references auth.users(id) on delete set null;
comment on column match_result_log.source is 'Where the result came from when it is not a direct entry: referee_proposal (approved through approve_match_result), otherwise null';
comment on column match_result_log.referee_user_id is 'The referee whose proposal was approved (source referee_proposal); null otherwise or when the account is deleted';

--
-- 5. live lock: a match is live while started and not FINISHED, unless its proposal is decided as rejected or
--    approved (a pending proposal keeps the lock: the owner decides first). The S86 rules are otherwise unchanged.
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

  -- a started match that is FINISHED cannot be reopened by a client (the referee's result stands
  -- until a correction keeps it FINISHED, decision 0002)
  if old.started_at is not null
     and old.status = 'FINISHED'
     and new.status <> 'FINISHED' then
    raise exception 'match_is_live';
  end if;

  -- live only: started, not FINISHED and no decided proposal (S65)
  if old.started_at is not null
     and old.status <> 'FINISHED'
     and not exists (
       select 1 from match_result_proposals p
       where p.match_id = old.id and p.status in ('approved', 'rejected')
     )
     and (new.status is distinct from old.status
          or new.home_score is distinct from old.home_score
          or new.away_score is distinct from old.away_score
          or new.set_scores is distinct from old.set_scores) then
    raise exception 'match_is_live';
  end if;

  return new;
end;
$$;
comment on function guard_live_match() is 'BEFORE INSERT OR UPDATE on matches. Without the RPC bypass (app.referee_rpc = on and a non-client current_user): rejects setting started_at, started_by or stats_status; reopening a started FINISHED match; and status, home_score, away_score, set_scores while a match is live (started, not FINISHED, no approved or rejected proposal, S65).';

--
-- 6. RPCs
--

-- push_match_live (S63 body) refuses while a proposal is pending or rejected (S65)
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
  v_proposal_status text;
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

  -- S65: the result is with the owner; no more live updates
  select status into v_proposal_status from match_result_proposals where match_id = p_match_id;
  if v_proposal_status = 'pending' then
    raise exception 'result_pending';
  elsif v_proposal_status = 'rejected' then
    raise exception 'result_rejected';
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
comment on function push_match_live(uuid, integer, jsonb) is 'Confirmed referee (S63): stores the live state when p_rev is higher than the stored rev (cap 1000000), otherwise returns the stored row. Raises result_pending or result_rejected once a proposal exists (S65); invalid_live_payload for out-of-range or malformed values, or completed_sets whose length is not current_set - 1 (or current_set when one side has 3 sets).';

-- submit_match_result: a proposal, not a result (S65). The return type changes, so the function is dropped first.
drop function submit_match_result(uuid, smallint, smallint, jsonb);

create function submit_match_result(
  p_match_id uuid,
  p_home_score smallint,
  p_away_score smallint,
  p_set_scores jsonb
)
returns jsonb
language plpgsql
security definer
set search_path = public
as $$
declare
  v_uid uuid := auth.uid();
  v_match matches%rowtype;
  v_existing_status text;
  v_recipient uuid;
  v_league_name text;
  v_team_a text;
  v_team_b text;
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

  -- a decided or pending proposal is refused before the payload is looked at
  select status into v_existing_status from match_result_proposals where match_id = p_match_id;
  if v_existing_status = 'pending' then
    raise exception 'result_pending';
  elsif v_existing_status = 'rejected' then
    raise exception 'result_rejected';
  elsif v_existing_status is not null then
    raise exception 'match_finished';
  end if;

  -- the same rules and messages as the matches trigger; nothing is written to matches here
  perform public.check_set_scores(p_set_scores, p_home_score, p_away_score);

  insert into match_result_proposals (match_id, home_score, away_score, set_scores, submitted_by)
  values (p_match_id, p_home_score, p_away_score, p_set_scores, v_uid);

  -- one mail per league owner and admin, in the same transaction (S104 outbox)
  select left(regexp_replace(l.name, '[[:cntrl:]]', ' ', 'g'), 200),
         left(regexp_replace(h.name, '[[:cntrl:]]', ' ', 'g'), 200),
         left(regexp_replace(a.name, '[[:cntrl:]]', ' ', 'g'), 200)
    into v_league_name, v_team_a, v_team_b
    from matches m
    join leagues l on l.id = m.league_id
    join teams h on h.id = m.home_team_id
    join teams a on a.id = m.away_team_id
   where m.id = p_match_id;

  for v_recipient in
    select lm.user_id from league_members lm
     where lm.league_id = v_match.league_id and lm.role in ('owner', 'admin')
  loop
    perform public.enqueue_email(
      'result_awaiting_approval',
      v_recipient,
      null::text,
      jsonb_build_object(
        'leagueName', v_league_name,
        'teamA', v_team_a,
        'teamB', v_team_b,
        'matchId', p_match_id::text
      ),
      'result_awaiting_approval:' || p_match_id::text || ':' || v_recipient::text
    );
  end loop;

  return jsonb_build_object('status', 'pending_approval');
end;
$$;
comment on function submit_match_result(uuid, smallint, smallint, jsonb) is 'Confirmed referee (S65): stores a proposal (pending) for a started match, validated by check_set_scores; the match stays unfinished and standings do not change. Mails each league owner and admin. Returns {"status":"pending_approval"}. Raises result_pending or result_rejected for a second submission, match_finished after approval.';

revoke all on function submit_match_result(uuid, smallint, smallint, jsonb) from public, anon;
grant execute on function submit_match_result(uuid, smallint, smallint, jsonb) to authenticated;

-- approve_match_result: owner or admin. Writes the result through the normal path (bypass for the referee RPC
-- only), so the standings, league status and result log triggers run as before.
create function approve_match_result(p_match_id uuid)
returns void
language plpgsql
security definer
set search_path = public
as $$
declare
  v_uid uuid := auth.uid();
  v_match matches%rowtype;
  v_proposal match_result_proposals%rowtype;
begin
  if v_uid is null then
    raise exception 'not_authenticated' using errcode = '42501';
  end if;

  select * into v_match from matches where id = p_match_id for update;
  if not found or not public.has_league_role(v_match.league_id, array['owner', 'admin']::public.league_role[]) then
    raise exception 'not_league_admin' using errcode = '42501';
  end if;

  select * into v_proposal from match_result_proposals where match_id = p_match_id for update;
  if not found or v_proposal.status <> 'pending' then
    raise exception 'result_not_pending';
  end if;

  perform set_config('app.referee_rpc', 'on', true);
  update matches
  set status = 'FINISHED',
      home_score = v_proposal.home_score,
      away_score = v_proposal.away_score,
      set_scores = v_proposal.set_scores
  where id = p_match_id;
  perform set_config('app.referee_rpc', 'off', true);

  -- the log row this update wrote (changed_by = the approver); the referee is named here, not by a setting,
  -- so a client cannot label its own write as a proposal
  update match_result_log
  set source = 'referee_proposal',
      referee_user_id = v_proposal.submitted_by
  where id = (
    select mrl.id from match_result_log mrl
    where mrl.match_id = p_match_id and mrl.new_status = 'FINISHED'
    order by mrl.changed_at desc, mrl.id desc
    limit 1
  );

  delete from match_live where match_id = p_match_id;

  update match_result_proposals
  set status = 'approved',
      decided_by = v_uid,
      decided_at = now()
  where match_id = p_match_id;
end;
$$;
comment on function approve_match_result(uuid) is 'League owner or admin (S65): approves the pending proposal. Writes status FINISHED and the scores through the referee RPC bypass (triggers run as usual), tags the log row with source referee_proposal and the referee, removes match_live. Raises not_league_admin or result_not_pending.';

revoke all on function approve_match_result(uuid) from public, anon;
grant execute on function approve_match_result(uuid) to authenticated;

-- reject_match_result: owner or admin. The match stays unfinished (started_at kept); the owner may enter the
-- result through the normal entry path. The referee may not resubmit.
create function reject_match_result(p_match_id uuid, p_reason text)
returns void
language plpgsql
security definer
set search_path = public
as $$
declare
  v_uid uuid := auth.uid();
  v_match matches%rowtype;
  v_proposal match_result_proposals%rowtype;
  v_reason text := nullif(btrim(regexp_replace(coalesce(p_reason, ''), '[[:cntrl:]]', ' ', 'g')), '');
begin
  if v_uid is null then
    raise exception 'not_authenticated' using errcode = '42501';
  end if;

  select * into v_match from matches where id = p_match_id for update;
  if not found or not public.has_league_role(v_match.league_id, array['owner', 'admin']::public.league_role[]) then
    raise exception 'not_league_admin' using errcode = '42501';
  end if;

  select * into v_proposal from match_result_proposals where match_id = p_match_id for update;
  if not found or v_proposal.status <> 'pending' then
    raise exception 'result_not_pending';
  end if;
  if v_reason is not null and char_length(v_reason) > 500 then
    raise exception 'invalid_reject_reason';
  end if;

  update match_result_proposals
  set status = 'rejected',
      decided_by = v_uid,
      decided_at = now(),
      reject_reason = v_reason
  where match_id = p_match_id;

  delete from match_live where match_id = p_match_id;
end;
$$;
comment on function reject_match_result(uuid, text) is 'League owner or admin (S65): rejects the pending proposal (reason optional, 500 characters). Removes match_live, so the match is no longer live and the owner may enter the result. The referee may not resubmit.';

revoke all on function reject_match_result(uuid, text) from public, anon;
grant execute on function reject_match_result(uuid, text) to authenticated;

-- set_match_stats_status (S63 body): the 24-hour window after the finish starts at the approved proposal's submitted_at
create or replace function set_match_stats_status(p_match_id uuid, p_status text)
returns void
language plpgsql
security definer
set search_path = public
as $$
declare
  v_uid uuid := auth.uid();
  v_match matches%rowtype;
  v_window_start timestamp with time zone;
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

  -- the window starts at the submission of the match's proposal (pending or approved); without one
  -- (an owner entry, or a rejected proposal) it starts at the finish, as in S63
  select p.submitted_at into v_window_start
    from match_result_proposals p
   where p.match_id = p_match_id and p.status in ('pending', 'approved');
  if v_window_start is null then
    select max(changed_at) into v_window_start
      from match_result_log
     where match_id = p_match_id and new_status = 'FINISHED';
  end if;

  if not (
    (v_match.started_at is not null and v_match.status = 'SCHEDULED')
    or (v_match.status = 'FINISHED' and v_window_start > now() - interval '24 hours')
  ) then
    raise exception 'stats_status_window_closed';
  end if;

  perform set_config('app.referee_rpc', 'on', true);
  update matches set stats_status = p_status where id = p_match_id;
  perform set_config('app.referee_rpc', 'off', true);
end;
$$;
comment on function set_match_stats_status(uuid, text) is 'Confirmed referee (S63, S65): flags statistics as recording or available, while live, or within 24 hours of the match proposal submission (pending or approved), else of the finish (S63 log).';

-- abort_live_match (S86 body, owner or admin as in S56): refused while the result is with the owner (S65)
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

  -- owner or admin of the match's league (S56, 20261214140100)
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
  if exists (select 1 from match_result_proposals p where p.match_id = p_match_id and p.status = 'pending') then
    raise exception 'result_pending';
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
comment on function abort_live_match(uuid) is 'League owner or admin: undoes a start (clears started_at, started_by, stats_status), deletes match_live and match_referees, revokes open invites. Refused with result_pending while a proposal awaits the decision (S65).';
