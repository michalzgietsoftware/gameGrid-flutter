-- migration: 20261208130000_match_result_log.sql
-- purpose: S70, audit log of match result changes (decision Q-05 option b, docs/decisions/0002-results-overwrite-policy.md).
-- contents: table match_result_log (append-only for clients), AFTER UPDATE trigger on matches,
--           RLS (league owner may select; no client insert/update/delete), grants.
-- rules:
--   - a row is written only when status, home_score, away_score or set_scores change (IS DISTINCT FROM)
--   - kind 'entered': the first result (both scores were null, or the match becomes FINISHED for the first time)
--   - kind 'overwritten': any later change of the result
--   - changed_by = auth.uid() (null for service role, cron and other system writes)
--   - the generate_league_schedule RPC deletes and inserts, it never updates, so it never logs
--   - ON DELETE CASCADE from matches and leagues: deleting a match or a league removes its log
-- The applied baseline is not edited.

--
-- table
--
create table match_result_log (
  id uuid primary key default gen_random_uuid(),
  match_id uuid not null references matches(id) on delete cascade,
  league_id uuid not null references leagues(id) on delete cascade,
  kind text not null check (kind in ('entered', 'overwritten')),
  -- null for system writes (no auth.uid()); on delete set null so account deletion is not blocked
  changed_by uuid references auth.users(id) on delete set null,
  changed_at timestamp with time zone not null default now(),
  old_status match_status,
  new_status match_status not null,
  old_home_score smallint,
  new_home_score smallint,
  old_away_score smallint,
  new_away_score smallint,
  old_set_scores jsonb,
  new_set_scores jsonb
);
comment on table match_result_log is 'Append-only audit of match result changes (status, scores, set_scores). Written by trigger log_match_result_change; read by the league owner.';
comment on column match_result_log.kind is 'entered = first result of a match, overwritten = a later change of the result';

create index idx_match_result_log_match_id on match_result_log(match_id);
create index idx_match_result_log_league_id on match_result_log(league_id);

--
-- trigger function: SECURITY DEFINER because clients have no insert privilege on the log.
-- search_path is pinned; the function is not executable by clients (trigger firing does not need EXECUTE).
--
create function log_match_result_change()
returns trigger
language plpgsql
security definer
set search_path = public
as $$
declare
  v_kind text;
begin
  if old.status is not distinct from new.status
     and old.home_score is not distinct from new.home_score
     and old.away_score is not distinct from new.away_score
     and old.set_scores is not distinct from new.set_scores then
    return new;
  end if;

  if (old.home_score is null and old.away_score is null)
     or (old.status <> 'FINISHED' and new.status = 'FINISHED') then
    v_kind := 'entered';
  else
    v_kind := 'overwritten';
  end if;

  insert into match_result_log (
    match_id, league_id, kind, changed_by,
    old_status, new_status,
    old_home_score, new_home_score,
    old_away_score, new_away_score,
    old_set_scores, new_set_scores
  ) values (
    new.id, new.league_id, v_kind, auth.uid(),
    old.status, new.status,
    old.home_score, new.home_score,
    old.away_score, new.away_score,
    old.set_scores, new.set_scores
  );

  return new;
end;
$$;
comment on function log_match_result_change() is 'Writes a match_result_log row when status, home_score, away_score or set_scores change on matches (entered for the first result, overwritten afterwards).';

revoke execute on function log_match_result_change() from public, anon, authenticated;

create trigger trigger_log_match_result_change
  after update on matches
  for each row execute function log_match_result_change();

--
-- RLS: owner of the league may read; no insert, update or delete policy exists for clients.
-- Privileges are revoked as well, so a client write fails with "permission denied" (42501).
--
alter table match_result_log enable row level security;

create policy match_result_log_select on match_result_log for select to authenticated
  using (exists (select 1 from leagues where leagues.id = match_result_log.league_id and leagues.user_id = auth.uid()));

revoke all on match_result_log from anon, authenticated;
grant select on match_result_log to authenticated;
