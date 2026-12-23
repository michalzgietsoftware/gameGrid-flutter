-- migration: 20261222180000_peek_staff_link.sql
-- purpose: S109 iteration 2. peek_staff_link(token) lets the signed-in invitee read the team name of a staff link
--          before accepting, so the declaration can say "I am the statistician of {team}" (S108 and S109 statement).
--          Read-only: it never claims, never consumes the token and never links the entry.
-- spec: specification/2026-12-09_1415-statistician-link-ui.md (S109), S108 claim_staff_link
-- contents:
--   1. peek_staff_link(p_token text) -> jsonb: {"team_name": ...} for a valid token, or {"error": ...}
-- rules:
--   - security definer, set search_path = '' (every name schema-qualified), like the S108 functions
--   - execute revoked from public and anon, granted to authenticated only
--   - the same rate limit and attempts table as claim_staff_link (team_staff_link_attempts): five failed
--     attempts by one user in ten minutes give rate_limited; a failed peek is recorded, so a peek and a claim
--     share one bucket and cannot be used to probe tokens faster than claims
--   - refusals are returned as {"error": "invalid_or_expired_claim"} or {"error": "rate_limited"} (S86 pattern),
--     the same keys as claim_staff_link; no personal data is returned (team name only)
--   - an invalid token, an expired, used or revoked token, or an entry without the statistician role is the
--     same answer, so a peek reveals nothing more than the claim does
-- rollback: drop function public.peek_staff_link(text);

create function public.peek_staff_link(p_token text)
returns jsonb
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_uid uuid := auth.uid();
  v_link public.team_staff_links%rowtype;
  v_person public.team_people%rowtype;
  v_hash bytea;
  v_valid boolean;
  v_failures integer;
  v_team_name text;
begin
  if v_uid is null then
    raise exception 'not_authenticated' using errcode = '42501';
  end if;

  -- same cleanup and bucket as claim_staff_link
  delete from public.team_staff_link_attempts a where a.attempted_at < now() - interval '1 hour';

  select count(*) into v_failures
  from public.team_staff_link_attempts a
  where a.user_id = v_uid and a.attempted_at > now() - interval '10 minutes';
  if v_failures >= 5 then
    return jsonb_build_object('error', 'rate_limited');
  end if;

  v_hash := extensions.digest(convert_to(coalesce(p_token, ''), 'UTF8'), 'sha256');

  select * into v_link
  from public.team_staff_links l
  where l.token_hash = v_hash;
  v_valid := found
    and v_link.claimed_at is null
    and v_link.revoked_at is null
    and v_link.expires_at > now();

  if v_valid then
    select * into v_person
    from public.team_people p
    where p.id = v_link.person_id;
    v_valid := found and 'statistician' = any (v_person.roles);
  end if;

  if not v_valid then
    insert into public.team_staff_link_attempts (user_id) values (v_uid);
    return jsonb_build_object('error', 'invalid_or_expired_claim');
  end if;

  select tp.name into v_team_name
  from public.team_profiles tp
  where tp.id = v_person.team_profile_id;

  return jsonb_build_object('team_name', v_team_name);
end;
$$;

comment on function public.peek_staff_link(text) is 'S109: read-only preview of a staff link for the signed-in invitee: returns {"team_name": ...} for a valid token, or {"error": "invalid_or_expired_claim"} (also a failed attempt, recorded) or {"error": "rate_limited"} (five failed attempts in ten minutes, shared with claim_staff_link). Never claims, never links. Security definer, search_path empty.';

revoke all on function public.peek_staff_link(text) from public, anon;
grant execute on function public.peek_staff_link(text) to authenticated;
