-- migration: 20261214130000_role_helpers.sql
-- purpose: S55 role helper functions for policies (is_league_member, league_role, has_league_role). No policy or table change.
-- spec: specification/2026-12-06_1330-role-helper-functions.md (S55), depends on S54 (20261214120000_league_members.sql)
-- contents:
--   - is_league_member(p_league_id uuid) returns boolean
--   - league_role(p_league_id uuid) returns public.league_role
--   - has_league_role(p_league_id uuid, p_roles public.league_role[]) returns boolean
-- rules:
--   - all three: stable, security definer, set search_path = '' (every name qualified: public.*, auth.uid())
--   - never raise: auth.uid() null, null league id, null or empty role array and no row all give false / null
--   - security definer: the function owner (the migration role) bypasses RLS on league_members, so a policy that
--     calls these helpers does not recurse into league_members RLS (the own-rows policy from S54)
--   - execute: revoked from public, granted to authenticated and anon (anon gets false / null, auth.uid() is null)

--
-- is_league_member: true when the caller has any membership row in the league
--
create function public.is_league_member(p_league_id uuid)
returns boolean
language sql
stable
security definer
set search_path = ''
as $$
  select exists (
    select 1
    from public.league_members m
    where m.league_id = p_league_id
      and m.user_id = auth.uid()
  );
$$;
comment on function public.is_league_member(uuid) is 'S55: true when auth.uid() has a membership row in the league. False for anon, null league id or no row. Never raises; security definer so policies do not recurse into league_members RLS.';

--
-- league_role: the caller's role in the league, null when there is no row
--
create function public.league_role(p_league_id uuid)
returns public.league_role
language sql
stable
security definer
set search_path = ''
as $$
  select m.role
  from public.league_members m
  where m.league_id = p_league_id
    and m.user_id = auth.uid();
$$;
comment on function public.league_role(uuid) is 'S55: the role of auth.uid() in the league (owner, admin, viewer), null for anon, null league id or no row. Never raises; security definer so policies do not recurse into league_members RLS.';

--
-- has_league_role: true when the caller''s role is one of p_roles; never null
--
create function public.has_league_role(p_league_id uuid, p_roles public.league_role[])
returns boolean
language sql
stable
security definer
set search_path = ''
as $$
  select exists (
    select 1
    from public.league_members m
    where m.league_id = p_league_id
      and m.user_id = auth.uid()
      and m.role = any (p_roles)
  );
$$;
comment on function public.has_league_role(uuid, public.league_role[]) is 'S55: true when the role of auth.uid() in the league is one of p_roles. False (never null) for anon, null league id, null or empty array, or no row. Never raises; security definer so policies do not recurse into league_members RLS.';

--
-- privileges: no PUBLIC execute; authenticated and anon may call (anon gets false / null)
--
revoke execute on function public.is_league_member(uuid) from public;
revoke execute on function public.league_role(uuid) from public;
revoke execute on function public.has_league_role(uuid, public.league_role[]) from public;

grant execute on function public.is_league_member(uuid) to authenticated, anon;
grant execute on function public.league_role(uuid) to authenticated, anon;
grant execute on function public.has_league_role(uuid, public.league_role[]) to authenticated, anon;
