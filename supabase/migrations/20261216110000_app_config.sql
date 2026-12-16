-- migration: 20261216110000_app_config.sql
-- purpose: S91. Remote config values: one table of tunable integers that the operator edits in the Supabase
--          dashboard (no client writes), a SQL helper that triggers use for server-side limits, and the seed rows.
-- spec: specification/2026-12-09_1305-app-config-remote-values.md (S91)
-- contents:
--   1. table app_config (key, value jsonb, client_visible, description, updated_at), RLS, grants (select only)
--   2. trigger keeping updated_at current on update
--   3. app_config_int(key, default): integer value or the default (missing, non-integer, negative, out of range)
--   4. seed rows (on conflict do nothing)
-- rules:
--   - client_visible rows are readable by anon and authenticated; hidden rows only by the helper (security definer)
--   - no write policy and no write grant for API roles; S120: no TRUNCATE, REFERENCES or TRIGGER for them
-- rollback: drop function app_config_int(text, int); drop trigger trigger_app_config_updated_at; drop table app_config

--
-- 1. table and RLS
--
create table public.app_config (
  key text primary key,
  value jsonb not null,
  client_visible boolean not null default false,
  description text not null default '',
  updated_at timestamptz not null default now()
);
comment on table public.app_config is 'S91: tunable values edited by the operator in the dashboard (no client writes). Rows with client_visible are readable by anon and authenticated; the others only through app_config_int.';

alter table public.app_config enable row level security;

create policy app_config_select_visible on public.app_config
  for select
  to anon, authenticated
  using (client_visible);

-- default privileges of postgres would grant arwdm to the API roles; keep SELECT only (S120)
revoke all on public.app_config from anon, authenticated;
grant select on public.app_config to anon, authenticated;

--
-- 2. updated_at on update (the table has no other trigger; the dashboard edits run as postgres)
--
create function public.app_config_set_updated_at()
returns trigger
language plpgsql
set search_path = ''
as $$
begin
  new.updated_at := now();
  return new;
end;
$$;
comment on function public.app_config_set_updated_at() is 'S91: BEFORE UPDATE on app_config, sets updated_at to now().';

revoke execute on function public.app_config_set_updated_at() from public, anon, authenticated;

create trigger trigger_app_config_updated_at
  before update on public.app_config
  for each row execute function public.app_config_set_updated_at();

--
-- 3. integer helper for triggers and RPCs
--
-- security definer: it reads hidden rows too, so it is executable by service_role only. A security definer trigger
-- runs as its owner and the EXECUTE check is against that owner, so the API roles do not need EXECUTE for a
-- trigger that calls this helper. Granting it to anon or authenticated would let any caller read a hidden value
-- through rpc('app_config_int', ...). A missing key, a jsonb value that is not a number, a number that is not an integer, a negative number or one
-- outside the int range gives the default.
create function public.app_config_int(p_key text, p_default int)
returns int
language plpgsql
stable
security definer
set search_path = ''
as $$
declare
  v jsonb;
  n numeric;
begin
  select c.value into v from public.app_config c where c.key = p_key;
  if v is null or jsonb_typeof(v) <> 'number' then
    return p_default;
  end if;
  n := (v #>> '{}')::numeric;
  if n <> trunc(n) or n < 0 or n > 2147483647 then
    return p_default;
  end if;
  return n::int;
end;
$$;
comment on function public.app_config_int(text, int) is 'S91: integer value of an app_config key, or p_default when the key is missing, the value is not a JSON integer, negative or out of the int range. Security definer (reads hidden rows), search_path empty. Executable by service_role only, so API roles cannot read hidden keys through it. Security definer callers run as their owner and need no EXECUTE for it.';

revoke execute on function public.app_config_int(text, int) from public, anon, authenticated;
grant execute on function public.app_config_int(text, int) to service_role;

--
-- 4. seed rows (the operator changes the values in the dashboard; the migration never overwrites them)
--
insert into public.app_config (key, value, client_visible, description) values
  ('max_teams_per_manager', '3'::jsonb, true, 'Maximum number of teams one user may manage (S92, decision D3).'),
  ('minor_age_threshold', '15'::jsonb, true, 'Age below which a player counts as a minor (S93, decision D5).'),
  ('email_max_per_minute', '30'::jsonb, false, 'Maximum app e-mails sent per minute by the email worker (S104).')
on conflict (key) do nothing;
