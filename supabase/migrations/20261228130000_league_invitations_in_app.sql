-- migration: 20261228130000_league_invitations_in_app.sql
-- purpose: S142 league invitations in the app. A signed-in invitee sees a pending invitation on the dashboard and
--          answers it (accept or decline) without the e-mail link. The e-mail token flow is unchanged.
-- spec: specification/2026-12-28_1100-league-invitations-in-the-app.md (S142, Design notes are the contract)
-- contents:
--   1. column league_invitations.declined_at; one-outcome check and pending unique index widened to it
--   2. column privileges: authenticated reads declined_at (the owner's pending list filters on it); the revoke
--      policy refuses a declined invitation
--   3. league_invitation_answer(id, accept, caller, email): the ONE accept and decline logic (internal, no API execute)
--   4. accept_league_invitation(token): same signature, return shape, error texts and grants; calls step 3;
--      refuses a declined invitation (error declined)
--   5. respond_league_invitation(id, accept): calls step 3
--   6. my_league_invitations(): the caller's pending, not expired invitations (confirmed e-mail only)
--   7. create_league_invitation: a declined invitation no longer counts as pending (expired revoke and duplicate
--      check), so the owner can invite the address again after a decline
-- rules:
--   - applied migrations are not edited; replaced bodies are copied from the newest migration that defines them
--     (accept_league_invitation and the table: 20261215100000_league_invitations.sql;
--      create_league_invitation: 20261215110000_create_league_invitation.sql)
--   - security definer functions: search_path = '', every name qualified
--   - the internal function has no API execute (revoked from public, anon and authenticated; it is called only by
--     the security definer functions of this migration)
-- rollback: restore the bodies from the migrations named above; drop the functions my_league_invitations,
--           respond_league_invitation and league_invitation_answer; restore the policy, index and check without
--           declined_at; revoke select (declined_at); drop the column (declined invitations are lost with it).

--
-- 1. the column, the one-outcome check and the pending index
--
alter table public.league_invitations
  add column declined_at timestamp with time zone null;

-- at most one outcome: accepted, revoked or declined
alter table public.league_invitations
  drop constraint league_invitations_one_outcome_check;
alter table public.league_invitations
  add constraint league_invitations_one_outcome_check check (
    (accepted_at is not null)::int + (revoked_at is not null)::int + (declined_at is not null)::int <= 1
  );

-- a pending invitation has no outcome yet
drop index public.league_invitations_pending_email_idx;
create unique index league_invitations_pending_email_idx
  on public.league_invitations (league_id, lower(email))
  where accepted_at is null and revoked_at is null and declined_at is null;

comment on table public.league_invitations is 'S59, S142: e-mail invitation to a league as admin or viewer. token_hash is sha256 (hex) of the raw token, which is never stored. Clients cannot read token_hash. An invitation is pending while accepted_at, revoked_at and declined_at are all null; at most one of the three is set. declined_at (S142) is set by the invitee in the app.';
comment on column public.league_invitations.declined_at is 'S142: the invitee declined the invitation (respond_league_invitation). Set only by the RPCs; a declined invitation is not pending and cannot be accepted (the token path refuses it with declined).';

--
-- 2. column privileges and the revoke policy
--
grant select (declined_at) on table public.league_invitations to authenticated;

-- the owner or admin revokes a pending invitation only: a declined one is not pending (S142)
drop policy league_invitations_revoke on public.league_invitations;
create policy league_invitations_revoke on public.league_invitations
  for update to authenticated
  using (
    public.has_league_role(league_id, array['owner', 'admin']::public.league_role[])
    and accepted_at is null
    and revoked_at is null
    and declined_at is null
  )
  with check (
    public.has_league_role(league_id, array['owner', 'admin']::public.league_role[])
    and revoked_at is not null
  );

--
-- 3. league_invitation_answer: the one accept and decline logic (internal)
--    Called by accept_league_invitation (token) and respond_league_invitation (id). The caller passes the
--    verified user id and the caller's JWT e-mail (lower-case, trimmed); the wrappers check the caller first.
--    Checks in this order; a refusal changes nothing:
--      {"error": "not_found"}          no invitation with this id (respond path only; the token path locks the row first)
--      {"error": "revoked"}            revoked by an owner or admin
--      {"error": "declined"}           declined by the invitee (any later answer is refused the same way)
--      {"error": "already_accepted"}   accepted before
--      {"error": "expired"}            expires_at has passed
--      {"error": "email_mismatch"}     the caller's e-mail is not the invited address
--    accept: membership created (an existing membership keeps its role), accepted_at set,
--            returns {"result": "accepted", "league_id": ..., "role": ...}
--    decline: declined_at set, no membership,
--            returns {"result": "declined", "league_id": ..., "role": ...}
--    Row lock: select ... for update on the invitation (one answer at a time).
--    Security definer, search_path empty, no API execute.
create function public.league_invitation_answer(
  p_invitation_id uuid,
  p_accept boolean,
  p_caller uuid,
  p_email text
)
returns jsonb
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_inv public.league_invitations%rowtype;
begin
  select * into v_inv
    from public.league_invitations i
   where i.id = p_invitation_id
     for update;
  if not found then
    return jsonb_build_object('error', 'not_found');
  end if;
  if v_inv.revoked_at is not null then
    return jsonb_build_object('error', 'revoked');
  end if;
  if v_inv.declined_at is not null then
    return jsonb_build_object('error', 'declined');
  end if;
  if v_inv.accepted_at is not null then
    return jsonb_build_object('error', 'already_accepted');
  end if;
  if v_inv.expires_at <= now() then
    return jsonb_build_object('error', 'expired');
  end if;
  if coalesce(p_email, '') = '' or lower(btrim(v_inv.email)) <> p_email then
    return jsonb_build_object('error', 'email_mismatch');
  end if;

  if p_accept then
    -- an existing membership keeps its role; the invitation is still consumed
    insert into public.league_members (league_id, user_id, role)
    values (v_inv.league_id, p_caller, v_inv.role)
    on conflict (league_id, user_id) do nothing;

    update public.league_invitations
       set accepted_at = now()
     where id = v_inv.id;

    return jsonb_build_object('result', 'accepted', 'league_id', v_inv.league_id, 'role', v_inv.role);
  end if;

  update public.league_invitations
     set declined_at = now()
   where id = v_inv.id;

  return jsonb_build_object('result', 'declined', 'league_id', v_inv.league_id, 'role', v_inv.role);
end;
$$;
comment on function public.league_invitation_answer(uuid, boolean, uuid, text) is 'S142: the shared accept and decline logic of accept_league_invitation (token) and respond_league_invitation (id). Returns {result: accepted | declined, league_id, role} or {error: not_found | revoked | declined | already_accepted | expired | email_mismatch}. Internal: no API execute. Security definer, search_path empty.';

revoke all on function public.league_invitation_answer(uuid, boolean, uuid, text) from public, anon, authenticated;

--
-- 4. accept_league_invitation(token): same signature, return shape, error texts and grants as S59.
--    The token lookup is the only difference from respond_league_invitation: an unknown token is invalid_token.
--    The row is locked by the lookup, so the answer in league_invitation_answer runs on the same locked row.
--    Errors (jsonb): invalid_token (also null or empty input), then the checks of league_invitation_answer.
--    Not authenticated: 42501 not_authenticated.
--
create or replace function public.accept_league_invitation(p_token text)
returns jsonb
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_caller uuid := auth.uid();
  v_email text := lower(btrim(coalesce(auth.jwt() ->> 'email', '')));
  v_hash text;
  v_id uuid;
begin
  if v_caller is null then
    raise exception 'not_authenticated' using errcode = '42501';
  end if;
  if p_token is null or p_token = '' then
    return jsonb_build_object('error', 'invalid_token');
  end if;

  v_hash := encode(extensions.digest(convert_to(p_token, 'UTF8'), 'sha256'), 'hex');

  select i.id into v_id
    from public.league_invitations i
   where i.token_hash = v_hash
     for update;
  if not found then
    return jsonb_build_object('error', 'invalid_token');
  end if;

  return public.league_invitation_answer(v_id, true, v_caller, v_email);
end;
$$;
comment on function public.accept_league_invitation(text) is 'S59, S142: invitee accepts a pending invitation with the raw token; the caller e-mail must match. Returns {result: accepted, league_id, role} or {error: invalid_token | revoked | declined | already_accepted | expired | email_mismatch}. Raises 42501 not_authenticated. Shares its logic with respond_league_invitation (league_invitation_answer). Security definer, search_path empty.';

revoke execute on function public.accept_league_invitation(text) from public, anon;
grant execute on function public.accept_league_invitation(text) to authenticated;

--
-- 5. respond_league_invitation(id, accept): the same checks by id (S142)
--    Errors: not_authenticated (42501), decision_required (22023, accept is null), email_not_confirmed (jsonb:
--    the caller's account has no confirmed e-mail equal to the JWT e-mail; unlike the token path the caller proves
--    nothing but knowing the id, so the confirmation rule of my_league_invitations applies), and the jsonb errors
--    of league_invitation_answer. Only the invitee's e-mail can answer (email_mismatch otherwise).
--
create function public.respond_league_invitation(p_invitation_id uuid, p_accept boolean)
returns jsonb
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_caller uuid := auth.uid();
  v_email text := lower(btrim(coalesce(auth.jwt() ->> 'email', '')));
begin
  if v_caller is null then
    raise exception 'not_authenticated' using errcode = '42501';
  end if;
  if p_accept is null then
    raise exception 'decision_required' using errcode = '22023';
  end if;

  -- same confirmation rule as my_league_invitations: the JWT e-mail must be the confirmed address of the account
  if v_email = '' or not exists (
    select 1
      from auth.users u
     where u.id = v_caller
       and u.email_confirmed_at is not null
       and lower(btrim(u.email)) = v_email
  ) then
    return jsonb_build_object('error', 'email_not_confirmed');
  end if;

  return public.league_invitation_answer(p_invitation_id, p_accept, v_caller, v_email);
end;
$$;
comment on function public.respond_league_invitation(uuid, boolean) is 'S142: the invitee accepts (creates the membership, as the token path) or declines a pending invitation by id. Returns {result: accepted | declined, league_id, role} or {error: email_not_confirmed | not_found | revoked | declined | already_accepted | expired | email_mismatch}. Errors: not_authenticated (42501), decision_required (22023). Security definer, search_path empty.';

revoke execute on function public.respond_league_invitation(uuid, boolean) from public, anon;
grant execute on function public.respond_league_invitation(uuid, boolean) to authenticated;

--
-- 6. my_league_invitations(): the caller's pending, not expired invitations
--    Rows: the caller's JWT e-mail (lower-case, trimmed) must equal the invited address AND the caller's account
--    must have a confirmed e-mail with that address. Otherwise no rows. The token hash is never selected.
--    Pending: accepted_at, revoked_at and declined_at all null, and expires_at after now().
--    Errors: not_authenticated (42501). Security definer, search_path empty.
--
create function public.my_league_invitations()
returns table (
  id uuid,
  league_id uuid,
  league_name text,
  season text,
  role public.league_role,
  invited_by_name text,
  created_at timestamp with time zone,
  expires_at timestamp with time zone
)
language plpgsql
security definer
set search_path = ''
as $$
#variable_conflict use_column
declare
  v_caller uuid := auth.uid();
  v_email text := lower(btrim(coalesce(auth.jwt() ->> 'email', '')));
begin
  if v_caller is null then
    raise exception 'not_authenticated' using errcode = '42501';
  end if;

  -- the JWT address must be the confirmed address of this account
  if v_email = '' or not exists (
    select 1
      from auth.users u
     where u.id = v_caller
       and u.email_confirmed_at is not null
       and lower(btrim(u.email)) = v_email
  ) then
    return;
  end if;

  return query
    select i.id,
           i.league_id,
           l.name::text,
           l.season_name::text,
           i.role,
           p.full_name::text,
           i.created_at,
           i.expires_at
      from public.league_invitations i
      join public.leagues l on l.id = i.league_id
      left join public.profiles p on p.id = i.invited_by
     where i.email = v_email
       and i.accepted_at is null
       and i.revoked_at is null
       and i.declined_at is null
       and i.expires_at > now()
     order by i.created_at desc, i.id;
end;
$$;
comment on function public.my_league_invitations() is 'S142: the caller''s pending, not expired league invitations (league name, season, role, inviter name, dates). Only when the caller''s confirmed e-mail is the invited address; never the token hash. Errors: not_authenticated (42501). Security definer, search_path empty.';

revoke execute on function public.my_league_invitations() from public, anon;
grant execute on function public.my_league_invitations() to authenticated;

--
-- 7. create_league_invitation: a declined invitation is not pending (S142)
--    Copied from 20261215110000_create_league_invitation.sql; the only changes are the declined_at checks in
--    step 8 (expired pending revoked first) and step 9 (duplicate pending). Everything else is unchanged.
--
create or replace function public.create_league_invitation(
  p_league_id uuid,
  p_invited_by uuid,
  p_email text,
  p_role public.league_role,
  p_token text
)
returns table (result text, invitation_id uuid)
language plpgsql
security definer
set search_path = ''
as $$
#variable_conflict use_column
declare
  c_rate_limit constant int := 20;
  c_window constant interval := interval '1 hour';
  c_valid_for constant interval := interval '7 days';
  v_caller_role public.league_role;
  v_email text := lower(btrim(coalesce(p_email, '')));
  v_user uuid := null;
  v_matches int := 0;
  v_recent int;
  v_hash text;
  v_league_name text;
  v_id uuid;
begin
  -- 1. the inviter must be owner or admin of the league (the function passes the verified user id)
  if p_invited_by is null then
    raise exception 'not_league_admin' using errcode = '42501';
  end if;
  select m.role into v_caller_role
    from public.league_members m
   where m.league_id = p_league_id and m.user_id = p_invited_by;
  if v_caller_role is null or v_caller_role not in ('owner'::public.league_role, 'admin'::public.league_role) then
    raise exception 'not_league_admin' using errcode = '42501';
  end if;

  -- 2. the role: admin or viewer only (the owner is never granted by an invitation)
  if p_role is null or p_role not in ('admin'::public.league_role, 'viewer'::public.league_role) then
    raise exception 'role_not_grantable' using errcode = '42501';
  end if;

  -- 3. the token is generated by the function (32 random bytes, base64url); anything else is a server fault
  if p_token is null or char_length(p_token) not between 16 and 256 or p_token !~ '^[A-Za-z0-9_-]+$' then
    raise exception 'invalid_token_input' using errcode = '22023';
  end if;

  -- 4. serialise the invitations of one league (rate limit count, pending check and insert)
  perform 1 from public.leagues l where l.id = p_league_id for update;

  -- 5. rate limit: 20 attempts per league per hour. Refused calls are not counted (they are not attempts that
  --    got past the checks above); every outcome below is returned, not raised, so its attempt row commits.
  delete from public.league_invitation_attempts a
   where a.league_id = p_league_id and a.attempted_at < now() - c_window;
  select count(*) into v_recent
    from public.league_invitation_attempts a
   where a.league_id = p_league_id and a.attempted_at >= now() - c_window;
  if v_recent >= c_rate_limit then
    raise exception 'rate_limited' using errcode = '42501';
  end if;
  insert into public.league_invitation_attempts (league_id) values (p_league_id);

  -- 6. address: trimmed, lower-case, the shared address rule (same as the table CHECK and enqueue_email)
  if v_email = '' or char_length(v_email) > 254
     or v_email !~ '^[^[:space:]<>",;]+@[^[:space:]<>",;]+$' then
    return query select 'invalid_email'::text, null::uuid;
    return;
  end if;

  -- 7. a confirmed, not banned, not deleted account with this address (same rule as add_league_member_by_email)
  select (array_agg(u.id))[1], count(*) into v_user, v_matches
    from auth.users u
   where lower(u.email) = v_email
     and u.email_confirmed_at is not null
     and (u.banned_until is null or u.banned_until <= now())
     and u.deleted_at is null;
  if v_matches <> 1 then
    v_user := null;
  end if;

  if v_user is not null and exists (
    select 1 from public.league_members m where m.league_id = p_league_id and m.user_id = v_user
  ) then
    return query select 'already_member'::text, null::uuid;
    return;
  end if;

  -- 8. an expired pending invitation for this address still holds the one-pending slot (S59): revoke it first
  --    (S142: a declined invitation is not pending and is left as it is)
  update public.league_invitations i
     set revoked_at = now()
   where i.league_id = p_league_id
     and lower(i.email) = v_email
     and i.accepted_at is null
     and i.revoked_at is null
     and i.declined_at is null
     and i.expires_at <= now();

  -- 9. a live pending invitation for this address exists: refuse (S142: a declined one does not count)
  if exists (
    select 1 from public.league_invitations i
     where i.league_id = p_league_id
       and lower(i.email) = v_email
       and i.accepted_at is null
       and i.revoked_at is null
       and i.declined_at is null
  ) then
    return query select 'duplicate_pending'::text, null::uuid;
    return;
  end if;

  -- 10. the invitation, then the e-mail, in this transaction: a failure in either undoes both
  v_hash := encode(extensions.digest(convert_to(p_token, 'UTF8'), 'sha256'), 'hex');

  insert into public.league_invitations (league_id, email, role, token_hash, invited_by, expires_at)
  values (p_league_id, v_email, p_role, v_hash, p_invited_by, now() + c_valid_for)
  returning id into v_id;

  select left(l.name, 200) into v_league_name from public.leagues l where l.id = p_league_id;

  perform public.enqueue_email(
    'league_invitation',
    v_user,
    v_email,
    jsonb_build_object('leagueName', v_league_name, 'role', p_role::text, 'token', p_token),
    'league_invitation:' || v_id::text
  );

  return query select 'created'::text, v_id;
end;
$$;
comment on function public.create_league_invitation(uuid, uuid, text, public.league_role, text) is 'S60, S142: owner or admin creates a league invitation (admin or viewer) and queues its e-mail in the outbox, in one transaction. A declined invitation is not pending, so the address can be invited again. Results: created (invitation_id set), already_member, duplicate_pending, invalid_email. Errors: 42501 not_league_admin, role_not_grantable, rate_limited; 22023 invalid_token_input. Service role only. Security definer, search_path empty.';

revoke all on function public.create_league_invitation(uuid, uuid, text, public.league_role, text) from public, anon, authenticated;
grant execute on function public.create_league_invitation(uuid, uuid, text, public.league_role, text) to service_role;
