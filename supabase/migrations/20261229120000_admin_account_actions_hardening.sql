-- migration: 20261229120000_admin_account_actions_hardening.sql
-- purpose: S144 iteration 2 (review findings). The structural system and archive accounts (00000000-...-0001 and
--   -0002) are out of reach of the admin actions, as they are out of the S143 search; admin_update_full_name trims all
--   white space on the server and reads the profile once; the Edge Function admin-account can ask whether an address
--   is in use (the Auth update answers 500 for a duplicate, not 422).
-- spec: specification/2026-12-29_1010-admin-account-actions.md
-- contents:
--   1. is_system_user(uuid): the two structural ids
--   2. admin_update_full_name: structural accounts are no_user, white space trimmed, one profile read
--   3. admin_set_user_role: structural accounts are no_user
--   4. admin_email_in_use(text, uuid): service role only
-- rollback: drop function public.admin_email_in_use(text, uuid); restore admin_update_full_name from
--           20261229110000_admin_account_actions.sql and admin_set_user_role from 20261229100100_admin_panel.sql;
--           drop function public.is_system_user(uuid).

--
-- 1. the structural accounts (see 20260101000400_system_users_guard.sql)
--
create function public.is_system_user(p_user uuid)
returns boolean
language sql
immutable
set search_path = ''
as $$
  select p_user in ('00000000-0000-0000-0000-000000000001'::uuid, '00000000-0000-0000-0000-000000000002'::uuid);
$$;
comment on function public.is_system_user(uuid) is 'S144: true for the structural system and archive accounts. Used by the admin actions to refuse them as no_user. No API execute.';

revoke all on function public.is_system_user(uuid) from public, anon, authenticated;

--
-- 2. the name change
--
create or replace function public.admin_update_full_name(p_user_id uuid, p_full_name text)
returns void
language plpgsql
security definer
set search_path = ''
as $$
declare
  -- trim every leading and trailing white space (tab, newline, no-break space), not only U+0020
  v_name text := regexp_replace(coalesce(p_full_name, ''), '^[[:space:] ]+|[[:space:] ]+$', '', 'g');
  v_old text;
begin
  if not public.is_platform_admin() then
    raise exception 'not_admin' using errcode = '42501';
  end if;
  if p_user_id is null then
    raise exception 'invalid_argument' using errcode = '22023';
  end if;
  if public.is_system_user(p_user_id) then
    raise exception 'no_user' using errcode = 'P0002';
  end if;

  select p.full_name into v_old from public.profiles p where p.id = p_user_id for update;
  if not found then
    raise exception 'no_user' using errcode = 'P0002';
  end if;
  if v_name = '' then
    raise exception 'full_name_required';
  end if;
  if char_length(v_name) > 100 then
    raise exception 'full_name_too_long';
  end if;

  update public.profiles
     set full_name = v_name, updated_at = now(), updated_by = auth.uid()
   where id = p_user_id;

  perform public.admin_log(
    'full_name_changed',
    p_user_id,
    jsonb_build_object('from', v_old, 'to', v_name)
  );
end;
$$;
comment on function public.admin_update_full_name(uuid, text) is 'S144 (decision 0024): platform admins only (not_admin, 42501). Sets profiles.full_name of the user (all leading and trailing white space trimmed, 1 to 100 characters: full_name_required, full_name_too_long, P0001; a missing account and the structural system and archive accounts are no_user, P0002) and logs full_name_changed with the old and the new name. Security definer, search_path empty.';

--
-- 3. the role change of the panel: the structural accounts are no_user
--
create or replace function public.admin_set_user_role(p_user_id uuid, p_role public.user_capability, p_on boolean)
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
  if public.is_system_user(p_user_id)
     or not exists (select 1 from auth.users u where u.id = p_user_id) then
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
comment on function public.admin_set_user_role(uuid, public.user_capability, boolean) is 'S143 (decision 0024): platform admins only (not_admin, 42501). Grants or revokes organizer, team_owner or referee for the user id; platform_admin raises role_not_assignable (P0001). Returns granted, revoked, unchanged or no_user (also for the structural system and archive accounts, S144). Revoking referee declines the open assignments. Logs role_granted and role_revoked. Security definer, search_path empty.';

--
-- 4. is the address used by another account? (the Auth update answers 500 for a duplicate)
--
create function public.admin_email_in_use(p_email text, p_except uuid)
returns boolean
language sql
stable
security definer
set search_path = ''
as $$
  select exists (
    select 1
      from auth.users u
     where lower(u.email) = lower(btrim(coalesce(p_email, '')))
       and u.id is distinct from p_except
  );
$$;
comment on function public.admin_email_in_use(text, uuid) is 'S144: true when another account than p_except uses the address (case-insensitive, trimmed). Called by admin-account before the e-mail change; service role only. Security definer, search_path empty.';

revoke all on function public.admin_email_in_use(text, uuid) from public, anon, authenticated;
grant execute on function public.admin_email_in_use(text, uuid) to service_role;
