-- migration: 20261229100100_admin_panel.sql
-- purpose: S143 admin panel, part 2 (decision 0024). A platform admin finds accounts, reads their stored account
--          roles, grants and revokes organizer, team_owner and referee, and reads the audit log. Every admin
--          function checks platform_admin in SQL; every grant and revoke is logged.
-- spec: specification/2026-12-29_1000-admin-role-panel-and-user-roles.md
-- contents:
--   1. is_platform_admin(): has_capability(auth.uid(), 'platform_admin')
--   2. admin_audit_log: RLS, select for admins only, no client write
--   3. admin_log(text, uuid, jsonb): the only writer of the log (no API execute)
--   4. apply_account_role(uuid, user_capability, boolean): the shared grant/revoke body (no API execute)
--   5. admin_set_account_role(text, user_capability, boolean): SQL only, same contract, now on the shared body
--   6. admin_set_user_role(uuid, user_capability, boolean): the panel's grant/revoke, logged
--   7. admin_search_users(text, int, int)
--   8. admin_audit_entries(int, int)
-- rules:
--   - the enum value comes from 20261229100000_platform_admin_value.sql (a separate transaction)
--   - every security definer function: search_path = '' and fully qualified names
--   - auth refusals raise 42501 (not_admin), business refusals P0001 (role_not_assignable)
-- rollback: drop function public.admin_audit_entries(int, int), public.admin_search_users(text, int, int),
--           public.admin_set_user_role(uuid, public.user_capability, boolean); restore admin_set_account_role from
--           20261228100100_account_roles.sql section 4 (the old body); drop function
--           public.apply_account_role(uuid, public.user_capability, boolean), public.admin_log(text, uuid, jsonb),
--           public.is_platform_admin(); drop table public.admin_audit_log; delete the user_capabilities rows with
--           capability platform_admin.

--
-- 1. the admin check
--
create function public.is_platform_admin()
returns boolean
language sql
stable
security definer
set search_path = ''
as $$
  select coalesce(public.has_capability(auth.uid(), 'platform_admin'), false);
$$;
comment on function public.is_platform_admin() is 'S143 (decision 0024): true when auth.uid() holds the platform_admin account role. False for anon and for a missing user. Security definer, search_path empty.';

revoke execute on function public.is_platform_admin() from public, anon;
grant execute on function public.is_platform_admin() to authenticated;

--
-- 2. the audit log
--
create table public.admin_audit_log (
  id uuid primary key default gen_random_uuid(),
  actor_id uuid references auth.users (id) on delete set null,
  action text not null,
  target_user_id uuid references auth.users (id) on delete set null,
  details jsonb not null default '{}'::jsonb,
  created_at timestamptz not null default now()
);
comment on table public.admin_audit_log is 'S143 (decision 0024): one row per admin action (who, what, which account, details, when). Read by platform admins only; written only by security definer functions through admin_log. actor_id and target_user_id become null when the account is deleted.';

create index admin_audit_log_created_at_idx on public.admin_audit_log (created_at desc);

alter table public.admin_audit_log enable row level security;
create policy admin_audit_log_select_admin on public.admin_audit_log for select to authenticated
  using (public.is_platform_admin());

revoke all on public.admin_audit_log from public, anon, authenticated;
grant select on public.admin_audit_log to authenticated;

--
-- 3. the only writer of the log
--
create function public.admin_log(p_action text, p_target uuid, p_details jsonb)
returns void
language sql
security definer
set search_path = ''
as $$
  insert into public.admin_audit_log (actor_id, action, target_user_id, details)
  values (auth.uid(), p_action, p_target, coalesce(p_details, '{}'::jsonb));
$$;
comment on function public.admin_log(text, uuid, jsonb) is 'S143: appends a row to admin_audit_log with auth.uid() as the actor. Called by the admin functions only; no API execute. Security definer, search_path empty.';

revoke execute on function public.admin_log(text, uuid, jsonb) from public, anon, authenticated, service_role;

--
-- 4. the shared grant/revoke body of admin_set_account_role (SQL) and admin_set_user_role (panel)
--
create function public.apply_account_role(p_uid uuid, p_role public.user_capability, p_on boolean)
returns text
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_count int;
begin
  if p_on then
    insert into public.user_capabilities (user_id, capability, source)
    values (p_uid, p_role, 'granted')
    on conflict (user_id, capability) do nothing;
    get diagnostics v_count = row_count;
    return case when v_count = 1 then 'granted' else 'unchanged' end;
  end if;

  -- revoking referee declines the open assignments exactly as set_referee_capability(false) does
  if p_role = 'referee' then
    perform public.decline_open_referee_assignments(p_uid);
  end if;
  delete from public.user_capabilities where user_id = p_uid and capability = p_role;
  get diagnostics v_count = row_count;
  return case when v_count = 1 then 'revoked' else 'unchanged' end;
end;
$$;
comment on function public.apply_account_role(uuid, public.user_capability, boolean) is 'S143: grants (source granted) or revokes an account role for a user id; revoking referee declines the open assignments. Returns granted, revoked or unchanged. The shared body of admin_set_account_role and admin_set_user_role. No API execute. Security definer, search_path empty.';

revoke execute on function public.apply_account_role(uuid, public.user_capability, boolean) from public, anon, authenticated, service_role;

--
-- 5. the owner helper: same signature, results and grants (SQL only), now on the shared body
--
create or replace function public.admin_set_account_role(p_email text, p_role public.user_capability, p_on boolean)
returns text
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_uid uuid;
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

  return public.apply_account_role(v_uid, p_role, p_on);
end;
$$;
comment on function public.admin_set_account_role(text, public.user_capability, boolean) is 'S137 (decision 0023), body shared since S143: platform owner only, from the SQL editor or psql as postgres. Grants (true) or revokes (false) an account role, platform_admin included, for the confirmed user with this e-mail (case-insensitive, trimmed). Returns granted, revoked, unchanged or no_user. Revoking referee declines the open assignments. Not logged. No API role can execute it. Security definer, search_path empty.';

revoke all on function public.admin_set_account_role(text, public.user_capability, boolean) from public, anon, authenticated, service_role;

--
-- 6. the panel's grant/revoke
--
create function public.admin_set_user_role(p_user_id uuid, p_role public.user_capability, p_on boolean)
returns text
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_result text;
begin
  if not public.is_platform_admin() then
    raise exception 'not_admin' using errcode = '42501';
  end if;
  if p_user_id is null or p_role is null or p_on is null then
    raise exception 'invalid_argument' using errcode = '22023';
  end if;
  -- the panel cannot create admins (decision 0024): platform_admin is granted in the SQL editor only
  if p_role = 'platform_admin' then
    raise exception 'role_not_assignable';
  end if;
  if not exists (select 1 from auth.users u where u.id = p_user_id) then
    return 'no_user';
  end if;

  v_result := public.apply_account_role(p_user_id, p_role, p_on);
  if v_result in ('granted', 'revoked') then
    perform public.admin_log(
      case v_result when 'granted' then 'role_granted' else 'role_revoked' end,
      p_user_id,
      jsonb_build_object('role', p_role::text)
    );
  end if;
  return v_result;
end;
$$;
comment on function public.admin_set_user_role(uuid, public.user_capability, boolean) is 'S143 (decision 0024): platform admins only (not_admin, 42501). Grants or revokes organizer, team_owner or referee for the user id; platform_admin raises role_not_assignable (P0001). Returns granted, revoked, unchanged or no_user. Revoking referee declines the open assignments. Logs role_granted and role_revoked. Security definer, search_path empty.';

revoke execute on function public.admin_set_user_role(uuid, public.user_capability, boolean) from public, anon;
grant execute on function public.admin_set_user_role(uuid, public.user_capability, boolean) to authenticated;

--
-- 7. account search
--
create function public.admin_search_users(p_query text, p_limit int default 50, p_offset int default 0)
returns table (
  user_id uuid,
  email text,
  full_name text,
  email_confirmed boolean,
  created_at timestamptz,
  last_sign_in_at timestamptz,
  roles text[]
)
language plpgsql
stable
security definer
set search_path = ''
as $$
#variable_conflict use_column
declare
  v_query text := lower(btrim(coalesce(p_query, '')));
begin
  if not public.is_platform_admin() then
    raise exception 'not_admin' using errcode = '42501';
  end if;

  return query
  select u.id,
         u.email::text,
         p.full_name,
         u.email_confirmed_at is not null,
         u.created_at,
         u.last_sign_in_at,
         coalesce(
           (select array_agg(uc.capability::text order by uc.capability::text)
            from public.user_capabilities uc
            where uc.user_id = u.id),
           '{}'::text[])
  from auth.users u
  left join public.profiles p on p.id = u.id
  where v_query = ''
     or position(v_query in lower(coalesce(u.email, ''))) > 0
     or position(v_query in lower(coalesce(p.full_name, ''))) > 0
  order by u.email, u.id
  limit least(greatest(coalesce(p_limit, 50), 1), 100)
  offset greatest(coalesce(p_offset, 0), 0);
end;
$$;
comment on function public.admin_search_users(text, int, int) is 'S143 (decision 0024): platform admins only (not_admin, 42501). Accounts whose e-mail or profile name contains the trimmed query, case-insensitively (empty lists everyone), ordered by e-mail, at most 100 rows per call (p_limit capped, default 50). Returns id, e-mail, name, confirmed flag, dates and the stored account roles, sorted. Nothing else of auth.users. Security definer, search_path empty.';

revoke execute on function public.admin_search_users(text, int, int) from public, anon;
grant execute on function public.admin_search_users(text, int, int) to authenticated;

--
-- 8. the audit log, newest first, with e-mails
--
create function public.admin_audit_entries(p_limit int default 50, p_offset int default 0)
returns table (
  id uuid,
  created_at timestamptz,
  actor_email text,
  action text,
  target_email text,
  details jsonb
)
language plpgsql
stable
security definer
set search_path = ''
as $$
#variable_conflict use_column
begin
  if not public.is_platform_admin() then
    raise exception 'not_admin' using errcode = '42501';
  end if;

  return query
  select l.id,
         l.created_at,
         a.email::text,
         l.action,
         t.email::text,
         l.details
  from public.admin_audit_log l
  left join auth.users a on a.id = l.actor_id
  left join auth.users t on t.id = l.target_user_id
  order by l.created_at desc, l.id desc
  limit least(greatest(coalesce(p_limit, 50), 1), 100)
  offset greatest(coalesce(p_offset, 0), 0);
end;
$$;
comment on function public.admin_audit_entries(int, int) is 'S143 (decision 0024): platform admins only (not_admin, 42501). The admin audit log with the actor and target e-mails, newest first, at most 100 rows per call (default 50). Security definer, search_path empty.';

revoke execute on function public.admin_audit_entries(int, int) from public, anon;
grant execute on function public.admin_audit_entries(int, int) to authenticated;
