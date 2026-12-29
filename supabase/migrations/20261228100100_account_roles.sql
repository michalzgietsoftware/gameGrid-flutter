-- migration: 20261228100100_account_roles.sql
-- purpose: S137 account roles, part 2 (decision 0023). The platform owner grants organizer, team_owner and referee;
--          the app cannot. Creating a league needs organizer, creating a team profile needs team_owner, and the
--          referee role is no longer self-declared.
-- spec: specification/2026-12-28_1010-account-roles-schema-and-gates.md
-- contents:
--   1. source check on user_capabilities: self_declared, granted (owner helper) and backfill
--   2. decline_open_referee_assignments(uuid): the decline loop, shared by both referee paths (no API execute)
--   3. set_referee_capability: true is refused (role_granted_by_admin), false declines as before
--   4. admin_set_account_role(text, user_capability, boolean): SQL only (owner), grant or revoke by e-mail
--   5. my_account_roles(): the caller's stored roles plus statistician when derived
--   6. policies: leagues_insert and team_profiles_insert also need the account role
--   7. backfill: league owners get organizer, team owners get team_owner
-- rules:
--   - the enum values come from 20261228100000_account_role_values.sql (a separate transaction)
--   - every security definer function: search_path = '' and fully qualified names; execute revoked from public,
--     anon and authenticated where the API must not call it; admin_set_account_role is not executable by any API role
--   - business refusals raise P0001 with the spec's code, auth refusals 42501
-- rollback: restore leagues_insert and team_profiles_insert without the has_capability term (from
--           20260601000000_production_hardening_delta.sql and 20261216120000_team_profiles.sql); restore
--           set_referee_capability from 20261222100000_referee_role_and_assignment_states.sql; drop function
--           public.my_account_roles(), public.admin_set_account_role(text, public.user_capability, boolean) and
--           public.decline_open_referee_assignments(uuid); drop the source check and add back
--           check (source = 'self_declared'); delete the rows with source granted or backfill.

--
-- 1. source of a capability row
--
alter table public.user_capabilities drop constraint user_capabilities_source_check;
alter table public.user_capabilities add constraint user_capabilities_source_check
  check (source in ('self_declared', 'granted', 'backfill'));

comment on type public.user_capability is 'System-level account role (S63, S137, decision 0023): referee, organizer (creates leagues), team_owner (creates team profiles). Granted only by the platform owner (admin_set_account_role) or by the backfill; referee was self-declared before S137 and can no longer be declared.';
comment on table public.user_capabilities is 'Account roles of a user (S63, S137). source: self_declared (rows before S137), granted (admin_set_account_role, SQL only) or backfill (S137 migration). Read by the user only; written by the owner helper, the backfill and set_referee_capability (withdraw only).';

--
-- 2. the decline of open referee assignments, shared by set_referee_capability and admin_set_account_role
--
create function public.decline_open_referee_assignments(p_user uuid)
returns void
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_match_id uuid;
begin
  -- lock the matches in id order, then decline the open assignments of the user that have not started
  for v_match_id in
    select m.id
    from public.matches m
    join public.match_referees mr on mr.match_id = m.id
    where mr.referee_user_id = p_user
      and mr.status in ('pending', 'confirmed')
      and m.started_at is null
    order by m.id
    for update of m
  loop
    update public.match_referees
    set status = 'declined',
        responded_at = now(),
        status_changed_at = now()
    where match_id = v_match_id
      and referee_user_id = p_user
      and status in ('pending', 'confirmed');

    -- S106: each declined assignment queues referee_assignment_declined to the owner
    perform public.referee_assignment_enqueue(v_match_id, p_user, 'declined', now());
  end loop;
end;
$$;
comment on function public.decline_open_referee_assignments(uuid) is 'S137: declines the pending and confirmed assignments of the user for matches that have not started, and queues each declined mail (S106). Called by set_referee_capability(false) and by admin_set_account_role revoking referee. No API execute. Security definer, search_path empty.';

revoke execute on function public.decline_open_referee_assignments(uuid) from public, anon, authenticated, service_role;

--
-- 3. set_referee_capability: the user can no longer declare the referee role; withdrawing still works
--    (same signature and grants, so an old client gets a clear error instead of a missing function)
--
create or replace function public.set_referee_capability(p_on boolean)
returns void
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_uid uuid := auth.uid();
begin
  if v_uid is null then
    raise exception 'not_authenticated' using errcode = '42501';
  end if;
  if p_on is null then
    raise exception 'invalid_argument';
  end if;

  -- the referee role is granted by the platform owner (admin_set_account_role), never by the user
  if p_on then
    raise exception 'role_granted_by_admin';
  end if;

  delete from public.user_capabilities where user_id = v_uid and capability = 'referee';
  perform public.decline_open_referee_assignments(v_uid);
end;
$$;
comment on function public.set_referee_capability(boolean) is 'Any signed-in user (S63, S137): withdraws (false) the referee role, which declines the pending and the confirmed not-started assignments of the user. true raises role_granted_by_admin (P0001) and writes nothing: the platform owner grants the role. Raises invalid_argument for null. Security definer, search_path empty.';

--
-- 4. owner helper: SQL only (psql or the SQL editor as postgres); no API role may execute it
--
create function public.admin_set_account_role(p_email text, p_role public.user_capability, p_on boolean)
returns text
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_uid uuid;
  v_count int;
begin
  if p_email is null or p_role is null or p_on is null then
    raise exception 'invalid_argument' using errcode = '22023';
  end if;

  -- confirmed accounts only; the e-mail is compared lower-case and trimmed
  select u.id into v_uid
  from auth.users u
  where lower(u.email) = lower(btrim(p_email))
    and u.email_confirmed_at is not null;
  if v_uid is null then
    return 'no_user';
  end if;

  if p_on then
    insert into public.user_capabilities (user_id, capability, source)
    values (v_uid, p_role, 'granted')
    on conflict (user_id, capability) do nothing;
    get diagnostics v_count = row_count;
    return case when v_count = 1 then 'granted' else 'unchanged' end;
  end if;

  -- revoking referee declines the open assignments exactly as set_referee_capability(false) does
  if p_role = 'referee' then
    perform public.decline_open_referee_assignments(v_uid);
  end if;
  delete from public.user_capabilities where user_id = v_uid and capability = p_role;
  get diagnostics v_count = row_count;
  return case when v_count = 1 then 'revoked' else 'unchanged' end;
end;
$$;
comment on function public.admin_set_account_role(text, public.user_capability, boolean) is 'S137 (decision 0023): platform owner only, from the SQL editor or psql as postgres. Grants (true) or revokes (false) an account role for the confirmed user with this e-mail (case-insensitive, trimmed). Returns granted, revoked, unchanged or no_user. Revoking referee declines the open assignments. No API role can execute it. Security definer, search_path empty.';

revoke all on function public.admin_set_account_role(text, public.user_capability, boolean) from public, anon, authenticated, service_role;

--
-- 5. the caller's account roles, sorted; statistician is derived (S108) and added when the caller has it
--
create function public.my_account_roles()
returns text[]
language sql
stable
security invoker
set search_path = ''
as $$
  select coalesce(array(
    select uc.capability::text
    from public.user_capabilities uc
    where uc.user_id = auth.uid()
    union
    select 'statistician'
    where public.is_statistician(auth.uid())
    order by 1
  ), '{}'::text[]);
$$;
comment on function public.my_account_roles() is 'S137: the stored account roles of auth.uid() (own rows only, through user_capabilities_select_own) plus statistician when is_statistician holds, sorted. Empty array when none. Security invoker, search_path empty.';

revoke execute on function public.my_account_roles() from public, anon;
grant execute on function public.my_account_roles() to authenticated;

--
-- 6. insert gates: the account role is required on top of the existing conditions
--
drop policy leagues_insert on public.leagues;
create policy leagues_insert on public.leagues for insert to authenticated
  with check (auth.uid() = user_id and public.has_capability(auth.uid(), 'organizer'));

drop policy team_profiles_insert on public.team_profiles;
create policy team_profiles_insert on public.team_profiles for insert to authenticated
  with check (
    created_by = auth.uid()
    and public.current_user_email_confirmed()
    and public.has_capability(auth.uid(), 'team_owner')
  );

--
-- 7. backfill: every existing owner keeps the ability to create what they already own (on conflict nothing)
--
insert into public.user_capabilities (user_id, capability, source)
select lm.user_id, 'organizer'::public.user_capability, 'backfill'
from public.league_members lm
where lm.role = 'owner'
on conflict (user_id, capability) do nothing;

insert into public.user_capabilities (user_id, capability, source)
select tm.user_id, 'team_owner'::public.user_capability, 'backfill'
from public.team_managers tm
where tm.role = 'owner'
on conflict (user_id, capability) do nothing;
