-- migration: 20261222120000_list_league_match_referees.sql
-- purpose: S64 referee assignments of a league for the schedule and the match page, spec
--          specification/2026-12-06_1415-referee-assignment-ui.md
-- contents:
--   1. RPC list_league_match_referees(p_league_id): one row per match of the league, the active assignment
--      (pending or confirmed) or else the last inactive one
-- rules:
--   - any member of the league (owner, admin or viewer) may call it: viewers see the avatar and the status
--   - the display name is returned to owner and admin only; viewers get null (the UI shows the avatar only)
--   - profiles and match_referees keep their RLS: the function is security definer because a league
--     owner cannot read the profile of a referee and a viewer cannot read match_referees
--   - security definer, search_path public, execute revoked from public and anon, granted to authenticated

create function public.list_league_match_referees(p_league_id uuid)
returns table (
  match_id uuid,
  referee_user_id uuid,
  display_name text,
  avatar_url text,
  status text,
  responded_at timestamp with time zone
)
language plpgsql
stable
security definer
set search_path = public
as $$
declare
  v_manager boolean;
begin
  if auth.uid() is null then
    raise exception 'not_authenticated' using errcode = '42501';
  end if;
  if not public.is_league_member(p_league_id) then
    raise exception 'not_league_member' using errcode = '42501';
  end if;
  v_manager := public.has_league_role(p_league_id, array['owner', 'admin']::public.league_role[]);

  return query
  select distinct on (mr.match_id)
    mr.match_id,
    mr.referee_user_id,
    case when v_manager then p.full_name::text else null::text end,
    p.avatar_url::text,
    mr.status::text,
    mr.responded_at
  from public.match_referees mr
  join public.matches m on m.id = mr.match_id
  left join public.profiles p on p.id = mr.referee_user_id
  where m.league_id = p_league_id
  order by mr.match_id,
           (mr.status in ('pending', 'confirmed')) desc,
           mr.status_changed_at desc;
end;
$$;
comment on function public.list_league_match_referees(uuid) is 'S64: per match of the league, the active referee (pending or confirmed) or else the last inactive one. Any league member; display_name for owner and admin only. Errors: 42501 not_authenticated, not_league_member. Security definer, search_path public.';

revoke execute on function public.list_league_match_referees(uuid) from public, anon;
grant execute on function public.list_league_match_referees(uuid) to authenticated;
