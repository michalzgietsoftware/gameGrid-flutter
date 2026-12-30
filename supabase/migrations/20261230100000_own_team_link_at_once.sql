-- migration: 20261230100000_own_team_link_at_once.sql
-- purpose: S165. request_team_link accepts at once when the caller is in team_managers for the profile (the league
--          owner who runs the team too): status accepted, decided_by and decided_at set, the entry linked in the same
--          transaction, no mail. Also (v0.9.1 review, behaviour F4): a link made at once clears teams.added_for_link
--          in the same update, so a renewed declined entry of a profile without managers becomes an ordinary entry.
-- spec: specification/2026-12-30_0910-own-team-linked-at-once.md (S165, Design notes are the contract)
-- rules:
--   - applied migrations are not edited; the body is copied from 20261228120000_team_invitation_entry.sql (section 5a)
--   - same signature, security definer, search_path = '', grants unchanged (create or replace keeps them)
--   - errors, the declined-entry renewal and the PLANNED rule are unchanged
-- rollback: restore the body of request_team_link from 20261228120000_team_invitation_entry.sql (section 5a).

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
  v_caller_manages boolean;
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

  -- S165: a caller who manages the profile (any row in team_managers) accepts his own request at once
  v_caller_manages := exists (
    select 1 from public.team_managers tm
    where tm.team_profile_id = p_team_profile_id and tm.user_id = v_uid
  );

  -- a team with a manager needs that manager's acceptance, unless the caller is one of them (S165);
  -- a team without managers is linked at once
  if not v_caller_manages
     and exists (select 1 from public.team_managers tm where tm.team_profile_id = p_team_profile_id) then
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
    case when v_status = 'accepted' and v_caller_manages then v_uid end,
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
    -- F4 (v0.9.1 review): an entry linked at once is an ordinary entry, also a renewed declined one
    update public.teams t
    set team_profile_id = p_team_profile_id,
        added_for_link = false
    where t.id = p_team_id;
    perform set_config('app.team_link_rpc', 'off', true);
  end if;

  return query select v_request_id, v_status;
end;
$$;
comment on function public.request_team_link(uuid, uuid) is 'S94, extended S140 and S165: league owner or admin requests a link of an entry to a team profile. A team with managers, none of them the caller: pending request and one team_link_requested mail per manager (idempotency key team_link_requested:<request id>:<user id>). S165: a caller who is in team_managers for the profile gets an accepted request (decided_by and decided_at set) and the entry linked at once, no mail. A team without managers: accepted and linked at once, no mail. A link made at once clears teams.added_for_link (F4). A declined entry (S140) is renewed: its decline mark is cleared and a new request is created; league_not_planned (42501) when the league is not PLANNED. Errors: not_authenticated (42501), not_league_admin (42501), team_not_found (P0002), team_already_linked, link_request_pending, team_profile_not_found (P0001). Security definer, search_path empty.';
