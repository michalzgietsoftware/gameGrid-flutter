-- migration: 20261230110000_admin_review_fixes.sql
-- purpose: S169 (decision 0025). The admin cannot change an e-mail address any more, and the admin audit log keeps
--   no personal values: only which field changed. The cold reviews of v0.9.2 also asked admin_search_users to use
--   is_system_user instead of two literal ids.
-- spec: specification/2026-12-30_0930-admin-panel-review-fixes.md
-- contents:
--   1. admin_email_in_use(text, uuid) is dropped (only the removed e-mail change called it)
--   2. admin_update_full_name logs {"fields": ["full_name"]} instead of the old and new name
--   3. the existing email_changed and full_name_changed rows lose their values
--   4. admin_search_users hides the structural accounts through is_system_user
--   5. the table comment of admin_audit_log states the rule
-- rollback: restore admin_update_full_name from 20261229120000_admin_account_actions_hardening.sql, admin_search_users
--   from 20261229100200_admin_search_hide_system_users.sql and recreate admin_email_in_use from the same hardening
--   file (section 4). The scrubbed values cannot be restored.

--
-- 1. the e-mail change is gone
--
drop function public.admin_email_in_use(text, uuid);

--
-- 2. the name change logs the field only
--
create or replace function public.admin_update_full_name(p_user_id uuid, p_full_name text)
returns void
language plpgsql
security definer
set search_path = ''
as $$
declare
  -- trim every leading and trailing white space (tab, newline, no-break space), not only U+0020
  v_name text := regexp_replace(coalesce(p_full_name, ''), E'^[[:space:]\\u00a0]+|[[:space:]\\u00a0]+$', '', 'g');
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

  perform 1 from public.profiles p where p.id = p_user_id for update;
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
    jsonb_build_object('fields', jsonb_build_array('full_name'))
  );
end;
$$;
comment on function public.admin_update_full_name(uuid, text) is 'S144 (decision 0024), S169 (decision 0025): platform admins only (not_admin, 42501). Sets profiles.full_name of the user (all leading and trailing white space trimmed, 1 to 100 characters: full_name_required, full_name_too_long, P0001; a missing account and the structural system and archive accounts are no_user, P0002) and logs full_name_changed with the field name only, never the old or new name. Security definer, search_path empty.';

--
-- 3. scrub the existing rows: field names only
--
update public.admin_audit_log
   set details = jsonb_build_object('fields', jsonb_build_array('email'))
 where action = 'email_changed';

update public.admin_audit_log
   set details = jsonb_build_object('fields', jsonb_build_array('full_name'))
 where action = 'full_name_changed';

--
-- 4. the search hides the structural accounts through is_system_user
--
create or replace function public.admin_search_users(p_query text, p_limit int default 50, p_offset int default 0)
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
  where not public.is_system_user(u.id)
    and (v_query = ''
      or position(v_query in lower(coalesce(u.email, ''))) > 0
      or position(v_query in lower(coalesce(p.full_name, ''))) > 0)
  order by u.email, u.id
  limit least(greatest(coalesce(p_limit, 50), 1), 100)
  offset greatest(coalesce(p_offset, 0), 0);
end;
$$;
comment on function public.admin_search_users(text, int, int) is 'S143 (decision 0024): platform admins only (not_admin, 42501). Accounts whose e-mail or profile name contains the trimmed query, case-insensitively (empty lists everyone), ordered by e-mail, at most 100 rows per call (p_limit capped, default 50). Returns id, e-mail, name, confirmed flag, dates and the stored account roles, sorted. Never the system and archive accounts (is_system_user, S169). Nothing else of auth.users. Security definer, search_path empty.';

revoke execute on function public.admin_search_users(text, int, int) from public, anon;
grant execute on function public.admin_search_users(text, int, int) to authenticated;

--
-- 5. the rule of the log
--
comment on table public.admin_audit_log is 'S143 (decision 0024): one row per admin action (who, what, which account, details, when). Read by platform admins only; written only by security definer functions through admin_log. actor_id and target_user_id become null when the account is deleted. S169 (decision 0025): details hold field names and flags, never personal values such as names or e-mail addresses.';
