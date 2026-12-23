-- migration: 20261222200000_my_statistics_grants.sql
-- purpose: S112 statistics access list UI. Two read RPCs for the screens: the grants the signed-in user holds
--          (profile "Statistics I can read") and the matches of a team's linked leagues (the one-match scope
--          of the grant dialog and the match labels of the list).
-- spec: specification/2026-12-09_1430-statistics-access-grants-ui.md (S112)
-- contents:
--   1. my_statistics_grants(): the caller's own grants (no e-mails, no other user's data)
--   2. list_team_statistics_matches(team profile): the matches of the entries linked to the profile, for the
--      managers and statisticians of the team
-- rules:
--   - security definer, set search_path = '' (fully qualified names, as S110)
--   - execute revoked from public and anon, granted to authenticated
--   - refusals: not_authenticated and not_allowed (42501)
-- rollback: drop function public.my_statistics_grants(), public.list_team_statistics_matches(uuid).

-- 1. the caller's own grants (the grantee reads them; the team and the match labels come with them)
create function public.my_statistics_grants()
returns table (
  grant_id uuid,
  team_profile_id uuid,
  team_name text,
  match_id uuid,
  match_label text,
  granted_at timestamptz
)
language plpgsql
stable
security definer
set search_path = ''
as $$
declare
  v_uid uuid := auth.uid();
begin
  if v_uid is null then
    raise exception 'not_authenticated' using errcode = '42501';
  end if;

  return query
    select g.id,
           tp.id,
           tp.name::text,
           g.match_id,
           case
             when m.id is null then null::text
             else (ht.name || ' - ' || aw.name)::text
           end,
           g.granted_at
    from public.team_statistics_grants g
    join public.team_profiles tp on tp.id = g.team_profile_id
    left join public.matches m on m.id = g.match_id
    left join public.teams ht on ht.id = m.home_team_id
    left join public.teams aw on aw.id = m.away_team_id
    where g.user_id = v_uid
    order by g.granted_at, g.id;
end;
$$;
comment on function public.my_statistics_grants() is 'S112: the grants of the signed-in user: grant id, team profile id and name, match id and label ("home - away") or null for every match, and the grant time. No e-mails. Raises not_authenticated (42501) for anon. Security definer, search_path empty.';

-- 2. the matches of the league entries linked to a team profile (every status), for the managers and the
--    statisticians of that team (read-only for a plain manager; the grant dialog offers them)
create function public.list_team_statistics_matches(p_team_profile_id uuid)
returns table (
  match_id uuid,
  league_name text,
  match_label text,
  scheduled_at timestamptz,
  status text
)
language plpgsql
stable
security definer
set search_path = ''
as $$
declare
  v_uid uuid := auth.uid();
begin
  if v_uid is null then
    raise exception 'not_authenticated' using errcode = '42501';
  end if;
  if not (
    public.is_team_statistician(p_team_profile_id, v_uid)
    or exists (
      select 1 from public.team_managers tm
      where tm.team_profile_id = p_team_profile_id and tm.user_id = v_uid
    )
  ) then
    raise exception 'not_allowed' using errcode = '42501';
  end if;

  return query
    select m.id,
           l.name::text,
           (ht.name || ' - ' || aw.name)::text,
           m.scheduled_at,
           m.status::text
    from public.matches m
    join public.leagues l on l.id = m.league_id
    join public.teams ht on ht.id = m.home_team_id
    join public.teams aw on aw.id = m.away_team_id
    where exists (
      select 1
      from public.teams t
      where t.team_profile_id = p_team_profile_id
        and (t.id = m.home_team_id or t.id = m.away_team_id)
    )
    order by m.scheduled_at, m.id;
end;
$$;
comment on function public.list_team_statistics_matches(uuid) is 'S112: the matches (every status) of the league entries linked to the team profile: match id, league name, "home - away" label, schedule and status. Callers: a manager or statistician of the profile (42501 not_allowed otherwise). Security definer, search_path empty.';

revoke all on function public.my_statistics_grants() from public, anon;
revoke all on function public.list_team_statistics_matches(uuid) from public, anon;
grant execute on function public.my_statistics_grants() to authenticated;
grant execute on function public.list_team_statistics_matches(uuid) to authenticated;
