-- migration: 20261215100000_league_invitations.sql
-- purpose: S59 persistent, auditable e-mail invitations to a league (admin or viewer).
--          Tokens are stored as sha256 hex only; the raw token exists only in the e-mail link.
-- spec: specification/2026-12-06_1350-invitations-schema.md (S59)
-- scope: the table, its constraints and indexes, RLS, the column grants and accept_league_invitation.
--        Creating an invitation is NOT a client write: no insert grant or policy for API roles. The S60 invite
--        function writes rows with service_role (RLS bypass, platform default grant). Existing members are not
--        invited here: they are added by add_league_member_by_email (S122).
-- grants: anon and authenticated hold no table privilege except the column grants below; TRUNCATE, REFERENCES
--         and TRIGGER are never granted (S120). authenticated reads every column except token_hash and may
--         update revoked_at only (a manager revokes a pending invitation).

-- 1. The table.
create table public.league_invitations (
  id uuid primary key default gen_random_uuid(),
  league_id uuid not null references public.leagues (id) on delete cascade,
  email text not null,
  role public.league_role not null,
  token_hash text not null,
  invited_by uuid null references auth.users (id) on delete set null,
  created_at timestamp with time zone not null default now(),
  expires_at timestamp with time zone not null,
  accepted_at timestamp with time zone null,
  revoked_at timestamp with time zone null,
  constraint league_invitations_token_hash_unique unique (token_hash),
  -- lower-case, trimmed, same address rule as enqueue_email (no space, <, >, quote, comma, semicolon; one @)
  constraint league_invitations_email_check check (
    char_length(email) <= 254
    and email = lower(btrim(email))
    and email ~ '^[^[:space:]<>",;]+@[^[:space:]<>",;]+$'
  ),
  -- owner is never granted by an invitation (the owner row mirrors leagues.user_id)
  constraint league_invitations_role_check check (
    role in ('admin'::public.league_role, 'viewer'::public.league_role)
  ),
  -- sha256 of the raw token, lower-case hex
  constraint league_invitations_token_hash_check check (token_hash ~ '^[0-9a-f]{64}$'),
  constraint league_invitations_expiry_check check (expires_at > created_at),
  constraint league_invitations_one_outcome_check check (accepted_at is null or revoked_at is null)
);
comment on table public.league_invitations is 'S59: e-mail invitation to a league as admin or viewer. token_hash is sha256 (hex) of the raw token, which is never stored. Clients cannot read token_hash. An invitation is pending while accepted_at and revoked_at are both null.';

-- at most one pending invitation per league and address (case-insensitive; the check above keeps the address lower-case)
create unique index league_invitations_pending_email_idx
  on public.league_invitations (league_id, lower(email))
  where accepted_at is null and revoked_at is null;

-- 2. RLS: owner and admin read and revoke the invitations of their league. No policy for insert or delete,
--    and no policy for anon (RLS would deny it anyway; the grants are below).
alter table public.league_invitations enable row level security;

create policy league_invitations_select on public.league_invitations
  for select to authenticated
  using (public.has_league_role(league_id, array['owner', 'admin']::public.league_role[]));

create policy league_invitations_revoke on public.league_invitations
  for update to authenticated
  using (
    public.has_league_role(league_id, array['owner', 'admin']::public.league_role[])
    and accepted_at is null
    and revoked_at is null
  )
  with check (
    public.has_league_role(league_id, array['owner', 'admin']::public.league_role[])
    and revoked_at is not null
  );

-- 3. Grants: the default privileges of postgres would give the API roles arwdm (and TRUNCATE, REFERENCES,
--    TRIGGER). Revoke everything, then grant the column set that clients may read or change.
revoke all on table public.league_invitations from public, anon, authenticated;

grant select (id, league_id, email, role, invited_by, created_at, expires_at, accepted_at, revoked_at)
  on table public.league_invitations to authenticated;
grant update (revoked_at) on table public.league_invitations to authenticated;

-- 4. accept_league_invitation(token): the invitee accepts with the raw token from the e-mail link.
--    The caller's JWT e-mail (case-insensitive) must equal the invited address. Returns jsonb, does not raise
--    for a bad token, so clients check the 'error' key (same pattern as the S86 referee RPCs):
--      {"result": "accepted", "league_id": ..., "role": ...}   membership created (or kept if already a member)
--      {"error": "invalid_token"}     no invitation with this token (also for null or empty input)
--      {"error": "revoked"}           revoked by an owner or admin
--      {"error": "already_accepted"}  accepted before (a second call with the same token lands here)
--      {"error": "expired"}           expires_at has passed
--      {"error": "email_mismatch"}    the caller's e-mail is not the invited address
--    Checks run in that order; a failure changes nothing. Not authenticated: 42501 not_authenticated.
--    Security definer, search_path empty, execute for authenticated only.
create function public.accept_league_invitation(p_token text)
returns jsonb
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_caller uuid := auth.uid();
  v_email text := lower(btrim(coalesce(auth.jwt() ->> 'email', '')));
  v_hash text;
  v_inv public.league_invitations%rowtype;
begin
  if v_caller is null then
    raise exception 'not_authenticated' using errcode = '42501';
  end if;
  if p_token is null or p_token = '' then
    return jsonb_build_object('error', 'invalid_token');
  end if;

  v_hash := encode(extensions.digest(convert_to(p_token, 'UTF8'), 'sha256'), 'hex');

  select * into v_inv
    from public.league_invitations i
   where i.token_hash = v_hash
     for update;
  if not found then
    return jsonb_build_object('error', 'invalid_token');
  end if;
  if v_inv.revoked_at is not null then
    return jsonb_build_object('error', 'revoked');
  end if;
  if v_inv.accepted_at is not null then
    return jsonb_build_object('error', 'already_accepted');
  end if;
  if v_inv.expires_at <= now() then
    return jsonb_build_object('error', 'expired');
  end if;
  if v_email = '' or lower(btrim(v_inv.email)) <> v_email then
    return jsonb_build_object('error', 'email_mismatch');
  end if;

  -- an existing membership keeps its role; the invitation is still consumed
  insert into public.league_members (league_id, user_id, role)
  values (v_inv.league_id, v_caller, v_inv.role)
  on conflict (league_id, user_id) do nothing;

  update public.league_invitations
     set accepted_at = now()
   where id = v_inv.id;

  return jsonb_build_object('result', 'accepted', 'league_id', v_inv.league_id, 'role', v_inv.role);
end;
$$;
comment on function public.accept_league_invitation(text) is 'S59: invitee accepts a pending invitation with the raw token; the caller e-mail must match. Returns {result: accepted} or {error: invalid_token | revoked | already_accepted | expired | email_mismatch}. Raises 42501 not_authenticated. Security definer, search_path empty.';

revoke execute on function public.accept_league_invitation(text) from public, anon;
grant execute on function public.accept_league_invitation(text) to authenticated;
