-- migration: 20261208140100_referee_link_schema_fixes.sql
-- purpose: S86 slice A1a verifier fixes, applied on top of 20261208140000_referee_link_schema.sql (not edited).
-- contents:
--   1. guard_live_match runs BEFORE INSERT OR UPDATE: an owner insert cannot forge live state
--      (started_at, started_by, stats_status) through matches_insert.
--   2. the guard lets the FK action "started_by on delete set null" through (deleting an auth user who
--      started a match), when that action only clears started_by.
--   3. match_referee_invites.created_by and claimed_by: nullable, on delete set null, so deleting
--      an owner or a referee who issued or claimed an invite is not blocked.
--   4. unique index on match_referee_invites(token_hash).

--
-- 1 and 2: guard function (create or replace keeps the privileges of the first migration; revoke restated)
--
create or replace function guard_live_match()
returns trigger
language plpgsql
set search_path = public
as $$
begin
  if coalesce(current_setting('app.referee_rpc', true), '') = 'on' then
    return new;
  end if;

  if tg_op = 'INSERT' then
    if new.started_at is not null or new.started_by is not null or new.stats_status <> 'none' then
      raise exception 'match_state_rpc_only';
    end if;
    return new;
  end if;

  -- UPDATE. started_by may only be cleared (FK set null when the auth user is deleted); no other change
  -- of started_by, and no change of started_at or stats_status, is allowed without the RPC setting.
  if new.started_at is distinct from old.started_at
     or new.stats_status is distinct from old.stats_status
     or (new.started_by is distinct from old.started_by
         and not (new.started_by is null and old.started_by is not null)) then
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
comment on function guard_live_match() is 'BEFORE INSERT OR UPDATE on matches. Without app.referee_rpc = on: rejects setting started_at, started_by or stats_status (insert, and update except clearing started_by), and status, home_score, away_score, set_scores while a match is live (started_at set).';

revoke execute on function guard_live_match() from public, anon, authenticated;

drop trigger if exists trigger_guard_live_match on matches;
create trigger trigger_guard_live_match
  before insert or update on matches
  for each row execute function guard_live_match();

--
-- 3: invites keep their rows when the issuing or claiming user is deleted
--
alter table match_referee_invites drop constraint match_referee_invites_created_by_fkey;
alter table match_referee_invites alter column created_by drop not null;
alter table match_referee_invites
  add constraint match_referee_invites_created_by_fkey
  foreign key (created_by) references auth.users(id) on delete set null;

alter table match_referee_invites drop constraint match_referee_invites_claimed_by_fkey;
alter table match_referee_invites
  add constraint match_referee_invites_claimed_by_fkey
  foreign key (claimed_by) references auth.users(id) on delete set null;

--
-- 4: a token hash identifies one invite
--
create unique index idx_match_referee_invites_token_hash on match_referee_invites(token_hash);
