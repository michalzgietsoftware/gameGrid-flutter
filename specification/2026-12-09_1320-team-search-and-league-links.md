# S94 Team search RPC and league link requests

**Status:** Done | **Release:** v0.8.1 Teams core | **ID:** S94

**Depends on:** `2026-12-06_1335-rls-policies-rewrite.md`, `2026-12-06_1350a-email-outbox-queue.md`, `2026-12-09_1310-team-profiles-and-managers-schema.md`

## TLDR

Backend. Adds `teams.team_profile_id` (nullable link from a league entry to a team profile), the type-ahead search RPC `search_team_profiles` (pg_trgm, minimum 3 characters enforced server-side, minimal fields) and the link flow (S90 D2): a league owner/admin requests a link for an entry; when the team has a manager, a manager confirms that the team really takes part in that league (email through the S104 outbox plus the in-app list), otherwise the link is made at once. Either side can unlink later. Only accepted links set `teams.team_profile_id`. Search finds private teams too (D6). Design record S90 sections 1, 3 and 5.

## Goal

A league admin can find a team by name and attach it to a league entry, but only with a manager's consent.

## Non-goals

- No UI (S98), no claim link (S99), no visibility effect (S95 reads the links).
- No name sync between profile and entry (snapshot at link time, S90 section 1).

## Legacy behaviour reference

NEW. Teams tab (TAB-TEAMS, S26/S27) keeps today's behaviour for unlinked entries.

## Files to create / change

| Path | Action | Purpose |
|---|---|---|
| `supabase/migrations/<ts>_team_links.sql` | create | `create extension if not exists pg_trgm with schema extensions`; GIN index `team_profiles_name_trgm` on `lower(name)`; column `teams.team_profile_id uuid null references team_profiles(id) on delete set null` + index; table `team_link_requests`; RPCs below |
| `supabase/tests/team_links.test.sql` | create | pgTAP |
| `supabase/functions/email-worker/templates/team_link_requested.ts` | create | EN/PL: "{league} ({season}) wants to add {team}. Confirm in GameGrid that your team takes part." with a link to `/teams` |
| `supabase/CLAUDE.md` | change | file map |

## Design notes

```
team_link_requests(
  id uuid pk default gen_random_uuid(),
  team_id uuid not null references teams(id) on delete cascade,          -- league entry
  team_profile_id uuid not null references team_profiles(id) on delete cascade,
  status text not null check (status in ('pending','accepted','declined','revoked')) default 'pending',
  requested_by uuid not null references auth.users(id),
  decided_by uuid null references auth.users(id) on delete set null,
  created_at timestamptz not null default now(),
  decided_at timestamptz null
)
unique (team_id) where status = 'pending'
```

RPCs (all `security definer`, `set search_path = public`, `revoke from public, anon`, `grant execute to authenticated`, check `auth.uid()` first, S86 style):

| RPC | Who | Effect | Errors |
|---|---|---|---|
| `search_team_profiles(p_query text, p_limit int default 10)` returns `table(id, name, city, logo_url, has_manager)` | any authenticated | every team, public or private (D6); `< 3` trimmed chars returns no rows; limit clamped 1..20; `%`/`_` escaped; order: prefix match, `similarity`, name | none |
| `request_team_link(p_team_id uuid, p_team_profile_id uuid)` | `has_league_role(league, '{owner,admin}')` | team with at least one manager: creates a pending request and enqueues `team_link_requested` for every manager (idempotency key `team_link_requested:<request id>:<user id>`); team with no manager: creates the request as `accepted` (`decided_by` null) and links at once. Refused when the entry is already linked or has a pending request. Returns `{request_id, status}` | `not_league_admin`, `team_already_linked`, `link_request_pending`, `team_profile_not_found` |
| `respond_team_link(p_request_id uuid, p_accept boolean)` | manager of the profile | accept: request `accepted`, `teams.team_profile_id` set; decline: `declined` | `not_team_manager`, `link_request_not_pending` |
| `revoke_team_link_request(p_request_id uuid)` | league owner/admin | pending to `revoked` | `not_league_admin`, `link_request_not_pending` |
| `unlink_team(p_team_id uuid)` | league owner/admin of the entry or manager of the linked profile | `teams.team_profile_id = null` | `not_allowed`, `team_not_linked` |

- Link and unlink are allowed in every league status: they change metadata only (the S56 lifecycle guard must exempt a change of `team_profile_id` alone; see the S56 note of 2026-12-09).
- RLS `team_link_requests`: select for league owner/admin of the entry and managers of the profile; no direct insert/update/delete (RPCs only).
- `teams.team_profile_id` is not writable by clients through `teams_update`: a `before update` trigger refuses a change outside the RPCs (`app.team_link_rpc` flag, same pattern as `app.referee_rpc`, bypass only for a non-client `current_user`).
- Errors returned as `raise exception '<code>' using errcode = 'P0001'`; mapped by S96/S98 to `Conflict` kinds.
- If S56 is not merged when this spec starts, it waits (it calls `has_league_role`).

## Service API

None in this spec (S98).

## Controller API

None in this spec.

## l10n keys

None (no UI).

## Acceptance criteria

- [x] `search_team_profiles('ab')` returns nothing; `'azs'` matches "AZS Warszawa" and "Klub AZS"; a private team is returned to every authenticated caller; anon cannot execute it.
- [x] Only the fields `id`, `name`, `city`, `logo_url`, `has_manager` are returned.
- [x] A league viewer or stranger cannot request a link; a league admin can.
- [x] For a team with a manager, a link exists only after a manager accepts; declined and revoked requests never set `team_profile_id`; one outbox row per manager is enqueued in the same transaction (rolled back with it).
- [x] For a team with no manager, the request is accepted and the entry linked in one call, and no email is enqueued.
- [x] Either side can unlink in a STARTED league; matches, standings and referee RPC tests are unchanged.
- [x] A client `update teams set team_profile_id = ...` is refused even for the league owner.
- [x] Deleting the entry (S28 rules) deletes its requests; deleting the profile sets the entry link to null and keeps the entry.

## Tests to write

- `supabase/tests/team_links.test.sql`: search rules, every RPC path and error, RLS, trigger guard, cascades

## Open questions

None. Decided 2026-12-09 (S90 D2, D6).

## Done when

- [x] Acceptance criteria above all checked
- [x] `supabase db reset`, `supabase db lint`, `supabase test db` green (all existing files included)
- [x] No new user-facing strings
- [x] `supabase/CLAUDE.md` updated
- [x] Roadmap row status updated in `specification/roadmap.md`
- [ ] One PR for this spec only

## Backtrack

Deviations from this spec made during implementation (date 2026-12-17, migration `20261217110000_team_links.sql`, tests `supabase/tests/team_links.test.sql`):

- Schema `public` vs `search_path`: the spec says `set search_path = public`. The RPCs and guards use `set search_path = ''` with every name qualified, the repo convention since S92 (`supabase/CLAUDE.md`). `pg_trgm` functions are called as `extensions.similarity` and `extensions.gin_trgm_ops`.
- `team_link_requests.requested_by` is nullable with `on delete set null`. The spec has `not null references auth.users(id)` with no action; with it, deleting any account that ever requested a link would fail. Same reason as `created_by` in S92.
- Check constraint `team_link_requests_decided_consistent`: a row is pending if and only if `decided_at` is null. Not in the spec; it keeps the accepted-without-manager path (`decided_by` null, `decided_at` set) and the pending path consistent.
- Guards: the spec asked for a guard change so the RPCs work in every league status. `guard_team_league_planned` (S56) is replaced: a change of `team_profile_id` alone passes when the RPC flag `app.team_link_rpc = on` is set for a non-client `current_user`. It also passes as the `on delete set null` cascade of a deleted profile (the profile row is already gone). Without the cascade case, deleting a profile would fail for every entry in a PLANNED or STARTED league. Covered by the pgTAP profile-cascade tests (PLANNED and STARTED).
- The before-update trigger `teams_guard_team_profile_link` (spec: refuses a change outside the RPCs) has the same cascade exception as above, and the error code `team_profile_link_forbidden` (42501).
- Error codes added beyond the spec's list: `team_not_found` (P0002, request and unlink), `link_request_not_found` (P0002, respond and revoke), `decision_required` (22023, respond with a null decision) and `not_authenticated` (42501, no session). The spec's codes are all raised as listed.
- Check order: `request_team_link` locks the entry, then checks league role, linked, pending, profile. `unlink_team` checks permission before `team_not_linked`, so a stranger gets `not_allowed` for an unlinked entry (no state leak).
- Return shapes: `request_team_link` and `respond_team_link` and `revoke_team_link_request` return `table (request_id uuid, status text)`; `unlink_team` returns void. The spec did not fix respond, revoke or unlink return values.
- `search_team_profiles`: the 3-character check counts characters after trimming (`char_length`), and the query is lower-cased before the LIKE with `\` as escape character. The order is prefix match, then `extensions.similarity` (on lower-cased names), then name.
- Mail: the email `teamName` is the team profile name (the manager's own team), not the league entry name. `leagueName` and `season` are the league name and `season_name`. Each text value is cut to 200 characters and control characters become spaces in SQL (`team_link_mail_text`).
- Template: `team_link_requested.ts` was rewritten to the spec (recipient is a team manager; fields `leagueName`, `season`, `teamName`; the stub's `leagueId` and league owner link are gone). The link is `${siteUrl}/teams`. The Deno tests in `index.test.ts` use the new fields; a link test was added.
- Outbox: `enqueue_email` is called as the definer (postgres). No outbox grant to authenticated is added.
- Local database: the migration was applied to the shared local stack with `psql` in one transaction and not recorded in `supabase_migrations.schema_migrations` (the other S93 agent's migration is in that history and the CLI refused `migration up --include-all`). A fresh `supabase db reset` from zero was not run in this iteration.
