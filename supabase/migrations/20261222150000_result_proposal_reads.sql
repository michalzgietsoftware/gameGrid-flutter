-- migration: 20261222150000_result_proposal_reads.sql
-- purpose: S107 read side of the referee result proposals (S65), spec
--          specification/2026-12-06_1420a-referee-result-approval-ui.md
-- contents:
--   1. get_result_proposal(p_match_id): the pending proposal of a match for the league owner or admin, with the
--      referee's display name (profiles are not readable by the owner, so the name comes from a definer function)
--   2. has_pending_result_proposal(p_match_id): public boolean for the match page ("awaiting confirmation"); true
--      only when the match is visible to the caller (same rule as leagues_select, S56) and a proposal is pending
--   3. pending_result_proposal_match_ids(p_league_id): the matches of a league with a pending proposal, for the
--      Awaiting approval badge; empty (no error) for anyone who is not owner or admin
-- rules:
--   - security definer, search_path = public, execute revoked from public; anon is granted only in (2), on purpose
--   - no proposal score, referee or status is returned to a caller who may not approve the result

--
-- 1. the pending proposal for the approver
--
create function public.get_result_proposal(p_match_id uuid)
returns table (
  home_score smallint,
  away_score smallint,
  set_scores jsonb,
  submitted_at timestamp with time zone,
  referee_name text
)
language plpgsql
stable
security definer
set search_path = public
as $$
declare
  v_league_id uuid;
begin
  if auth.uid() is null then
    raise exception 'not_authenticated' using errcode = '42501';
  end if;

  select m.league_id into v_league_id from public.matches m where m.id = p_match_id;
  if not found or not public.has_league_role(v_league_id, array['owner', 'admin']::public.league_role[]) then
    raise exception 'not_league_admin' using errcode = '42501';
  end if;

  return query
  select p.home_score,
         p.away_score,
         p.set_scores,
         p.submitted_at,
         pr.full_name::text
  from public.match_result_proposals p
  left join public.profiles pr on pr.id = p.submitted_by
  where p.match_id = p_match_id
    and p.status = 'pending';
end;
$$;
comment on function public.get_result_proposal(uuid) is 'S107: the pending result proposal of a match (S65) with the referee display name. Owner and admin only (42501 not_league_admin); no row when nothing is pending. Security definer, search_path public.';

revoke all on function public.get_result_proposal(uuid) from public, anon;
grant execute on function public.get_result_proposal(uuid) to authenticated;

--
-- 2. the public signal: a proposal awaits the decision and the caller may see the match
--
create function public.has_pending_result_proposal(p_match_id uuid)
returns boolean
language sql
stable
security definer
set search_path = public
as $$
  select exists (
    select 1
    from public.matches m
    join public.leagues l on l.id = m.league_id
    join public.match_result_proposals p on p.match_id = m.id
    where m.id = p_match_id
      and p.status = 'pending'
      and (l.is_public = true or public.is_league_member(l.id) or l.user_id = auth.uid())
  );
$$;
comment on function public.has_pending_result_proposal(uuid) is 'S107: true when a result proposal of the match is pending and the caller may see the match (the leagues_select rule). Returns only this boolean: no score, referee or status. Security definer, search_path public.';

revoke all on function public.has_pending_result_proposal(uuid) from public;
grant execute on function public.has_pending_result_proposal(uuid) to anon, authenticated;

--
-- 3. badges of the schedule
--
create function public.pending_result_proposal_match_ids(p_league_id uuid)
returns setof uuid
language plpgsql
stable
security definer
set search_path = public
as $$
begin
  if auth.uid() is null then
    raise exception 'not_authenticated' using errcode = '42501';
  end if;
  if not public.has_league_role(p_league_id, array['owner', 'admin']::public.league_role[]) then
    return;
  end if;

  return query
  select p.match_id
  from public.match_result_proposals p
  join public.matches m on m.id = p.match_id
  where m.league_id = p_league_id
    and p.status = 'pending';
end;
$$;
comment on function public.pending_result_proposal_match_ids(uuid) is 'S107: match ids of a league with a pending result proposal. Owner and admin get the ids; anyone else gets no rows (no error, so the schedule of a viewer still loads). Security definer, search_path public.';

revoke all on function public.pending_result_proposal_match_ids(uuid) from public, anon;
grant execute on function public.pending_result_proposal_match_ids(uuid) to authenticated;
