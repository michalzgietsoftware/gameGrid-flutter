-- migration: 20261214180000_league_member_rpcs.sql
-- purpose: S122 league member management. league_members has no write policy and no write grant (S56), so
--          membership changes go through five security definer RPCs; the rate-limit store for adds is here too.
-- spec: specification/2026-12-06_1356-league-member-management-rpcs.md (S122)
-- decisions: docs/rbac.md (members rows), owner only for add, change and remove; leave for any member but the owner.
-- contents:
--   - league_member_add_attempts: rate-limit store (RLS on, no policy, no privilege for any API role)
--   - add_league_member_by_email(league uuid, email text, role league_role) returns table(result text, user_id uuid)   (owner)
--   - change_league_member_role(league uuid, user uuid, role league_role)                  (owner)
--   - remove_league_member(league uuid, user uuid)                                          (owner)
--   - leave_league(league uuid)                                                             (any member but the owner)
--   - list_league_members(league uuid) returns table(...)                                   (owner and admin)
-- errors (stable messages, the Dart client maps them by message, see lib/services/error_mapper.dart):
--   42501 not_league_owner, not_league_admin, not_league_member, role_not_grantable, owner_row_locked,
--         owner_cannot_leave, rate_limited
--   P0002 member_not_found (change, remove)
--   add returns a result instead of raising: 'added', 'user_not_found', 'already_member' (see the S122 Backtrack)
-- rules:
--   - every function: security definer, set search_path = '', schema-qualified names, execute revoked from
--     public and anon, granted to authenticated
--   - the league row is locked for update by the owner actions (add, change, remove), so they cannot interleave
--   - the owner role is never granted, changed or removed; the owner cannot leave

--
-- 1. rate-limit store: one row per add call of an owner. Clients get no privilege and no policy; only the
--    functions below read or write it. Rows older than the window are deleted by add_league_member_by_email.
--
create table public.league_member_add_attempts (
  id bigint generated always as identity primary key,
  owner_id uuid not null references public.profiles (id) on delete cascade,
  attempted_at timestamp with time zone not null default now()
);
comment on table public.league_member_add_attempts is 'S122: one row per add_league_member_by_email call that passes the owner check; read by the rate limit (20 per owner per hour). No API role has a privilege; RLS on, no policy.';

create index league_member_add_attempts_owner_idx on public.league_member_add_attempts (owner_id, attempted_at);

alter table public.league_member_add_attempts enable row level security;
revoke all on table public.league_member_add_attempts from public, anon, authenticated;

--
-- 2. add_league_member_by_email: the owner adds a confirmed user by e-mail address, as admin or viewer.
--    The e-mail is trimmed and compared case-insensitively. An empty, unknown, unconfirmed, banned, deleted or
--    ambiguous address gives result 'user_not_found'; a current member gives 'already_member'. Both are returned,
--    not raised, so the rate-limit row of the attempt commits (see the S122 Backtrack). The reason is visible to
--    the owner only.
--
create function public.add_league_member_by_email(
  p_league_id uuid,
  p_email text,
  p_role public.league_role
)
returns table (result text, user_id uuid)
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_caller uuid := auth.uid();
  v_email text := lower(btrim(coalesce(p_email, '')));
  v_user uuid := null;
  v_matches int := 0;
  v_recent int;
  v_result text;
begin
  if not public.has_league_role(p_league_id, array['owner']::public.league_role[]) then
    raise exception 'not_league_owner' using errcode = '42501';
  end if;
  if p_role is null or p_role not in ('admin'::public.league_role, 'viewer'::public.league_role) then
    raise exception 'role_not_grantable' using errcode = '42501';
  end if;

  perform 1 from public.leagues l where l.id = p_league_id for update;

  -- rate limit: 20 add calls per owner per hour (all leagues of the owner). Old rows are removed here.
  delete from public.league_member_add_attempts a
   where a.attempted_at < now() - interval '1 hour';
  select count(*) into v_recent
    from public.league_member_add_attempts a
   where a.owner_id = v_caller
     and a.attempted_at >= now() - interval '1 hour';
  if v_recent >= 20 then
    raise exception 'rate_limited' using errcode = '42501';
  end if;
  insert into public.league_member_add_attempts (owner_id) values (v_caller);

  -- every attempt above is counted; the outcomes below are returned, not raised, so the count row commits
  if v_email <> '' then
    select (array_agg(u.id))[1], count(*) into v_user, v_matches
      from auth.users u
     where lower(u.email) = v_email
       and u.email_confirmed_at is not null
       and (u.banned_until is null or u.banned_until <= now())
       and u.deleted_at is null;
  end if;

  if v_matches <> 1 then
    v_result := 'user_not_found';
  elsif exists (select 1 from public.league_members m where m.league_id = p_league_id and m.user_id = v_user) then
    v_result := 'already_member';
  else
    insert into public.league_members (league_id, user_id, role)
    values (p_league_id, v_user, p_role);
    v_result := 'added';
  end if;

  return query select v_result, case when v_result = 'added' then v_user else null::uuid end;
end;
$$;
comment on function public.add_league_member_by_email(uuid, text, public.league_role) is 'S122: owner adds a confirmed, not banned or deleted user (case-insensitive, trimmed e-mail) as admin or viewer. Returns result added (user_id set), user_not_found or already_member (user_id null). Every attempt past the owner and role checks counts toward the rate limit (20 per owner per hour). Errors: 42501 not_league_owner, role_not_grantable, rate_limited. Security definer, search_path empty.';

--
-- 3. change_league_member_role: owner only. The target must be a member; the owner row cannot change.
--
create function public.change_league_member_role(
  p_league_id uuid,
  p_user_id uuid,
  p_role public.league_role
)
returns void
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_current public.league_role;
begin
  if not public.has_league_role(p_league_id, array['owner']::public.league_role[]) then
    raise exception 'not_league_owner' using errcode = '42501';
  end if;
  if p_role is null or p_role not in ('admin'::public.league_role, 'viewer'::public.league_role) then
    raise exception 'role_not_grantable' using errcode = '42501';
  end if;

  perform 1 from public.leagues l where l.id = p_league_id for update;

  select m.role into v_current
    from public.league_members m
   where m.league_id = p_league_id and m.user_id = p_user_id;
  if not found then
    raise exception 'member_not_found' using errcode = 'P0002';
  end if;
  if v_current = 'owner' then
    raise exception 'owner_row_locked' using errcode = '42501';
  end if;

  update public.league_members m
     set role = p_role
   where m.league_id = p_league_id and m.user_id = p_user_id;
end;
$$;
comment on function public.change_league_member_role(uuid, uuid, public.league_role) is 'S122: owner changes a non-owner member to admin or viewer. Errors: 42501 not_league_owner, role_not_grantable, owner_row_locked; P0002 member_not_found. Locks the league row. Security definer, search_path empty.';

--
-- 4. remove_league_member: owner only. The owner row cannot be removed.
--
create function public.remove_league_member(p_league_id uuid, p_user_id uuid)
returns void
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_current public.league_role;
begin
  if not public.has_league_role(p_league_id, array['owner']::public.league_role[]) then
    raise exception 'not_league_owner' using errcode = '42501';
  end if;

  perform 1 from public.leagues l where l.id = p_league_id for update;

  select m.role into v_current
    from public.league_members m
   where m.league_id = p_league_id and m.user_id = p_user_id;
  if not found then
    raise exception 'member_not_found' using errcode = 'P0002';
  end if;
  if v_current = 'owner' then
    raise exception 'owner_row_locked' using errcode = '42501';
  end if;

  delete from public.league_members m
   where m.league_id = p_league_id and m.user_id = p_user_id;
end;
$$;
comment on function public.remove_league_member(uuid, uuid) is 'S122: owner removes a non-owner member. Errors: 42501 not_league_owner, owner_row_locked; P0002 member_not_found. Locks the league row. Security definer, search_path empty.';

--
-- 5. leave_league: the caller removes their own membership. The owner cannot leave (the owner row mirrors
--    leagues.user_id and is handed over only by profile deletion).
--
create function public.leave_league(p_league_id uuid)
returns void
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_current public.league_role;
begin
  select m.role into v_current
    from public.league_members m
   where m.league_id = p_league_id and m.user_id = auth.uid();
  if not found then
    raise exception 'not_league_member' using errcode = '42501';
  end if;
  if v_current = 'owner' then
    raise exception 'owner_cannot_leave' using errcode = '42501';
  end if;

  delete from public.league_members m
   where m.league_id = p_league_id and m.user_id = auth.uid();
end;
$$;
comment on function public.leave_league(uuid) is 'S122: the caller leaves a league where they are admin or viewer. Errors: 42501 not_league_member, owner_cannot_leave. Security definer, search_path empty.';

--
-- 6. list_league_members: owner and admin. The e-mail address is shown to the owner only (null for an admin).
--    Order: owner, admin, viewer, then full name (nulls last), then user id.
--
create function public.list_league_members(p_league_id uuid)
returns table (
  user_id uuid,
  role public.league_role,
  full_name text,
  email text,
  joined_at timestamp with time zone
)
language plpgsql
security definer
set search_path = ''
as $$
#variable_conflict use_column
declare
  v_is_owner boolean := public.has_league_role(p_league_id, array['owner']::public.league_role[]);
begin
  if not public.has_league_role(p_league_id, array['owner', 'admin']::public.league_role[]) then
    raise exception 'not_league_admin' using errcode = '42501';
  end if;

  return query
  select m.user_id,
         m.role,
         p.full_name::text,
         case when v_is_owner then u.email::text else null::text end,
         m.created_at
    from public.league_members m
    left join public.profiles p on p.id = m.user_id
    left join auth.users u on u.id = m.user_id
   where m.league_id = p_league_id
   order by case m.role when 'owner' then 1 when 'admin' then 2 else 3 end,
            p.full_name nulls last,
            m.user_id;
end;
$$;
comment on function public.list_league_members(uuid) is 'S122: members of a league with full name, joined_at and e-mail (owner only; null for an admin). Errors: 42501 not_league_admin. Security definer, search_path empty.';

--
-- 7. privileges: no PUBLIC or anon execute; authenticated may call. Every refusal is a 42501 (or P0002, P0001 above).
--
revoke execute on function public.add_league_member_by_email(uuid, text, public.league_role) from public, anon;
revoke execute on function public.change_league_member_role(uuid, uuid, public.league_role) from public, anon;
revoke execute on function public.remove_league_member(uuid, uuid) from public, anon;
revoke execute on function public.leave_league(uuid) from public, anon;
revoke execute on function public.list_league_members(uuid) from public, anon;

grant execute on function public.add_league_member_by_email(uuid, text, public.league_role) to authenticated;
grant execute on function public.change_league_member_role(uuid, uuid, public.league_role) to authenticated;
grant execute on function public.remove_league_member(uuid, uuid) to authenticated;
grant execute on function public.leave_league(uuid) to authenticated;
grant execute on function public.list_league_members(uuid) to authenticated;
