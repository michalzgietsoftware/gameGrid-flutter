-- migration: 20261222110000_league_favourite_referees.sql
-- purpose: S105 favourite referees per league and the referee search, spec
--          specification/2026-12-06_1410a-favourite-referees-and-picker.md
-- contents:
--   1. table league_favourite_referees (league_id, referee_user_id, added_by, added_at), RLS and grants
--   2. guard_favourite_referee trigger: only a user with the referee role (S63) can be added (P0001 not_a_referee)
--   3. RPC search_referees(p_league_id, p_query): favourites first, then referees by name prefix or exact e-mail
-- rules:
--   - owner and admin of the league only (has_league_role); viewers and strangers read and change nothing
--   - the e-mail is read from auth.users inside the function and never returned
--   - every security definer function: search_path = public, execute revoked from public and anon, granted to
--     authenticated only
--   - no TRUNCATE, REFERENCES or TRIGGER for the API roles (S120)

--
-- 1. table, RLS and grants
--
create table public.league_favourite_referees (
  league_id        uuid not null references public.leagues(id) on delete cascade,
  referee_user_id  uuid not null references auth.users(id) on delete cascade,
  added_by         uuid references auth.users(id) on delete set null,
  added_at         timestamp with time zone not null default now(),
  primary key (league_id, referee_user_id)
);
comment on table public.league_favourite_referees is 'S105: referees an owner or admin of the league keeps at the top of the picker. A row whose user lost the referee role stays but is hidden by search_referees.';

create index league_favourite_referees_referee_idx on public.league_favourite_referees (referee_user_id);

alter table public.league_favourite_referees enable row level security;

create policy league_favourite_referees_select on public.league_favourite_referees for select to authenticated
  using (public.has_league_role(league_id, array['owner', 'admin']::public.league_role[]));

create policy league_favourite_referees_insert on public.league_favourite_referees for insert to authenticated
  with check (
    added_by = auth.uid()
    and public.has_league_role(league_id, array['owner', 'admin']::public.league_role[])
  );

create policy league_favourite_referees_delete on public.league_favourite_referees for delete to authenticated
  using (public.has_league_role(league_id, array['owner', 'admin']::public.league_role[]));

revoke all on public.league_favourite_referees from anon, authenticated;
grant select, insert, delete on public.league_favourite_referees to authenticated;

--
-- 2. only a referee can be a favourite (the role is a self-declaration, S63; the check runs as the owner
--    because user_capabilities is readable by the user only)
--
create function public.guard_favourite_referee()
returns trigger
language plpgsql
security definer
set search_path = public
as $$
begin
  if not public.has_capability(new.referee_user_id, 'referee') then
    raise exception 'not_a_referee' using errcode = 'P0001';
  end if;
  return new;
end;
$$;
comment on function public.guard_favourite_referee() is 'S105: BEFORE INSERT on league_favourite_referees. Refuses a user without the referee role (P0001 not_a_referee). Security definer, search_path public.';

revoke execute on function public.guard_favourite_referee() from public, anon, authenticated;

create trigger league_favourite_referees_guard
  before insert on public.league_favourite_referees
  for each row execute function public.guard_favourite_referee();

--
-- 3. search_referees: favourites (role still held) first, then referees by name prefix (3+ characters) or by
--    exact e-mail. Owner or admin of the league only. At most 20 rows; no e-mail in the result.
--
create function public.search_referees(p_league_id uuid, p_query text default '')
returns table (user_id uuid, display_name text, avatar_url text, is_favourite boolean)
language plpgsql
stable
security definer
set search_path = public
as $$
#variable_conflict use_column
declare
  v_query text := btrim(coalesce(p_query, ''));
  v_pattern text;
begin
  if auth.uid() is null then
    raise exception 'not_authenticated' using errcode = '42501';
  end if;
  if not public.has_league_role(p_league_id, array['owner', 'admin']::public.league_role[]) then
    raise exception 'not_league_admin' using errcode = '42501';
  end if;

  -- LIKE wildcards in the typed text match only themselves
  v_pattern := replace(replace(replace(v_query, '\', '\\'), '%', '\%'), '_', '\_') || '%';

  return query
  with referees as (
    select uc.user_id as uid
    from public.user_capabilities uc
    where uc.capability = 'referee'
  ),
  favourites as (
    select f.referee_user_id as uid
    from public.league_favourite_referees f
    join referees r on r.uid = f.referee_user_id
    where f.league_id = p_league_id
  ),
  matches as (
    select r.uid
    from referees r
    join public.profiles p on p.id = r.uid
    join auth.users au on au.id = r.uid
    where v_query <> ''
      and (
        (char_length(v_query) >= 3 and p.full_name ilike v_pattern)
        or lower(au.email) = lower(v_query)
      )
  ),
  candidates as (
    select fv.uid from favourites fv
    union
    select mt.uid from matches mt
  )
  select
    c.uid,
    p.full_name,
    p.avatar_url,
    exists (select 1 from favourites fv where fv.uid = c.uid)
  from candidates c
  join public.profiles p on p.id = c.uid
  order by
    exists (select 1 from favourites fv where fv.uid = c.uid) desc,
    p.full_name asc nulls last,
    c.uid
  limit 20;
end;
$$;
comment on function public.search_referees(uuid, text) is 'S105: owner or admin of the league (42501 not_league_admin). Returns the favourites (referee role still held) first, then referees whose full name starts with the trimmed query (3+ characters, ilike, wildcards escaped) or whose e-mail equals it exactly. Empty query: favourites only. Max 20, name order. Columns user_id, display_name, avatar_url, is_favourite; e-mail never returned. Security definer, search_path public.';

revoke execute on function public.search_referees(uuid, text) from public, anon;
grant execute on function public.search_referees(uuid, text) to authenticated;
