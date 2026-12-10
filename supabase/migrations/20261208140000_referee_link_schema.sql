-- migration: 20261208140000_referee_link_schema.sql
-- purpose: S86 slice A1a (schema only), spec specification/2026-12-08_0950-referee-app-link-contract.md
--          sections 3 (tables and columns), 4 (lock trigger), 6 (RLS).
-- contents: match_referees, match_referee_invites, match_live, matches.started_at / started_by / stats_status,
--           RLS and grants for the new tables, helper functions for the policies, lock trigger on matches,
--           indexes. No RPCs here (slice A1b sets the transaction-local setting app.referee_rpc = 'on').
-- rules:
--   - no change to existing columns, the match_status enum or existing policies
--   - clients get SELECT only (RLS-filtered); all writes to the new tables go through RPCs (security definer, A1b)
--   - while a match is live (started_at is not null) status, home_score, away_score and set_scores can be
--     changed only with app.referee_rpc = 'on'; started_at, started_by and stats_status only with it too
-- The applied baseline is not edited.

--
-- matches: live state columns (the status enum is NOT touched, see spec section 3)
--
alter table matches
  add column started_at timestamp with time zone,
  add column started_by uuid references auth.users(id) on delete set null,
  add column stats_status text not null default 'none'
    check (stats_status in ('none', 'recording', 'available'));
comment on column matches.started_at is 'Set by the start_match RPC when the assigned referee starts the match. Not null = live (the status stays SCHEDULED until finished). Clients cannot write it directly.';
comment on column matches.started_by is 'User who started the match (the assigned referee). Set by the start_match RPC only.';
comment on column matches.stats_status is 'Flag only: none, recording or available (statistics are shared by the referee outside GameGrid). Set by the set_match_stats_status RPC only.';

--
-- match_referees: who referees which match (one row per assignment)
--
create table match_referees (
  match_id        uuid not null references matches(id) on delete cascade,
  referee_user_id uuid not null references auth.users(id) on delete cascade,
  assigned_by     uuid references auth.users(id) on delete set null, -- owner who issued the token; null for system
  assigned_at     timestamptz not null default now(),
  source          text not null default 'qr_claim' check (source in ('qr_claim', 'owner')),
  primary key (match_id, referee_user_id)
);
comment on table match_referees is 'Assignment of a referee user to one match (S86). Written only by RPCs; the referee reads own rows, the league owner reads and deletes rows of own matches.';

create index idx_match_referees_referee_user_id on match_referees(referee_user_id);

--
-- match_referee_invites: short-lived claim tokens, only the sha256 hash is stored
--
create table match_referee_invites (
  id          uuid primary key default gen_random_uuid(),
  match_id    uuid not null references matches(id) on delete cascade,
  token_hash  bytea not null,                 -- sha256 of the token
  created_by  uuid not null references auth.users(id),
  created_at  timestamptz not null default now(),
  expires_at  timestamptz not null,
  revoked_at  timestamptz,
  claimed_by  uuid references auth.users(id),
  claimed_at  timestamptz
);
comment on table match_referee_invites is 'Referee claim tokens (S86), hash only. No client privilege or policy: created and claimed through RPCs only.';

create index idx_match_referee_invites_match_id on match_referee_invites(match_id);

--
-- match_live: live state of a match in progress, one row per live match (written only by RPCs)
--
create table match_live (
  match_id       uuid primary key references matches(id) on delete cascade,
  rev            integer not null,            -- strictly increasing, rejects stale writes
  home_is_team_a boolean not null,            -- VolleyRef team A = GameGrid home when true
  current_set    smallint not null check (current_set between 1 and 5),
  home_points    smallint not null check (home_points between 0 and 99),
  away_points    smallint not null check (away_points between 0 and 99),
  home_sets      smallint not null check (home_sets between 0 and 3),
  away_sets      smallint not null check (away_sets between 0 and 3),
  completed_sets jsonb not null default '[]'::jsonb, -- [{"home":25,"away":20}, ...]
  serving        text check (serving in ('home', 'away')),
  updated_at     timestamptz not null default now(),
  updated_by     uuid references auth.users(id) on delete set null
);
comment on table match_live is 'Live score of a match in progress (S86). Public read with the same visibility as matches; written only by RPCs (push_match_live, start_match, submit_match_result, abort_live_match).';

--
-- helper functions for the policies. Security definer so that the policy subqueries do not
-- recurse through the RLS of matches and match_referees (matches_select_assigned reads match_referees,
-- and the match_referees owner policy reads matches). Search path pinned; execute only for authenticated.
--
create function is_match_referee(p_match_id uuid)
returns boolean
language sql
stable
security definer
set search_path = public
as $$
  select exists (
    select 1 from match_referees
    where match_referees.match_id = p_match_id
      and match_referees.referee_user_id = auth.uid()
  );
$$;
comment on function is_match_referee(uuid) is 'True when the caller is assigned to the match (match_referees). Used by RLS policies only.';

create function is_match_owner(p_match_id uuid)
returns boolean
language sql
stable
security definer
set search_path = public
as $$
  select exists (
    select 1 from matches
    join leagues on leagues.id = matches.league_id
    where matches.id = p_match_id
      and leagues.user_id = auth.uid()
  );
$$;
comment on function is_match_owner(uuid) is 'True when the caller owns the league of the match. Used by RLS policies only.';

revoke execute on function is_match_referee(uuid) from public, anon;
revoke execute on function is_match_owner(uuid) from public, anon;
grant execute on function is_match_referee(uuid) to authenticated;
grant execute on function is_match_owner(uuid) to authenticated;

--
-- lock trigger on matches (spec section 4). SECURITY INVOKER: it only inspects the row and the setting.
-- While started_at is set, the owner's direct writes to status, scores and set_scores are rejected, so
-- the RPCs are the only writers of a live match. The RPCs set app.referee_rpc = 'on' transaction-locally.
-- started_at, started_by and stats_status can be written only with that setting, even before a match is live
-- (otherwise the owner could forge a live state through the matches_update policy).
--
create function guard_live_match()
returns trigger
language plpgsql
set search_path = public
as $$
begin
  if coalesce(current_setting('app.referee_rpc', true), '') = 'on' then
    return new;
  end if;

  if new.started_at is distinct from old.started_at
     or new.started_by is distinct from old.started_by
     or new.stats_status is distinct from old.stats_status then
    raise exception 'match_state_rpc_only';
  end if;

  if old.started_at is not null
     and (new.status is distinct from old.status
          or new.home_score is distinct from old.home_score
          or new.away_score is distinct from old.away_score
          or new.set_scores is distinct from old.set_scores) then
    raise exception 'match_is_live';
  end if;

  return new;
end;
$$;
comment on function guard_live_match() is 'Rejects client changes of started_at, started_by, stats_status (always) and of status, home_score, away_score, set_scores while a match is live, unless app.referee_rpc = on (set by the referee RPCs).';

revoke execute on function guard_live_match() from public, anon, authenticated;

create trigger trigger_guard_live_match
  before update on matches
  for each row execute function guard_live_match();

--
-- RLS
--
alter table match_referees enable row level security;
alter table match_referee_invites enable row level security;
alter table match_live enable row level security;

-- match_referees: the referee reads own rows; the league owner reads and deletes rows of own matches
create policy match_referees_select_self on match_referees for select to authenticated
  using (referee_user_id = auth.uid());
create policy match_referees_select_owner on match_referees for select to authenticated
  using (public.is_match_owner(match_referees.match_id));
create policy match_referees_delete_owner on match_referees for delete to authenticated
  using (public.is_match_owner(match_referees.match_id));

-- match_referee_invites: no policy at all (RLS on, no client access); privileges revoked below
-- match_live: same visibility as matches_select (the match is visible when its league is visible)
create policy match_live_select on match_live for select to anon, authenticated
  using (exists (
    select 1 from matches
    where matches.id = match_live.match_id
      and exists (select 1 from leagues where leagues.id = matches.league_id)
  ));
-- an assigned referee reads the live state of a match in a private league
create policy match_live_select_assigned on match_live for select to authenticated
  using (public.is_match_referee(match_live.match_id));

-- matches: an assigned referee may read that one match, even in a private league (S63 rule, early)
create policy matches_select_assigned on matches for select to authenticated
  using (public.is_match_referee(matches.id));

--
-- grants: the default privileges of the Supabase project give anon and authenticated full table access.
-- Revoke everything, then grant only what the policies above allow.
--
revoke all on match_referees from anon, authenticated;
grant select, delete on match_referees to authenticated;

revoke all on match_referee_invites from anon, authenticated;

revoke all on match_live from anon, authenticated;
grant select on match_live to anon, authenticated;
