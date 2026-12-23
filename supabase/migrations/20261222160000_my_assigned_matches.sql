-- migration: 20261222160000_my_assigned_matches.sql
-- purpose: S75 my_assigned_matches(): the list the VolleyRef referee app reads after sign-in, spec
--          specification/2026-12-06_1422-my-assigned-matches-rpc.md
-- contents:
--   1. my_assigned_matches(): the caller's pending and confirmed assignments of matches that are not FINISHED,
--      with the match, the league id and name, both team names, scheduled_at, the match status and referee_status
-- rules:
--   - security definer, not security invoker (see the S75 backtrack): leagues_select admits a private league only to
--     its members, and teams and matches are read through leagues, so an assigned referee who is not a member would
--     lose the row in an invoker join. The filter on referee_user_id = auth.uid() is the only access rule here.
--   - search_path public (as the S63, S106 and S107 RPCs); no auth.uid() raises not_authenticated (42501)
--   - execute revoked from public and anon, granted to authenticated only
--   - declined, expired and revoked rows are left out, so the app offers confirm and decline only for pending and
--     confirmed rows (respond_match_referee)

create function public.my_assigned_matches()
returns table (
  match_id uuid,
  league_id uuid,
  league_name text,
  home_team text,
  away_team text,
  scheduled_at timestamp with time zone,
  status text,
  referee_status text
)
language plpgsql
stable
security definer
set search_path = public
as $$
begin
  if auth.uid() is null then
    raise exception 'not_authenticated' using errcode = '42501';
  end if;

  return query
  select m.id,
         l.id,
         l.name::text,
         h.name::text,
         a.name::text,
         m.scheduled_at,
         m.status::text,
         mr.status::text
    from public.match_referees mr
    join public.matches m on m.id = mr.match_id
    join public.leagues l on l.id = m.league_id
    join public.teams h on h.id = m.home_team_id
    join public.teams a on a.id = m.away_team_id
   where mr.referee_user_id = auth.uid()
     and mr.status in ('pending', 'confirmed')
     and m.status <> 'FINISHED'
   order by m.scheduled_at, m.id;
end;
$$;
comment on function public.my_assigned_matches() is 'S75: the caller''s pending and confirmed assignments of matches that are not FINISHED, with the league id and name, both team names, scheduled_at, match status and referee_status (private leagues included). Errors: 42501 not_authenticated. Security definer, search_path public; a referee who is not a league member cannot read the league through RLS, so the function reads it as the owner.';

revoke all on function public.my_assigned_matches() from public, anon;
grant execute on function public.my_assigned_matches() to authenticated;
