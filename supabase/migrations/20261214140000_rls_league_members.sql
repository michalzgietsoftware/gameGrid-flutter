-- migration: 20261214140000_rls_league_members.sql
-- purpose: S56 slice A. Authorization moves from leagues.user_id to league_members (S54) and the
--          role helpers (S55). Policies keep their names; DB guards for team lifecycle and league
--          ownership fields are added.
-- spec: specification/2026-12-06_1335-rls-policies-rewrite.md (S56), docs/rbac.md (permission matrix)
-- contents:
--   - leagues: select (public or member), update (owner, admin), delete (owner); insert unchanged (creator)
--   - teams and matches: insert, update, delete by owner or admin (matches keep the home/away team checks)
--   - match_result_log_select: owner or admin
--   - league_members_select_admin: owner or admin read every membership row of their league
--   - is_match_owner(uuid): owner or admin of the match's league (used by match_referees policies)
--   - trigger teams_guard_league_planned: team writes only while the league is PLANNED (S22 open question)
--   - trigger leagues_guard_owner_fields: archived_at only for the owner; user_id only in profile deletion
-- rules:
--   - policy names are kept; each changed policy is dropped by its exact name and created again
--   - leagues.user_id remains only in leagues_insert (the creator; no membership row exists before the
--     insert) and in league_members_select_own (S54)
--   - new functions: security invoker unless stated, set search_path = '', every name qualified
--   - rollback: the rollback SQL is attached to the S56 PR description (restores the previous policies and is_match_owner)

--
-- 1. leagues
--
-- visibility: anyone reads a public league; a member (any role) reads a private one.
-- The creator clause (user_id = auth.uid()) is needed only for insert ... returning by the creator: that
-- returned row is checked against this policy before the AFTER INSERT owner trigger has written the owner row.
-- It adds no access: user_id is immutable after insert (leagues_guard_owner_fields) and every league has its
-- owner row (S54 trigger, backfill), so a creator is always a member.
drop policy leagues_select on public.leagues;
create policy leagues_select on public.leagues for select to anon, authenticated
  using (is_public = true or public.is_league_member(id) or user_id = auth.uid());
comment on policy leagues_select on public.leagues is 'S56: public leagues for everyone; private leagues for members. The user_id = auth.uid() clause exists only so the creator can read back its own league from insert ... returning (checked before the owner row is written); user_id is immutable, so it grants nothing beyond membership.';

-- creator insert: kept as is. No membership row exists yet when the row is inserted; the AFTER INSERT
-- trigger add_league_owner_member creates the owner row in the same transaction (S54).
comment on policy leagues_insert on public.leagues is 'S56: the only policy that still reads leagues.user_id. The creator inserts the league; the owner membership row is created by the insert trigger, after this check.';

-- settings, status and visibility: owner and admin (permission matrix, docs/rbac.md)
drop policy leagues_update on public.leagues;
create policy leagues_update on public.leagues for update to authenticated
  using (public.has_league_role(id, array['owner', 'admin']::public.league_role[]))
  with check (public.has_league_role(id, array['owner', 'admin']::public.league_role[]));

-- delete (and therefore hard delete of the league and its cascade): owner only
drop policy leagues_delete on public.leagues;
create policy leagues_delete on public.leagues for delete to authenticated
  using (public.has_league_role(id, array['owner']::public.league_role[]));

--
-- 2. teams (teams_select is unchanged: it follows leagues_select through the nested subquery)
--
drop policy teams_insert on public.teams;
create policy teams_insert on public.teams for insert to authenticated
  with check (public.has_league_role(league_id, array['owner', 'admin']::public.league_role[]));

drop policy teams_update on public.teams;
create policy teams_update on public.teams for update to authenticated
  using (public.has_league_role(league_id, array['owner', 'admin']::public.league_role[]))
  with check (public.has_league_role(league_id, array['owner', 'admin']::public.league_role[]));

drop policy teams_delete on public.teams;
create policy teams_delete on public.teams for delete to authenticated
  using (public.has_league_role(league_id, array['owner', 'admin']::public.league_role[]));

--
-- 3. matches (matches_select and matches_select_assigned are unchanged)
--
drop policy matches_insert on public.matches;
create policy matches_insert on public.matches for insert to authenticated
  with check (
    public.has_league_role(matches.league_id, array['owner', 'admin']::public.league_role[])
    and exists (select 1 from teams where teams.id = matches.home_team_id and teams.league_id = matches.league_id)
    and exists (select 1 from teams where teams.id = matches.away_team_id and teams.league_id = matches.league_id)
  );

drop policy matches_update on public.matches;
create policy matches_update on public.matches for update to authenticated
  using (public.has_league_role(matches.league_id, array['owner', 'admin']::public.league_role[]))
  with check (
    public.has_league_role(matches.league_id, array['owner', 'admin']::public.league_role[])
    and exists (select 1 from teams where teams.id = matches.home_team_id and teams.league_id = matches.league_id)
    and exists (select 1 from teams where teams.id = matches.away_team_id and teams.league_id = matches.league_id)
  );

drop policy matches_delete on public.matches;
create policy matches_delete on public.matches for delete to authenticated
  using (public.has_league_role(matches.league_id, array['owner', 'admin']::public.league_role[]));

--
-- 4. match_result_log: owner and admin read the log (written by the SECURITY DEFINER trigger only)
--
drop policy match_result_log_select on public.match_result_log;
create policy match_result_log_select on public.match_result_log for select to authenticated
  using (public.has_league_role(match_result_log.league_id, array['owner', 'admin']::public.league_role[]));

--
-- 5. league_members: keep the own-row policy (S54) and let owner and admin read every row of their league.
-- No write policy: membership rows are written only by the owner trigger and by later member management.
--
create policy league_members_select_admin on public.league_members for select to authenticated
  using (public.has_league_role(league_members.league_id, array['owner', 'admin']::public.league_role[]));

--
-- 6. is_match_owner: used by match_referees_select_owner and match_referees_delete_owner.
-- Same signature, stable, security definer, search_path = public, same grants (CREATE OR REPLACE keeps them).
-- The check moves from leagues.user_id to the league role: owner or admin of the match's league.
-- The name is kept (the policies depend on it); the meaning is "league manager of the match".
--
create or replace function is_match_owner(p_match_id uuid)
returns boolean
language sql
stable
security definer
set search_path = public
as $$
  select exists (
    select 1
    from matches m
    where m.id = p_match_id
      and public.has_league_role(m.league_id, array['owner', 'admin']::public.league_role[])
  );
$$;
comment on function is_match_owner(uuid) is 'True when the caller is owner or admin of the league of the match (S56, league_members). Used by RLS policies only.';

--
-- 7. teams lifecycle guard (S22 open question, S56): team writes only while the league is PLANNED.
-- The client already gates with LeagueRules.canModifyTeams; this enforces the same rule in the database.
-- SECURITY INVOKER: the league is read with a plain select (RLS applies, a league the caller cannot see is
-- treated as not planned, so the write is refused).
-- A league delete cascades to its teams; the league row is already gone then, so a DELETE of a team whose
-- league is not found is allowed (the league delete itself was authorized by leagues_delete).
--
create function public.guard_team_league_planned()
returns trigger
language plpgsql
set search_path = ''
as $$
declare
  v_league_id uuid;
  v_status public.league_status;
begin
  if tg_op = 'UPDATE' and new.league_id is distinct from old.league_id then
    raise exception 'team_league_immutable' using errcode = '42501';
  end if;

  v_league_id := case when tg_op = 'DELETE' then old.league_id else new.league_id end;

  select l.status into v_status
  from public.leagues l
  where l.id = v_league_id;

  if not found then
    if tg_op = 'DELETE' then
      return old;  -- cascade from a league delete: the league row is already removed
    end if;
    raise exception 'league_not_planned' using errcode = '42501';
  end if;

  if v_status <> 'PLANNED' then
    raise exception 'league_not_planned' using errcode = '42501';
  end if;

  if tg_op = 'DELETE' then
    return old;
  end if;
  return new;
end;
$$;
comment on function public.guard_team_league_planned() is 'S56: refuses insert, update and delete of a team unless its league is PLANNED (errcode 42501, league_not_planned). A team may not move to another league (team_league_immutable). Invoker, search_path empty.';

create trigger teams_guard_league_planned
  before insert or update or delete on public.teams
  for each row execute function public.guard_team_league_planned();

--
-- 8. leagues ownership fields guard (S56):
--   - archived_at may change only for the owner (spec open question: archiving is owner only)
--   - user_id (the creator) is immutable, except while handle_profile_deletion hands the league to the
--     archive user (transaction-local flag app.archiving_profile, the same flag handle_audit_fields honours)
-- SECURITY INVOKER: has_league_role reads the membership of auth.uid().
--
create function public.guard_league_owner_fields()
returns trigger
language plpgsql
set search_path = ''
as $$
begin
  if new.archived_at is distinct from old.archived_at
     and not public.has_league_role(old.id, array['owner']::public.league_role[]) then
    raise exception 'league_archive_owner_only' using errcode = '42501';
  end if;

  -- the bypass needs the flag AND a non-client current_user: handle_profile_deletion is SECURITY DEFINER
  -- (current_user = the function owner), a client's own set_config alone does not lift the guard
  if new.user_id is distinct from old.user_id
     and not (coalesce(current_setting('app.archiving_profile', true), '') = 'on'
              and current_user not in ('authenticated', 'anon')) then
    raise exception 'league_creator_immutable' using errcode = '42501';
  end if;

  return new;
end;
$$;
comment on function public.guard_league_owner_fields() is 'S56: archived_at changes only by the league owner; leagues.user_id changes only during profile deletion (app.archiving_profile = on). Invoker, search_path empty.';

create trigger leagues_guard_owner_fields
  before update on public.leagues
  for each row execute function public.guard_league_owner_fields();
