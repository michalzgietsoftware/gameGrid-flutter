-- migration: 20261214190000_finished_match_guards.sql
-- purpose: S124. Closes three ways around the S69 one-time result for the API roles (owner and admin):
--          deleting a FINISHED match (the delete cascades the S70 log), swapping its teams with a plain
--          update (not logged), and inserting a new match that already carries a result.
-- spec: specification/2026-12-14_1130-finished-match-delete-and-team-guard.md (S124)
-- contents:
--   1. guard_finished_match_delete (BEFORE DELETE on matches): a FINISHED match cannot be deleted by an
--      API role (P0001 finished_match_protected). A cascade from a deleted league (the league row is gone)
--      stays allowed.
--   2. guard_match_identity (BEFORE UPDATE on matches, sibling of guard_finished_result, S69 untouched):
--      home_team_id and away_team_id of a FINISHED match cannot change (P0001 finished_match_teams_locked);
--      league_id never changes for an API role (42501 match_league_immutable).
--   3. guard_match_insert (BEFORE INSERT on matches): an API role inserts only SCHEDULED matches with
--      null home_score, away_score and set_scores (P0001 match_insert_not_scheduled).
-- scope rule (decision, S124 Backtrack): the three guards apply only when current_user is authenticated or
--   anon, like the other guards. Maintenance as postgres or service_role is not guarded. A SECURITY DEFINER
--   function runs as its owner (postgres), so it is outside these guards too; the referee RPCs and
--   correct_match_result do not delete, insert or move teams.
-- The S69 bypass (app.result_correction) is not touched: these guards never look at scores or the GUC.
-- The applied migrations are not edited.

--
-- 1. delete of a FINISHED match
--
create function public.guard_finished_match_delete()
returns trigger
language plpgsql
set search_path = ''
as $$
begin
  if current_user not in ('authenticated', 'anon') then
    return old;
  end if;

  if old.status is distinct from 'FINISHED' then
    return old;
  end if;

  -- cascade from a league delete: the league row is already gone (same test as teams_guard_league_planned, S56)
  if not exists (select 1 from public.leagues l where l.id = old.league_id) then
    return old;
  end if;

  raise exception 'finished_match_protected' using errcode = 'P0001';
end;
$$;
comment on function public.guard_finished_match_delete() is 'S124: BEFORE DELETE on matches. For authenticated and anon, a FINISHED match cannot be deleted (P0001 finished_match_protected), except when its league is being deleted (cascade). Other roles (postgres, service_role) are not guarded.';

revoke execute on function public.guard_finished_match_delete() from public, anon, authenticated;

create trigger trigger_guard_finished_match_delete
  before delete on public.matches
  for each row execute function public.guard_finished_match_delete();

--
-- 2. teams and league of a match
--
create function public.guard_match_identity()
returns trigger
language plpgsql
set search_path = ''
as $$
begin
  if current_user not in ('authenticated', 'anon') then
    return new;
  end if;

  if new.league_id is distinct from old.league_id then
    raise exception 'match_league_immutable' using errcode = '42501';
  end if;

  if old.status = 'FINISHED'
     and (new.home_team_id is distinct from old.home_team_id
          or new.away_team_id is distinct from old.away_team_id) then
    raise exception 'finished_match_teams_locked' using errcode = 'P0001';
  end if;

  return new;
end;
$$;
comment on function public.guard_match_identity() is 'S124: BEFORE UPDATE on matches (sibling of guard_finished_result). For authenticated and anon: league_id never changes (42501 match_league_immutable); home_team_id and away_team_id of a FINISHED match cannot change (P0001 finished_match_teams_locked). Other roles are not guarded.';

revoke execute on function public.guard_match_identity() from public, anon, authenticated;

create trigger trigger_guard_match_identity
  before update on public.matches
  for each row execute function public.guard_match_identity();

--
-- 3. insert of a match: SCHEDULED without a result
--
create function public.guard_match_insert()
returns trigger
language plpgsql
set search_path = ''
as $$
begin
  if current_user not in ('authenticated', 'anon') then
    return new;
  end if;

  if new.status is distinct from 'SCHEDULED'
     or new.home_score is not null
     or new.away_score is not null
     or new.set_scores is not null then
    raise exception 'match_insert_not_scheduled' using errcode = 'P0001';
  end if;

  return new;
end;
$$;
comment on function public.guard_match_insert() is 'S124: BEFORE INSERT on matches. For authenticated and anon: only SCHEDULED matches without scores or set_scores (P0001 match_insert_not_scheduled). A FINISHED result comes only from the result paths. Other roles are not guarded.';

revoke execute on function public.guard_match_insert() from public, anon, authenticated;

create trigger trigger_guard_match_insert
  before insert on public.matches
  for each row execute function public.guard_match_insert();
