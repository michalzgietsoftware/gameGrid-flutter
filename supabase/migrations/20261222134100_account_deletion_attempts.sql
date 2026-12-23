-- migration: 20261222134100_account_deletion_attempts.sql
-- purpose: S134 rate limit for the delete-account Edge Function. The function calls note_account_deletion_attempt
--          (service role) BEFORE it re-checks the password, so a stolen access token cannot be used to guess the
--          password without limit. The store lives in the database, not in the function, because the Edge runtime
--          runs several isolates and an in-memory counter would not be shared between them.
-- spec: specification/2026-12-17_1000-smyle-account-web-flows.md (S134, account deletion)
-- contents:
--   - account_deletion_attempts: rate-limit store (RLS on, no policy, no privilege for any API role)
--   - note_account_deletion_attempt(p_user uuid) returns boolean
-- rules: 5 attempts per user per 10 minutes. The function prunes that user's rows older than 10 minutes, returns
--   false when 5 rows remain, otherwise inserts one row and returns true. A row goes with its user (cascade), so a
--   deleted account leaves nothing behind.

-- 1. rate-limit store: one row per attempt. Clients get nothing.
create table public.account_deletion_attempts (
  id bigint generated always as identity primary key,
  user_id uuid not null references auth.users (id) on delete cascade,
  attempted_at timestamp with time zone not null default now()
);
comment on table public.account_deletion_attempts is 'S134: one row per delete-account attempt that passes the token check; read by the rate limit (5 per user per 10 minutes). No API role has a privilege; RLS on, no policy.';

create index account_deletion_attempts_user_idx on public.account_deletion_attempts (user_id, attempted_at);

alter table public.account_deletion_attempts enable row level security;
revoke all on table public.account_deletion_attempts from public, anon, authenticated;

-- 2. note_account_deletion_attempt: records the attempt and reports whether it may go on.
create function public.note_account_deletion_attempt(p_user uuid)
returns boolean
language plpgsql
security definer
set search_path = ''
as $$
declare
  c_rate_limit constant int := 5;
  c_window constant interval := interval '10 minutes';
  v_recent int;
begin
  if p_user is null then
    raise exception 'invalid_user_input' using errcode = '22023';
  end if;

  -- serialise the attempts of one user (count and insert), so two parallel calls cannot both pass at 4 rows
  perform pg_advisory_xact_lock(hashtextextended(p_user::text, 0));

  delete from public.account_deletion_attempts a
   where a.user_id = p_user and a.attempted_at < now() - c_window;
  select count(*) into v_recent
    from public.account_deletion_attempts a
   where a.user_id = p_user and a.attempted_at >= now() - c_window;
  if v_recent >= c_rate_limit then
    return false;
  end if;

  insert into public.account_deletion_attempts (user_id) values (p_user);
  return true;
end;
$$;

comment on function public.note_account_deletion_attempt(uuid) is 'S134: rate limit of delete-account (5 per user per 10 minutes). Returns false when the limit is reached; the caller refuses with 429 and checks no password.';

revoke all on function public.note_account_deletion_attempt(uuid) from public, anon, authenticated;
grant execute on function public.note_account_deletion_attempt(uuid) to service_role;
