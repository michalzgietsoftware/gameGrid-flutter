-- migration: 20261231100100_match_rules.sql
-- spec: specification/2026-12-29_1127-match-rules-schema-and-contract.md (S158), design record S145
--
-- Match rules (sets to win, set points, timeouts, substitutions, more keys later) as an extensible jsonb object per league
-- with an optional override per tournament stage, frozen on the match by start_match, checked by the result paths,
-- and sent to VolleyRef (claim header, my_assigned_matches, get_match_rules). Additive: existing leagues get the
-- defaults (best of 5), so every S63/S65/S86 behaviour stays as it was.
--   1. storage: leagues.match_rules, league_stages.match_rules, matches.match_rules
--   2. helpers: match_rules_defaults, valid_match_rules, complete_match_rules, resolve_match_rules, effective_match_rules
--   3. guards: valid shape and the lock (match_rules_locked) on leagues and league_stages
--   4. validation: check_set_scores with rules, validate_set_scores (snapshot when a match becomes FINISHED), submit_match_result
--   5. RPCs: start_match (freeze), push_match_live (ranges), abort_live_match (clears the snapshot), claim_match_referee
--      (rules in the header), my_assigned_matches (rules per row), get_match_rules (new)
--   6. league_standings: points for best of 3 (2:0 = 3, 2:1 = 2 and 1)
-- rules:
--   - applied migrations are not edited; the functions above are replaced here with the same grants
--   - the helper functions are internal (execute revoked from public, anon, authenticated) and called by security
--     definer code only; search_path is pinned everywhere
--   - clients cannot write matches.match_rules: the column is not in the column grants of 20261231100000 (S150)

--
-- 1. storage
--
alter table public.leagues add column match_rules jsonb not null default '{"format_version":1}'::jsonb;
comment on column public.leagues.match_rules is 'S158: match rules of the league (format_version 1; the allowed values are in valid_match_rules and contract section 3.9). Unknown keys are kept. Changes only while no match of the league has started or finished (match_rules_locked).';

alter table public.league_stages add column match_rules jsonb null;
comment on column public.league_stages.match_rules is 'S158: override of the league match rules for the matches of this stage (replaces the league object as a whole); null means no override. Changes only while no match of the stage has started or finished (match_rules_locked).';

alter table public.matches add column match_rules jsonb null check (match_rules is null or jsonb_typeof(match_rules) = 'object');
comment on column public.matches.match_rules is 'S158: frozen rules of the match (all v1 keys), written by start_match, and when a match is inserted as FINISHED or updated to FINISHED without a snapshot (owner entry). Matches finished before S158 keep null and read the league rules. Not writable by clients (no column grant).';

--
-- 2. helpers (internal)
--
create function public.match_rules_defaults()
returns jsonb
language sql
immutable
set search_path = ''
as $$
  select '{"format_version":1,"sets_to_win":3,"set_points":25,"deciding_set_points":15,"min_lead":2,"timeouts_per_set":2,"timeout_seconds":30,"substitutions_per_set":8,"technical_timeouts":false}'::jsonb;
$$;
comment on function public.match_rules_defaults() is 'S158: the defaults of every v1 key (best of 5, 25 and 15 points, 2 timeouts of 30 s, 8 substitutions, no technical timeouts). Internal.';
revoke execute on function public.match_rules_defaults() from public, anon, authenticated;

-- valid_match_rules: checks the keys GameGrid knows against the allowed values of format_version 1 and returns the
-- object with integral numbers normalised (2.0 becomes 2). Unknown keys are accepted and kept unchanged. A known key
-- with a wrong JSON type, null, a fraction or an unsupported value, and a value that is not an object, raise
-- invalid_match_rules.
create function public.valid_match_rules(p_rules jsonb)
returns jsonb
language plpgsql
immutable
set search_path = ''
as $$
declare
  v_out jsonb;
  v_key text;
  v_allowed numeric[];
  v_val jsonb;
  v_num numeric;
begin
  if p_rules is null or jsonb_typeof(p_rules) <> 'object' then
    raise exception 'invalid_match_rules';
  end if;

  v_out := p_rules;
  for v_key, v_allowed in
    select k.key, k.allowed
    from (values
      ('format_version', array[1]::numeric[]),
      ('sets_to_win', array[2, 3]::numeric[]),
      ('set_points', array[25]::numeric[]),
      ('deciding_set_points', array[15]::numeric[]),
      ('min_lead', array[2]::numeric[]),
      ('timeouts_per_set', array[2]::numeric[]),
      ('timeout_seconds', array[30, 60]::numeric[]),
      ('substitutions_per_set', array[6, 8]::numeric[])
    ) as k(key, allowed)
  loop
    if not (p_rules ? v_key) then
      continue;
    end if;
    v_val := p_rules -> v_key;
    if jsonb_typeof(v_val) <> 'number' then
      raise exception 'invalid_match_rules';
    end if;
    v_num := (v_val #>> '{}')::numeric;
    -- every allowed value is an integer, so `= any` also refuses a fraction such as 2.5
    if not (v_num = any (v_allowed)) then
      raise exception 'invalid_match_rules';
    end if;
    v_out := jsonb_set(v_out, array[v_key], to_jsonb(v_num::integer));
  end loop;

  -- v1 allows technical_timeouts false only
  if p_rules ? 'technical_timeouts' and (p_rules -> 'technical_timeouts') is distinct from 'false'::jsonb then
    raise exception 'invalid_match_rules';
  end if;

  return v_out;
end;
$$;
comment on function public.valid_match_rules(jsonb) is 'S158: validates a match rules object against format_version 1 (allowed values per known key, JSON type exact) and returns it with integral numbers normalised; unknown keys are kept. Raises invalid_match_rules (P0001) for a non-object or an unsupported value. Internal.';
revoke execute on function public.valid_match_rules(jsonb) from public, anon, authenticated;

-- complete_match_rules: the defaults with the given (valid) object on top; null or a non-object gives the defaults
create function public.complete_match_rules(p_rules jsonb)
returns jsonb
language sql
immutable
set search_path = ''
as $$
  select public.match_rules_defaults()
         || case when jsonb_typeof(p_rules) = 'object' then p_rules else '{}'::jsonb end;
$$;
comment on function public.complete_match_rules(jsonb) is 'S158: the match rules with the defaults filled in for absent keys; null or a non-object gives the defaults. Unknown keys are kept. Internal.';
revoke execute on function public.complete_match_rules(jsonb) from public, anon, authenticated;

-- resolve_match_rules: snapshot, else the stage override, else the league rules, with the defaults filled in
create function public.resolve_match_rules(p_league_id uuid, p_stage_id uuid, p_snapshot jsonb)
returns jsonb
language sql
stable
security definer
set search_path = ''
as $$
  select public.complete_match_rules(coalesce(
    p_snapshot,
    (select s.match_rules from public.league_stages s where s.id = p_stage_id and s.league_id = p_league_id),
    (select l.match_rules from public.leagues l where l.id = p_league_id)
  ));
$$;
comment on function public.resolve_match_rules(uuid, uuid, jsonb) is 'S158: the effective rules from the parts of a match: the snapshot, else the stage override (replaces the league object as a whole), else the league rules; defaults filled in. Security definer, search_path empty. Internal.';
revoke execute on function public.resolve_match_rules(uuid, uuid, jsonb) from public, anon, authenticated;

create function public.effective_match_rules(p_match_id uuid)
returns jsonb
language sql
stable
security definer
set search_path = ''
as $$
  select public.resolve_match_rules(m.league_id, m.stage_id, m.match_rules)
  from public.matches m
  where m.id = p_match_id;
$$;
comment on function public.effective_match_rules(uuid) is 'S158: the effective rules of a match: the snapshot, else the stage override, else the league rules, with the defaults filled in (all v1 keys, unknown keys kept). Null for an unknown match. Security definer, search_path empty. Internal: clients read it through claim_match_referee, my_assigned_matches and get_match_rules.';
revoke execute on function public.effective_match_rules(uuid) from public, anon, authenticated;

--
-- 3. guards: shape and lock
--    The rules of a league (or a stage) change only while no match in that scope has started or finished.
--
create function public.guard_league_match_rules()
returns trigger
language plpgsql
security definer
set search_path = ''
as $$
begin
  new.match_rules := public.valid_match_rules(new.match_rules);
  if tg_op = 'UPDATE'
     and new.match_rules is distinct from old.match_rules
     and exists (
       select 1 from public.matches m
       where m.league_id = old.id and (m.started_at is not null or m.status = 'FINISHED')
     ) then
    raise exception 'match_rules_locked' using errcode = '42501';
  end if;
  return new;
end;
$$;
comment on function public.guard_league_match_rules() is 'S158: validates and normalises leagues.match_rules (P0001 invalid_match_rules) and refuses a change once a match of the league has started or finished (42501 match_rules_locked). Security definer, search_path empty.';
revoke execute on function public.guard_league_match_rules() from public, anon, authenticated;

create trigger leagues_guard_match_rules
  before insert or update of match_rules on public.leagues
  for each row execute function public.guard_league_match_rules();

create function public.guard_stage_match_rules()
returns trigger
language plpgsql
security definer
set search_path = ''
as $$
begin
  -- null means no override; clearing it is a change like any other (it changes the rules of the stage matches)
  if new.match_rules is not null then
    new.match_rules := public.valid_match_rules(new.match_rules);
  end if;
  if tg_op = 'UPDATE'
     and new.match_rules is distinct from old.match_rules
     and exists (
       select 1 from public.matches m
       where m.stage_id = old.id and (m.started_at is not null or m.status = 'FINISHED')
     ) then
    raise exception 'match_rules_locked' using errcode = '42501';
  end if;
  return new;
end;
$$;
comment on function public.guard_stage_match_rules() is 'S158: validates and normalises league_stages.match_rules (null = no override; P0001 invalid_match_rules) and refuses a change once a match of the stage has started or finished (42501 match_rules_locked). Security definer, search_path empty.';
revoke execute on function public.guard_stage_match_rules() from public, anon, authenticated;

create trigger league_stages_guard_match_rules
  before insert or update of match_rules on public.league_stages
  for each row execute function public.guard_stage_match_rules();

--
-- 4. validation follows the rules
--
-- the three-argument form stays for the callers that pass no rules: it checks best of 5 (the defaults)
create or replace function check_set_scores(p_set_scores jsonb, p_home_score smallint, p_away_score smallint)
returns void
language plpgsql
set search_path = public
as $$
begin
  perform public.check_set_scores(p_set_scores, p_home_score, p_away_score, null::jsonb);
end;
$$;
comment on function check_set_scores(jsonb, smallint, smallint) is 'S65, S158: check_set_scores with the default rules (best of 5); a final score without set_scores is checked against sets_to_win 3. Internal: no client execute.';
revoke execute on function check_set_scores(jsonb, smallint, smallint) from public, anon, authenticated;

create function check_set_scores(p_set_scores jsonb, p_home_score smallint, p_away_score smallint, p_rules jsonb)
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
  v_is_deciding_set boolean;
  v_win_threshold integer;
  v_rules jsonb := public.complete_match_rules(p_rules);
  v_sets_to_win integer := (v_rules ->> 'sets_to_win')::integer;
  v_set_points integer := (v_rules ->> 'set_points')::integer;
  v_deciding_points integer := (v_rules ->> 'deciding_set_points')::integer;
begin
  if p_set_scores is null then
    -- a final score without sets (the app's "final score only" entry): the winner has sets_to_win sets, the loser fewer
    if p_home_score is not null and p_away_score is not null
       and not ((p_home_score = v_sets_to_win and p_away_score between 0 and v_sets_to_win - 1)
                or (p_away_score = v_sets_to_win and p_home_score between 0 and v_sets_to_win - 1)) then
      raise exception 'winner must have % sets and loser must have 0-% sets', v_sets_to_win, v_sets_to_win - 1;
    end if;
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

  if v_total_sets < v_sets_to_win or v_total_sets > 2 * v_sets_to_win - 1 then
    raise exception 'total sets must be between % and %', v_sets_to_win, 2 * v_sets_to_win - 1;
  end if;

  if not ((v_home_sets_won = v_sets_to_win and v_away_sets_won between 0 and v_sets_to_win - 1) or
          (v_away_sets_won = v_sets_to_win and v_home_sets_won between 0 and v_sets_to_win - 1)) then
    raise exception 'winner must have % sets and loser must have 0-% sets', v_sets_to_win, v_sets_to_win - 1;
  end if;

  if p_home_score is not null and p_away_score is not null then
    if p_home_score != v_home_sets_won or p_away_score != v_away_sets_won then
      raise exception 'set_scores must match final home_score (%) and away_score (%)', v_home_sets_won, v_away_sets_won;
    end if;
  end if;

  -- per-set rules: set_points (deciding_set_points in the deciding set), 2 point margin, exactly 2 after the threshold.
  -- The margin is the literal 2 on purpose: min_lead allows only 2 in format_version 1, and the messages stay as the
  -- contract lists them (a message template with the margin would change them for VolleyRef)
  for v_set in select jsonb_array_elements(p_set_scores -> 'sets')
  loop
    v_set_index := v_set_index + 1;
    v_is_deciding_set := (v_set_index = 2 * v_sets_to_win - 1 and v_total_sets = 2 * v_sets_to_win - 1);
    v_win_threshold := case when v_is_deciding_set then v_deciding_points else v_set_points end;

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
comment on function check_set_scores(jsonb, smallint, smallint, jsonb) is 'S65, S158: validates set_scores against the final scores and the match rules; a final score without set_scores (set_scores null, both scores set) is checked against sets_to_win (winner has sets_to_win, loser fewer) (structure, sets_to_win to 2 * sets_to_win - 1 sets, winner has sets_to_win, consistency with home and away score, per-set rules with deciding_set_points in the deciding set). Absent keys take the defaults (best of 5). Shared by validate_set_scores (trigger) and submit_match_result, so the messages are identical. Internal: no client execute.';

revoke execute on function check_set_scores(jsonb, smallint, smallint, jsonb) from public, anon, authenticated;

-- the trigger keeps its name; it passes the match rules, checks a final score without sets, and writes the snapshot
-- when a match becomes FINISHED (inserted as FINISHED or updated to FINISHED). Later updates of a finished row neither
-- check a final score nor write a snapshot: guard_finished_result only lets the correction path change a result, and
-- correct_match_result always sends set_scores.
create or replace function validate_set_scores()
returns trigger
language plpgsql
security definer
set search_path = public
as $$
declare
  v_rules jsonb := public.resolve_match_rules(new.league_id, new.stage_id, new.match_rules);
  v_becomes_finished boolean := new.status = 'FINISHED' and (tg_op = 'INSERT' or old.status is distinct from 'FINISHED');
begin
  -- S158: a result without a snapshot (the match never started in VolleyRef, owner entry) freezes the effective
  -- rules now, so a later rules change cannot reinterpret it. set_scores on an unfinished match are only checked.
  if v_becomes_finished and new.match_rules is null then
    new.match_rules := v_rules;
  end if;

  if new.set_scores is not null then
    perform public.check_set_scores(new.set_scores, new.home_score, new.away_score, v_rules);
  elsif v_becomes_finished then
    -- final score only: checked when the match becomes FINISHED, so an unrelated update of an older row passes
    perform public.check_set_scores(null, new.home_score, new.away_score, v_rules);
  end if;
  return new;
end;
$$;
comment on function validate_set_scores() is 'Validates matches.set_scores through check_set_scores against the match rules (S65, S158): structure, sets_to_win, consistency with home/away score, per-set volleyball rules. Writes the rules snapshot into matches.match_rules when the match becomes FINISHED and none exists. A final score without set_scores is checked against sets_to_win (winner has sets_to_win, loser fewer) when the match becomes FINISHED. Rows already FINISHED are not checked again.';

-- submit_match_result: the body of S65 with the frozen rules passed to check_set_scores

create or replace function submit_match_result(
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
  perform public.check_set_scores(
    p_set_scores, p_home_score, p_away_score,
    public.resolve_match_rules(v_match.league_id, v_match.stage_id, v_match.match_rules)
  );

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
comment on function submit_match_result(uuid, smallint, smallint, jsonb) is 'Confirmed referee (S65): stores a proposal (pending) for a started match, validated by check_set_scores against the frozen match rules (S158); the match stays unfinished and standings do not change. Mails each league owner and admin. Returns {"status":"pending_approval"}. Raises result_pending or result_rejected for a second submission, match_finished after approval.';

--
-- 5. RPCs
--

-- start_match: freezes the effective rules on the match (S158)
create or replace function start_match(p_match_id uuid, p_home_is_team_a boolean)
returns jsonb
language plpgsql
security definer
set search_path = public
as $$
declare
  v_uid uuid := auth.uid();
  v_match matches%rowtype;
  v_rules jsonb;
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

  -- S158: the effective rules are frozen on the match here (stage override, else league rules, defaults filled in).
  -- A snapshot left by an earlier start is ignored: abort_live_match clears it, so it cannot be stale.
  -- The league row (and the stage row) are locked first with FOR NO KEY UPDATE: a concurrent rules change waits for
  -- this transaction and its guard then sees the started match, and a change that committed first is read here, so
  -- the league never shows other rules than the frozen snapshot. FOR SHARE would deadlock two starts in one league:
  -- the after-update trigger on matches updates the league row and would need an upgrade of the share lock.
  perform 1 from leagues where id = v_match.league_id for no key update;
  if v_match.stage_id is not null then
    perform 1 from league_stages where id = v_match.stage_id for no key update;
  end if;
  v_rules := public.resolve_match_rules(v_match.league_id, v_match.stage_id, null);

  perform set_config('app.referee_rpc', 'on', true);
  update matches set started_at = now(), started_by = v_uid, match_rules = v_rules where id = p_match_id;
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
comment on function start_match(uuid, boolean) is 'Confirmed referee (S63): starts a scheduled match (sets started_at, freezes the effective match rules, creates match_live rev 0). Returns the live row.';

-- push_match_live: the ranges follow sets_to_win of the frozen rules (S158)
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
  v_sets_to_win integer;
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

  -- S158: the ranges follow the frozen rules (sets_to_win 2 or 3)
  v_sets_to_win := (public.resolve_match_rules(v_match.league_id, v_match.stage_id, v_match.match_rules) ->> 'sets_to_win')::integer;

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
  if not (referee_json_int_in_range(p_live -> 'current_set', 1, 2 * v_sets_to_win - 1)
          and referee_json_int_in_range(p_live -> 'home_points', 0, 99)
          and referee_json_int_in_range(p_live -> 'away_points', 0, 99)
          and referee_json_int_in_range(p_live -> 'home_sets', 0, v_sets_to_win)
          and referee_json_int_in_range(p_live -> 'away_sets', 0, v_sets_to_win)) then
    raise exception 'invalid_live_payload';
  end if;

  v_serving := p_live ->> 'serving';
  if v_serving is not null and v_serving not in ('home', 'away') then
    raise exception 'invalid_live_payload';
  end if;

  v_sets := p_live -> 'completed_sets';
  if v_sets is null or jsonb_typeof(v_sets) <> 'array' or jsonb_array_length(v_sets) > 2 * v_sets_to_win - 1 then
    raise exception 'invalid_live_payload';
  end if;
  -- the sets before the current one (current_set - 1); or, in the final state before submit_match_result
  -- (one side has won v_sets_to_win sets), all sets including the current one (current_set)
  if not (
    jsonb_array_length(v_sets) = (p_live ->> 'current_set')::integer - 1
    or (jsonb_array_length(v_sets) = (p_live ->> 'current_set')::integer
        and greatest((p_live ->> 'home_sets')::integer, (p_live ->> 'away_sets')::integer) = v_sets_to_win)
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
comment on function push_match_live(uuid, integer, jsonb) is 'Confirmed referee (S63): stores the live state when p_rev is higher than the stored rev (cap 1000000), otherwise returns the stored row. Raises result_pending or result_rejected once a proposal exists (S65); invalid_live_payload for out-of-range or malformed values, or completed_sets whose length is not current_set - 1 (or current_set when one side has sets_to_win sets); current_set and the set counts are limited by the frozen sets_to_win (S158).';

-- abort_live_match: also clears the frozen rules, so the next start freezes the rules of that time (S158)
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
      stats_status = 'none',
      match_rules = null
  where id = p_match_id;
  perform set_config('app.referee_rpc', 'off', true);

  delete from match_live where match_id = p_match_id;
  delete from match_referees where match_id = p_match_id;
  update match_referee_invites
  set revoked_at = now()
  where match_id = p_match_id and revoked_at is null and claimed_at is null;
end;
$$;
comment on function abort_live_match(uuid) is 'League owner or admin: undoes a start (clears started_at, started_by, stats_status and the frozen match_rules, S158), deletes match_live and match_referees, revokes open invites. Refused with result_pending while a proposal awaits the decision (S65).';

-- claim_match_referee: the success header (also on the repeat claim) carries the effective rules (S158)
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
    'status', m.status,
    'rules', public.effective_match_rules(m.id)
  ) into v_header
  from matches m
  join leagues l on l.id = m.league_id
  join teams th on th.id = m.home_team_id
  join teams ta on ta.id = m.away_team_id
  where m.id = p_match_id;

  return v_header;
end;
$$;
comment on function claim_match_referee(uuid, text) is 'Signed-in user with the referee role (S63): claims the match with a referee token (single use, 30 min to 24 h TTL) and becomes a confirmed referee. Returns the match header (with rules, S158), {"error":"referee_role_required"} without the role (no attempt recorded), or {"error":"invalid_or_expired_claim"} for any invalid token. Raises match_already_has_referee, match_finished, claim_rate_limited.';

-- my_assigned_matches: one more column (rules), so the function is dropped and created again with the same grants
drop function public.my_assigned_matches();

create function public.my_assigned_matches()
returns table (
  match_id uuid,
  league_id uuid,
  league_name text,
  home_team text,
  away_team text,
  scheduled_at timestamp with time zone,
  status text,
  referee_status text,
  rules jsonb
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
  select m.id,
         l.id,
         l.name::text,
         h.name::text,
         a.name::text,
         m.scheduled_at,
         m.status::text,
         mr.status::text,
         public.effective_match_rules(m.id)
    from public.match_referees mr
    join public.matches m on m.id = mr.match_id
    join public.leagues l on l.id = m.league_id
    join public.teams h on h.id = m.home_team_id
    join public.teams a on a.id = m.away_team_id
   where mr.referee_user_id = auth.uid()
     and mr.status in ('pending', 'confirmed')
     and m.status <> 'FINISHED'
   order by m.scheduled_at, m.id;
end;
$$;
comment on function public.my_assigned_matches() is 'S75, S158: the caller''s pending and confirmed assignments of matches that are not FINISHED, with the league id and name, both team names, scheduled_at, match status, referee_status and the effective match rules (all v1 keys, unknown keys kept). Errors: 42501 not_authenticated. Security definer, search_path public; a referee who is not a league member cannot read the league through RLS, so the function reads it as the owner.';

revoke all on function public.my_assigned_matches() from public, anon;
grant execute on function public.my_assigned_matches() to authenticated;

-- get_match_rules: the effective rules of one match for its confirmed referee, the league owner and admins
create function public.get_match_rules(p_match_id uuid)
returns jsonb
language plpgsql
stable
security definer
set search_path = public
as $$
declare
  v_uid uuid := auth.uid();
  v_league uuid;
begin
  if v_uid is null then
    raise exception 'not_authenticated' using errcode = '42501';
  end if;

  select m.league_id into v_league from matches m where m.id = p_match_id;
  if not found or not (
    exists (
      select 1 from match_referees mr
      where mr.match_id = p_match_id and mr.referee_user_id = v_uid and mr.status = 'confirmed'
    )
    or public.has_league_role(v_league, array['owner', 'admin']::public.league_role[])
  ) then
    raise exception 'not_match_referee' using errcode = '42501';
  end if;

  return public.effective_match_rules(p_match_id);
end;
$$;
comment on function public.get_match_rules(uuid) is 'S158: the effective rules of a match (the frozen snapshot, else the stage override, else the league rules; all v1 keys, unknown keys unchanged) for its confirmed referee, the league owner and admins. Errors: 42501 not_authenticated, 42501 not_match_referee (also for an unknown match, a viewer and a pending referee). Security definer, search_path public.';

revoke all on function public.get_match_rules(uuid) from public, anon;
grant execute on function public.get_match_rules(uuid) to authenticated;

--
-- 6. standings: best of 3 uses the same table pattern (2:0 = 3 points, 2:1 = 2 and 1); best of 5 is unchanged
--
create or replace view league_standings with (security_invoker = true) as
select
  t.league_id,
  t.id as team_id,
  count(m.id) filter (where m.status = 'FINISHED') as matches_played,
  sum(case when m.status = 'FINISHED' and m.home_team_id = t.id and m.home_score > m.away_score then 1
           when m.status = 'FINISHED' and m.away_team_id = t.id and m.away_score > m.home_score then 1
           else 0 end) as wins,
  sum(case when m.status = 'FINISHED'
           and ((m.home_team_id = t.id and m.home_score < m.away_score)
             or (m.away_team_id = t.id and m.away_score < m.home_score)) then 1
           else 0 end) as losses,
  sum(case when m.status <> 'FINISHED' then 0
           when m.home_team_id = t.id then
             case m.home_score
               when 3 then case when m.away_score in (0,1) then 3 when m.away_score = 2 then 2 end
               when 2 then case when m.away_score = 3 then 1 when m.away_score = 0 then 3 when m.away_score = 1 then 2 end
               when 1 then case when m.away_score = 2 then 1 end
             end
           when m.away_team_id = t.id then
             case m.away_score
               when 3 then case when m.home_score in (0,1) then 3 when m.home_score = 2 then 2 end
               when 2 then case when m.home_score = 3 then 1 when m.home_score = 0 then 3 when m.home_score = 1 then 2 end
               when 1 then case when m.home_score = 2 then 1 end
             end end) as points,
  sum(case when m.home_team_id = t.id then m.home_score when m.away_team_id = t.id then m.away_score end) as sets_won,
  sum(case when m.home_team_id = t.id then m.away_score when m.away_team_id = t.id then m.home_score end) as sets_lost
from teams t
left join matches m on m.home_team_id = t.id or m.away_team_id = t.id
group by t.league_id, t.id;
comment on view league_standings is 'provides aggregated standings for each team in a league (volleyball points: best of 5: 3-0/3-1 = 3, 3-2 = 2, 2-3 = 1; best of 3 (S158): 2-0 = 3, 2-1 = 2, 1-2 = 1). Runs with the caller''s RLS.';
