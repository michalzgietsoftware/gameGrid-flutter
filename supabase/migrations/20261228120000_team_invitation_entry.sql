-- migration: 20261228120000_team_invitation_entry.sql
-- purpose: S140. A league entry (teams) picked from an existing team profile is created together with its link
--          request, and marked as added for that invitation. Cancel (league owner or admin) removes such an entry
--          while the league is PLANNED. Decline (the team's manager) keeps it, marked as declined. A declined entry
--          is not a team for the start conditions and the schedule, and it is removed when the schedule is generated
--          or the league leaves PLANNED.
-- spec: specification/2026-12-28_1040-cancel-team-invitation-removes-entry.md (S140, Design notes are the contract)
-- contents:
--   1. columns teams.added_for_link (not null, default false) and teams.link_declined_at (null)
--   2. column privileges: insert and update on teams for anon and authenticated, every column except the two new ones
--   3. helper team_is_declined(teams): added_for_link and link_declined_at is not null
--   4. RPC add_team_with_link_request(uuid, text, uuid): entry and request in one transaction
--   5. replaced RPCs (same signature, same security mode, search_path and grants):
--      request_team_link (renews a declined entry), respond_team_link (decline marks it),
--      revoke_team_link_request (cancel removes an entry created for the invitation)
--   6. league_start_conditions_met (declined entries are not teams)
--   7. generate_league_schedule (PLANNED only: refuses a declined entry with team_declined; deletes the declined entries)
--   8. trigger leagues_delete_declined_entries (BEFORE UPDATE OF status): PLANNED -> other deletes the declined entries
--   9. guard_team_league_planned replaced: the link-only exemption also covers added_for_link (accept clears it)
-- rules:
--   - applied migrations are not edited; the replaced bodies are copied from the newest migration that defines them
--     (request_team_link, respond_team_link, revoke_team_link_request: 20261217110000_team_links.sql;
--      league_start_conditions_met: 20261216100000_league_start_conditions.sql;
--      generate_league_schedule: 20261214140100_harden_league_rpcs.sql)
--   - security definer functions: search_path = '', every name qualified; the invoker functions keep their mode
--   - the delete paths go through guard_team_league_planned (S27, S56): a delete is allowed only while PLANNED
--   - a declined entry that a match still uses is not deleted (matches reference teams without ON DELETE action)
-- rollback: restore the previous bodies from the migrations named above; drop trigger leagues_delete_declined_entries
--           and its function; drop function public.add_team_with_link_request(uuid, text, uuid) and
--           public.team_is_declined(public.teams); restore the table-level grant (grant insert, update on teams
--           to anon, authenticated); drop the two columns (the declined entries are lost with them).

--
-- 1. columns
--
alter table public.teams
  add column added_for_link boolean not null default false,
  add column link_declined_at timestamptz null;
comment on column public.teams.added_for_link is 'S140: the entry was created for a link request (add_team_with_link_request). Cancel removes such an entry while the league is PLANNED. Never writable by clients (column privileges); set only by the S140 RPCs.';
comment on column public.teams.link_declined_at is 'S140: the invitation of this entry was declined by the team and not renewed. A declined entry (added_for_link and this set) is left out of the start conditions and the schedule, and is removed when the schedule is generated or the league leaves PLANNED. Never writable by clients (column privileges); set only by respond_team_link, cleared by request_team_link (renew).';

--
-- 2. column privileges: anon and authenticated keep the write columns they had, not the two new ones.
--    The table-level grant is replaced by the same column list for both roles, so the RLS outcome of an anon
--    or authenticated write stays what it was (the S57 matrix relies on it); only the new columns are refused.
--
-- Only INSERT and UPDATE are column-listed. SELECT stays table-level (public match pages read teams), so
-- added_for_link and link_declined_at are readable as before. New teams columns must be added to these grant
-- lists by a new migration, or clients cannot write them (the default is no write privilege).
revoke insert, update on public.teams from anon, authenticated;

grant insert (id, league_id, name, logo_url, created_at, updated_at, team_profile_id)
  on public.teams to anon, authenticated;
grant update (id, league_id, name, logo_url, created_at, updated_at, team_profile_id)
  on public.teams to anon, authenticated;

--
-- 3. helper: the declined rule, the one place of the SQL side (Team.isDeclined in Dart)
--
create function public.team_is_declined(p_team public.teams)
returns boolean
language sql
immutable
set search_path = ''
as $$
  select p_team.added_for_link and p_team.link_declined_at is not null;
$$;
comment on function public.team_is_declined(public.teams) is 'S140: true for a declined invitation entry (added for a link request and declined, not renewed). Pure, invoker, search_path empty.';

revoke execute on function public.team_is_declined(public.teams) from public, anon;
grant execute on function public.team_is_declined(public.teams) to authenticated, service_role;

--
-- 4. add_team_with_link_request: the entry and its link request in one transaction
--    The checks are those of adding an entry (league owner or admin, PLANNED, name rules, duplicate name) and of
--    request_team_link (called here, so its checks and its mails apply). A refused request raises and the entry
--    is rolled back with it.
--
create function public.add_team_with_link_request(p_league_id uuid, p_name text, p_team_profile_id uuid)
returns table (team_id uuid, request_id uuid, status text)
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_uid uuid := auth.uid();
  v_name text := btrim(coalesce(p_name, ''));
  v_league_status public.league_status;
  v_team_id uuid;
  v_request_id uuid;
  v_request_status text;
begin
  if v_uid is null then
    raise exception 'not_authenticated' using errcode = '42501';
  end if;

  if not public.has_league_role(p_league_id, array['owner', 'admin']::public.league_role[]) then
    raise exception 'not_league_admin' using errcode = '42501';
  end if;

  -- the league row is locked: two concurrent adds run one after the other (the duplicate check is then reliable)
  select l.status into v_league_status
  from public.leagues l
  where l.id = p_league_id
  for update;
  if not found then
    raise exception 'league_not_found' using errcode = 'P0002';
  end if;
  if v_league_status <> 'PLANNED' then
    raise exception 'league_not_planned' using errcode = '42501';
  end if;

  -- name rules of lib/domain/validators/team_validators.dart: trimmed, 1 to 100 characters
  if char_length(v_name) = 0 then
    raise exception 'team_name_required' using errcode = 'P0001';
  end if;
  if char_length(v_name) > 100 then
    raise exception 'team_name_too_long' using errcode = 'P0001';
  end if;

  if exists (select 1 from public.teams t where t.league_id = p_league_id and t.name = v_name) then
    raise exception 'duplicate_team_name' using errcode = 'P0001';
  end if;

  insert into public.teams (league_id, name, added_for_link)
  values (p_league_id, v_name, true)
  returning id into v_team_id;

  -- the profile check, the manager path (pending, mails) and the no-manager path (accepted, linked) are request_team_link's
  select r.request_id, r.status into v_request_id, v_request_status
  from public.request_team_link(v_team_id, p_team_profile_id) r;

  if v_request_status = 'accepted' then
    -- a team without managers is linked at once: from now on it is an ordinary entry
    update public.teams t
    set added_for_link = false
    where t.id = v_team_id;
  end if;

  return query select v_team_id, v_request_id, v_request_status;
end;
$$;
comment on function public.add_team_with_link_request(uuid, text, uuid) is 'S140: league owner or admin adds an entry for a team profile and sends its link request in one transaction. The entry is added_for_link; a team without managers is linked at once and the flag is cleared. Errors: not_authenticated and not_league_admin (42501), league_not_planned (42501), league_not_found (P0002), team_name_required, team_name_too_long, duplicate_team_name and the request_team_link errors (P0001). Security definer, search_path empty.';

revoke all on function public.add_team_with_link_request(uuid, text, uuid) from public, anon;
grant execute on function public.add_team_with_link_request(uuid, text, uuid) to authenticated;

--
-- 5a. request_team_link: the same as S94, plus the renewal of a declined entry (owner or admin, PLANNED only)
--
create or replace function public.request_team_link(p_team_id uuid, p_team_profile_id uuid)
returns table (request_id uuid, status text)
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_uid uuid := auth.uid();
  v_league_id uuid;
  v_linked_profile uuid;
  v_declined boolean;
  v_league_status public.league_status;
  v_profile_name text;
  v_league_name text;
  v_season text;
  v_request_id uuid := gen_random_uuid();
  v_status text;
  v_manager record;
begin
  if v_uid is null then
    raise exception 'not_authenticated' using errcode = '42501';
  end if;

  -- the entry is locked: two concurrent requests for one entry run one after the other
  select t.league_id, t.team_profile_id, public.team_is_declined(t) into v_league_id, v_linked_profile, v_declined
  from public.teams t
  where t.id = p_team_id
  for update;
  if not found then
    raise exception 'team_not_found' using errcode = 'P0002';
  end if;

  if not public.has_league_role(v_league_id, array['owner', 'admin']::public.league_role[]) then
    raise exception 'not_league_admin' using errcode = '42501';
  end if;

  if v_linked_profile is not null then
    raise exception 'team_already_linked' using errcode = 'P0001';
  end if;

  if exists (select 1 from public.team_link_requests r where r.team_id = p_team_id and r.status = 'pending') then
    raise exception 'link_request_pending' using errcode = 'P0001';
  end if;

  select tp.name into v_profile_name
  from public.team_profiles tp
  where tp.id = p_team_profile_id;
  if not found then
    raise exception 'team_profile_not_found' using errcode = 'P0001';
  end if;

  if v_declined then
    -- S140 renew: a declined entry gets a new request, only while its league is PLANNED
    select l.status into v_league_status
    from public.leagues l
    where l.id = v_league_id;
    if v_league_status <> 'PLANNED' then
      raise exception 'league_not_planned' using errcode = '42501';
    end if;
    -- the renewal is for the profile of the declined request (the spec: "for the same profile")
    if p_team_profile_id is distinct from (
      select r.team_profile_id
      from public.team_link_requests r
      where r.team_id = p_team_id and r.status = 'declined'
      order by r.decided_at desc
      limit 1
    ) then
      raise exception 'team_profile_mismatch' using errcode = 'P0001';
    end if;
    update public.teams t
    set link_declined_at = null
    where t.id = p_team_id;
  end if;

  select l.name, l.season_name into v_league_name, v_season
  from public.leagues l
  where l.id = v_league_id;

  -- a team with a manager needs that manager's acceptance; a team without one is linked at once
  if exists (select 1 from public.team_managers tm where tm.team_profile_id = p_team_profile_id) then
    v_status := 'pending';
  else
    v_status := 'accepted';
  end if;

  insert into public.team_link_requests (id, team_id, team_profile_id, status, requested_by, decided_by, decided_at)
  values (
    v_request_id,
    p_team_id,
    p_team_profile_id,
    v_status,
    v_uid,
    null,
    case when v_status = 'accepted' then now() end
  );

  if v_status = 'pending' then
    -- one outbox row per manager, in this transaction: a rollback removes the request and every mail
    for v_manager in
      select tm.user_id from public.team_managers tm where tm.team_profile_id = p_team_profile_id
    loop
      perform public.enqueue_email(
        'team_link_requested',
        v_manager.user_id,
        null::text,
        jsonb_build_object(
          'teamName', public.team_link_mail_text(v_profile_name),
          'leagueName', public.team_link_mail_text(v_league_name),
          'season', public.team_link_mail_text(v_season)
        ),
        'team_link_requested:' || v_request_id::text || ':' || v_manager.user_id::text
      );
    end loop;
  else
    perform set_config('app.team_link_rpc', 'on', true);
    update public.teams t
    set team_profile_id = p_team_profile_id
    where t.id = p_team_id;
    perform set_config('app.team_link_rpc', 'off', true);
  end if;

  return query select v_request_id, v_status;
end;
$$;
comment on function public.request_team_link(uuid, uuid) is 'S94, extended S140: league owner or admin requests a link of an entry to a team profile. A team with managers: pending request and one team_link_requested mail per manager (idempotency key team_link_requested:<request id>:<user id>). A team without managers: accepted and linked at once, no mail. A declined entry (S140) is renewed: its decline mark is cleared and a new request is created; league_not_planned (42501) when the league is not PLANNED. Errors: not_authenticated (42501), not_league_admin (42501), team_not_found (P0002), team_already_linked, link_request_pending, team_profile_not_found (P0001). Security definer, search_path empty.';

--
-- 5b. respond_team_link: the same as S94, plus the decline mark of an entry added for the invitation (PLANNED only)
--
create or replace function public.respond_team_link(p_request_id uuid, p_accept boolean)
returns table (request_id uuid, status text)
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_uid uuid := auth.uid();
  v_req public.team_link_requests%rowtype;
  v_linked_profile uuid;
  v_new_status text;
  v_mark_declined boolean;
begin
  if v_uid is null then
    raise exception 'not_authenticated' using errcode = '42501';
  end if;
  if p_accept is null then
    raise exception 'decision_required' using errcode = '22023';
  end if;

  select * into v_req
  from public.team_link_requests r
  where r.id = p_request_id
  for update;
  if not found then
    raise exception 'link_request_not_found' using errcode = 'P0002';
  end if;

  if not public.is_team_manager(v_req.team_profile_id) then
    raise exception 'not_team_manager' using errcode = '42501';
  end if;
  if v_req.status <> 'pending' then
    raise exception 'link_request_not_pending' using errcode = 'P0001';
  end if;

  if p_accept then
    -- the entry may have been linked meanwhile (another request accepted): refuse, leave the request pending
    select t.team_profile_id into v_linked_profile
    from public.teams t
    where t.id = v_req.team_id
    for update;
    if not found then
      raise exception 'team_not_found' using errcode = 'P0002';
    end if;
    if v_linked_profile is not null then
      raise exception 'team_already_linked' using errcode = 'P0001';
    end if;

    -- S140: an accepted entry is an ordinary linked entry from now on (added_for_link cleared in the same
    -- write; guard_team_league_planned exempts this link-only change in every league status)
    perform set_config('app.team_link_rpc', 'on', true);
    update public.teams t
    set team_profile_id = v_req.team_profile_id,
        added_for_link = false
    where t.id = v_req.team_id;
    perform set_config('app.team_link_rpc', 'off', true);

    v_new_status := 'accepted';
  else
    v_new_status := 'declined';

    -- S140: an entry added for this invitation keeps its place and is marked declined (PLANNED leagues only)
    select (t.added_for_link and l.status = 'PLANNED') into v_mark_declined
    from public.teams t
    join public.leagues l on l.id = t.league_id
    where t.id = v_req.team_id;

    if v_mark_declined then
      update public.teams t
      set link_declined_at = now()
      where t.id = v_req.team_id;
    end if;
  end if;

  update public.team_link_requests r
  set status = v_new_status,
      decided_by = v_uid,
      decided_at = now()
  where r.id = p_request_id;

  return query select p_request_id, v_new_status;
end;
$$;
comment on function public.respond_team_link(uuid, boolean) is 'S94, extended S140: a manager of the requested profile accepts (sets teams.team_profile_id) or declines a pending request. A decline of an entry added for the invitation, in a PLANNED league, sets teams.link_declined_at and keeps the entry. Errors: not_authenticated and not_team_manager (42501), link_request_not_found (P0002), link_request_not_pending and team_already_linked (P0001), decision_required (22023). Security definer, search_path empty.';

--
-- 5c. revoke_team_link_request: the same as S94, plus the removal of an entry added for the invitation
--     (PLANNED league, no match uses the entry). The request row goes with the entry (team_id on delete cascade).
--
create or replace function public.revoke_team_link_request(p_request_id uuid)
returns table (request_id uuid, status text)
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_uid uuid := auth.uid();
  v_req public.team_link_requests%rowtype;
  v_league_id uuid;
  v_league_status public.league_status;
  v_added_for_link boolean;
begin
  if v_uid is null then
    raise exception 'not_authenticated' using errcode = '42501';
  end if;

  select * into v_req
  from public.team_link_requests r
  where r.id = p_request_id
  for update;
  if not found then
    raise exception 'link_request_not_found' using errcode = 'P0002';
  end if;

  select t.league_id, t.added_for_link, l.status into v_league_id, v_added_for_link, v_league_status
  from public.teams t
  join public.leagues l on l.id = t.league_id
  where t.id = v_req.team_id;

  if not public.has_league_role(v_league_id, array['owner', 'admin']::public.league_role[]) then
    raise exception 'not_league_admin' using errcode = '42501';
  end if;
  if v_req.status <> 'pending' then
    raise exception 'link_request_not_pending' using errcode = 'P0001';
  end if;

  update public.team_link_requests r
  set status = 'revoked',
      decided_by = v_uid,
      decided_at = now()
  where r.id = p_request_id;

  -- S140: the entry created for this invitation goes with it, while the league is PLANNED and no match uses it
  if v_added_for_link
     and v_league_status = 'PLANNED'
     and not exists (
       select 1 from public.matches m
       where m.home_team_id = v_req.team_id or m.away_team_id = v_req.team_id
     ) then
    delete from public.teams t
    where t.id = v_req.team_id;
  end if;

  return query select p_request_id, 'revoked'::text;
end;
$$;
comment on function public.revoke_team_link_request(uuid) is 'S94, extended S140: league owner or admin revokes a pending request (status revoked). An entry added for the invitation is deleted too, while its league is PLANNED and no match uses it; otherwise the entry stays unlinked. Errors: not_authenticated and not_league_admin (42501), link_request_not_found (P0002), link_request_not_pending (P0001). Security definer, search_path empty.';

--
-- 6. league_start_conditions_met: declined entries are not teams (S132 predicate, the same grants)
--
create or replace function public.league_start_conditions_met(p_league_id uuid)
returns boolean
language sql
stable
security invoker
set search_path = ''
as $$
  select
    (select count(*) from public.teams t where t.league_id = p_league_id and not public.team_is_declined(t)) >= 4
    and exists (select 1 from public.matches m where m.league_id = p_league_id);
$$;
comment on function public.league_start_conditions_met(uuid) is 'S132, extended S140: true when the league has at least 4 teams that are not declined invitations (the schedule minimum, LeagueRules.canGenerateSchedule) and at least one match. Used by the cron, the match status trigger and the repair. Stable, security invoker (RLS applies to the caller: a caller who cannot see all teams gets false, the start waits for the cron), search_path empty.';

--
-- 7. generate_league_schedule: the S56 version (invoker, search_path public) plus S140. A match with a declined
--    entry is refused (raised like the role check, P0001 team_declined, before the handler). Inside the handler the
--    SCHEDULED matches are replaced and the league's declined entries that no match uses are deleted, in one transaction.
--    The team check compares text, so a malformed id still fails inside the handler as before.
--
create or replace function generate_league_schedule(
  p_league_id uuid,
  p_matches jsonb
)
returns table(success boolean, matches_created integer, error_message text)
language plpgsql
set search_path = public
as $$
declare
  v_inserted_count integer;
  v_league_status public.league_status;
begin
  if not public.has_league_role(p_league_id, array['owner', 'admin']::public.league_role[]) then
    raise exception 'not_league_admin' using errcode = '42501';
  end if;

  -- S140: declined entries are a PLANNED-league rule. In a STARTED or FINISHED league the generator neither
  -- refuses a declined team nor deletes declined entries (the Dart side leaves them out of the pairs). Without
  -- this, regenerating a started league whose declined entry only a SCHEDULED match used would hit the
  -- PLANNED guard on the delete and fail.
  select l.status into v_league_status
  from public.leagues l
  where l.id = p_league_id;

  if v_league_status = 'PLANNED' and exists (
    select 1
    from jsonb_array_elements(case when jsonb_typeof(p_matches) = 'array' then p_matches else '[]'::jsonb end) as m
    join public.teams t
      on t.league_id = p_league_id
     and (t.id::text = m->>'home_team_id' or t.id::text = m->>'away_team_id')
    where public.team_is_declined(t)
  ) then
    raise exception 'team_declined' using errcode = 'P0001';
  end if;

  begin
    delete from matches
    where league_id = p_league_id
      and status = 'SCHEDULED';

    -- S140: the declined entries leave with the new schedule (an entry a match still uses stays)
    if v_league_status = 'PLANNED' then
      delete from teams t
      where t.league_id = p_league_id
        and public.team_is_declined(t)
        and not exists (
          select 1 from matches m
          where m.home_team_id = t.id or m.away_team_id = t.id
        );
    end if;

    insert into matches (league_id, home_team_id, away_team_id, scheduled_at, status)
    select
      p_league_id,
      (m->>'home_team_id')::uuid,
      (m->>'away_team_id')::uuid,
      (m->>'scheduled_at')::timestamp with time zone,
      'SCHEDULED'::match_status
    from jsonb_array_elements(p_matches) as m;

    get diagnostics v_inserted_count = row_count;

    return query select true, v_inserted_count, null::text;
  exception when others then
    -- the inner block is rolled back as a unit; report the error to the caller
    return query select false, 0::integer, sqlerrm;
  end;
end;
$$;

--
-- 8. league status trigger: when a PLANNED league leaves PLANNED (cron, match trigger or manual transition), its
--    declined entries are deleted, except those a match still uses. It fires before the update, so the row is still
--    PLANNED for guard_team_league_planned. Security definer, so the delete does not depend on the caller's RLS.
--
create function public.delete_declined_entries_on_leave_planned()
returns trigger
language plpgsql
security definer
set search_path = ''
as $$
begin
  if old.status = 'PLANNED' and new.status <> 'PLANNED' then
    delete from public.teams t
    where t.league_id = new.id
      and public.team_is_declined(t)
      and not exists (
        select 1 from public.matches m
        where m.home_team_id = t.id or m.away_team_id = t.id
      );
  end if;
  return new;
end;
$$;
comment on function public.delete_declined_entries_on_leave_planned() is 'S140: BEFORE UPDATE OF status on leagues. When the status leaves PLANNED, deletes the declined entries that no match uses (guard_team_league_planned passes, the row is still PLANNED). Security definer, search_path empty.';

revoke execute on function public.delete_declined_entries_on_leave_planned() from public, anon, authenticated;

create trigger leagues_delete_declined_entries
  before update of status on public.leagues
  for each row execute function public.delete_declined_entries_on_leave_planned();

--
-- 9. guard_team_league_planned: the S94 version (20261217110000_team_links.sql) with one change. The link-only
--    exemption compares every column except team_profile_id and added_for_link, so the accept of an entry
--    (RPC flag, both columns in one write) passes in every league status. Everything else is unchanged.
--
create or replace function public.guard_team_league_planned()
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

  -- S94, extended S140: a change of team_profile_id (and added_for_link, cleared by an accept) alone is metadata.
  -- Allowed through the RPC flag, or as the cascade of a deleted profile (the profile row is already gone).
  if tg_op = 'UPDATE'
     and new.team_profile_id is distinct from old.team_profile_id
     and (to_jsonb(new) - 'team_profile_id' - 'added_for_link') = (to_jsonb(old) - 'team_profile_id' - 'added_for_link')
     and (
       (coalesce(current_setting('app.team_link_rpc', true), '') = 'on'
        and current_user not in ('authenticated', 'anon'))
       or (new.team_profile_id is null
           and not exists (select 1 from public.team_profiles tp where tp.id = old.team_profile_id))
     ) then
    return new;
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
comment on function public.guard_team_league_planned() is 'S56, extended S94 and S140: refuses insert, update and delete of a team unless its league is PLANNED (errcode 42501, league_not_planned), except a change of team_profile_id (and added_for_link) alone (RPC flag app.team_link_rpc for a non-client current_user, or the cascade of a deleted profile). A team may not move to another league (team_league_immutable). Invoker, search_path empty.';
