# Supabase RLS and planned RBAC

## Principles

- RLS is enabled on every table; no table is readable or writable without an explicit policy.
- The client is untrusted. Policies decide, the UI only reflects.
- Public match pages read through narrow public policies or views exposing only public columns.
- Never edit applied migrations; changes arrive as new timestamped migrations with pgTAP tests.

## Current state

The legacy schema scopes data by league owner (see `supabase/migrations/`, especially the RLS setup and `fix_public_rls_policies` migrations).

## Planned model: `league_members`

```
league_members(
  league_id  uuid references leagues(id) on delete cascade,
  user_id    uuid references auth.users(id) on delete cascade,
  role       text check (role in ('owner','team_manager','referee','viewer')),
  team_id    uuid null,            -- set for team_manager
  created_at timestamptz default now(),
  primary key (league_id, user_id)
)
```

Roles:

| Role | Can |
|---|---|
| owner | everything in the league: settings, members, teams, schedule, results, delete |
| team_manager | edit own team (roster, name); read league; propose results for own matches |
| referee | enter / confirm results for assigned matches; read league |
| viewer | read league (private leagues); public data is readable by anyone |

## Helper idea

```sql
create function public.has_league_role(p_league uuid, p_roles text[])
returns boolean language sql stable security definer set search_path = public as $$
  select exists (
    select 1 from league_members
    where league_id = p_league and user_id = auth.uid() and role = any (p_roles)
  );
$$;
```

Policies then read `using (has_league_role(league_id, array['owner','referee']))`. A trigger inserts the creator as `owner`. Existing owner-based policies are migrated in a dedicated migration with a data backfill.

## Tests

pgTAP in `supabase/tests/`: for each table and operation test anon, authenticated non-member, and each role (allowed and denied). `supabase test db` runs in CI.

## Referee integration (planned)

Referee app writes results as a `referee` member through a narrow RPC (not direct table writes); design in a future spec.
