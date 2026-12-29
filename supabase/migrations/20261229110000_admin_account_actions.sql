-- migration: 20261229110000_admin_account_actions.sql
-- purpose: S144 admin account actions (decision 0024). A platform admin changes the full name of an account (RPC);
--          the reset link and the e-mail change run in the Edge Function admin-account, which needs a log writer for
--          the service role and a small rate counter.
-- spec: specification/2026-12-29_1010-admin-account-actions.md
-- contents:
--   1. admin_log gains an actor parameter and execute for service_role (the Edge Function has no auth.uid())
--   2. admin_update_full_name(uuid, text): the name change, logged
--   3. admin_action_attempts and note_admin_action_attempt(uuid): 10 actions per admin per minute
--   4. admin_end_user_sessions(uuid): ends every session of a user (the global sign-out after an e-mail change)
-- rules:
--   - every security definer function: search_path = '' and fully qualified names
--   - auth refusals raise 42501 (not_admin), a missing account P0002 (no_user), name refusals P0001
-- rollback: drop function public.admin_end_user_sessions(uuid), public.note_admin_action_attempt(uuid), public.admin_update_full_name(uuid, text);
--           drop table public.admin_action_attempts; drop function public.admin_log(text, uuid, jsonb, uuid) and
--           recreate admin_log(text, uuid, jsonb) from 20261229100100_admin_panel.sql section 3.

--
-- 1. admin_log: the actor is auth.uid() unless the caller passes one (the service role has no auth.uid())
--
drop function public.admin_log(text, uuid, jsonb);

create function public.admin_log(p_action text, p_target uuid, p_details jsonb, p_actor uuid default null)
returns void
language sql
security definer
set search_path = ''
as $$
  insert into public.admin_audit_log (actor_id, action, target_user_id, details)
  values (coalesce(p_actor, auth.uid()), p_action, p_target, coalesce(p_details, '{}'::jsonb));
$$;
comment on function public.admin_log(text, uuid, jsonb, uuid) is 'S143, S144: appends a row to admin_audit_log. The actor is p_actor, or auth.uid() when it is null. Called by the admin SQL functions and, with p_actor, by the Edge Function admin-account (service role only). Security definer, search_path empty.';

revoke execute on function public.admin_log(text, uuid, jsonb, uuid) from public, anon, authenticated;
grant execute on function public.admin_log(text, uuid, jsonb, uuid) to service_role;

--
-- 2. the name change
--
create function public.admin_update_full_name(p_user_id uuid, p_full_name text)
returns void
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_name text := btrim(coalesce(p_full_name, ''));
  v_old text;
begin
  if not public.is_platform_admin() then
    raise exception 'not_admin' using errcode = '42501';
  end if;
  if p_user_id is null then
    raise exception 'invalid_argument' using errcode = '22023';
  end if;
  if not exists (select 1 from auth.users u where u.id = p_user_id) then
    raise exception 'no_user' using errcode = 'P0002';
  end if;
  if v_name = '' then
    raise exception 'full_name_required';
  end if;
  if char_length(v_name) > 100 then
    raise exception 'full_name_too_long';
  end if;

  select p.full_name into v_old from public.profiles p where p.id = p_user_id for update;
  if not found then
    raise exception 'no_user' using errcode = 'P0002';
  end if;

  update public.profiles
     set full_name = v_name, updated_at = now(), updated_by = auth.uid()
   where id = p_user_id;

  perform public.admin_log(
    'full_name_changed',
    p_user_id,
    jsonb_build_object('from', v_old, 'to', v_name)
  );
end;
$$;
comment on function public.admin_update_full_name(uuid, text) is 'S144 (decision 0024): platform admins only (not_admin, 42501). Sets profiles.full_name of the user (trimmed, 1 to 100 characters: full_name_required, full_name_too_long, P0001; a missing account is no_user, P0002) and logs full_name_changed with the old and the new name. Security definer, search_path empty.';

revoke execute on function public.admin_update_full_name(uuid, text) from public, anon;
grant execute on function public.admin_update_full_name(uuid, text) to authenticated;

--
-- 3. the rate counter of admin-account (same shape as note_account_deletion_attempt, S134)
--
create table public.admin_action_attempts (
  id bigint generated always as identity primary key,
  user_id uuid not null references auth.users (id) on delete cascade,
  attempted_at timestamp with time zone not null default now()
);
comment on table public.admin_action_attempts is 'S144: one row per admin-account action of a verified platform admin; read by the rate limit (10 per admin per minute). No API role has a privilege; RLS on, no policy.';

create index admin_action_attempts_user_idx on public.admin_action_attempts (user_id, attempted_at);

alter table public.admin_action_attempts enable row level security;
revoke all on table public.admin_action_attempts from public, anon, authenticated;

create function public.note_admin_action_attempt(p_user uuid)
returns boolean
language plpgsql
security definer
set search_path = ''
as $$
declare
  c_rate_limit constant int := 10;
  c_window constant interval := interval '1 minute';
  v_recent int;
begin
  if p_user is null then
    raise exception 'invalid_user_input' using errcode = '22023';
  end if;

  -- serialise the attempts of one admin (count and insert)
  perform pg_advisory_xact_lock(hashtextextended(p_user::text, 0));

  delete from public.admin_action_attempts a
   where a.user_id = p_user and a.attempted_at < now() - c_window;
  select count(*) into v_recent
    from public.admin_action_attempts a
   where a.user_id = p_user and a.attempted_at >= now() - c_window;
  if v_recent >= c_rate_limit then
    return false;
  end if;

  insert into public.admin_action_attempts (user_id) values (p_user);
  return true;
end;
$$;
comment on function public.note_admin_action_attempt(uuid) is 'S144: rate limit of admin-account (10 per admin per minute). Returns false when the limit is reached; the caller refuses with 429.';

revoke all on function public.note_admin_action_attempt(uuid) from public, anon, authenticated;
grant execute on function public.note_admin_action_attempt(uuid) to service_role;

--
-- 4. the global sign-out after an e-mail change. The Auth API signs out by the user's own access token, which the
--    function does not hold; deleting the sessions (their refresh tokens cascade) ends them the same way.
--
create function public.admin_end_user_sessions(p_user uuid)
returns void
language sql
security definer
set search_path = ''
as $$
  delete from auth.sessions s where s.user_id = p_user;
$$;
comment on function public.admin_end_user_sessions(uuid) is 'S144: deletes every auth session of the user (refresh tokens follow by cascade), so the next sign-in uses the new e-mail. Called by admin-account after the e-mail change; service role only.';

revoke all on function public.admin_end_user_sessions(uuid) from public, anon, authenticated;
grant execute on function public.admin_end_user_sessions(uuid) to service_role;
