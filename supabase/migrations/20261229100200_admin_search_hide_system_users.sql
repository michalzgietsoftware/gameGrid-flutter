-- migration: 20261229100200_admin_search_hide_system_users.sql
-- purpose: S143 owner request (2026-12-29): admin_search_users never returns the structural system and archive
--   accounts (00000000-...-0001 and -0002, see 20260101000400_system_users_guard.sql). Same signature, grants and
--   result columns as in 20261229100100_admin_panel.sql; only the where clause gains the exclusion.
-- rollback: restore the body of admin_search_users from 20261229100100_admin_panel.sql section 7.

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
  where u.id not in ('00000000-0000-0000-0000-000000000001'::uuid, '00000000-0000-0000-0000-000000000002'::uuid)
    and (v_query = ''
      or position(v_query in lower(coalesce(u.email, ''))) > 0
      or position(v_query in lower(coalesce(p.full_name, ''))) > 0)
  order by u.email, u.id
  limit least(greatest(coalesce(p_limit, 50), 1), 100)
  offset greatest(coalesce(p_offset, 0), 0);
end;
$$;
comment on function public.admin_search_users(text, int, int) is 'S143 (decision 0024): platform admins only (not_admin, 42501). Accounts whose e-mail or profile name contains the trimmed query, case-insensitively (empty lists everyone), ordered by e-mail, at most 100 rows per call (p_limit capped, default 50). Returns id, e-mail, name, confirmed flag, dates and the stored account roles, sorted. Never the system and archive accounts. Nothing else of auth.users. Security definer, search_path empty.';

revoke execute on function public.admin_search_users(text, int, int) from public, anon;
grant execute on function public.admin_search_users(text, int, int) to authenticated;
