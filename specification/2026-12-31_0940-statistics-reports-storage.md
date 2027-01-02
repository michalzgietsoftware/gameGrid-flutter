# S180 Statistics reports: bucket, metadata and access rules

**Status:** Draft | **Release:** v0.11.0 Team management | **ID:** S180

**Depends on:** `2026-12-31_0900-team-management-design-record.md`, `2026-12-09_1405-player-photos-storage.md`, `2026-12-09_1420-match-statistics-and-volleyref-access.md`, `2026-12-31_0905-team-member-links.md`, `2026-12-31_0910-team-plan-flag-and-seats.md`, `2026-12-31_0915-player-notes-schema.md`

## TLDR

Backend and contract. VolleyRef uploads the statistics PDF of a match to the team's account after the statistician confirms (S172 T10, section 7.3). This spec adds a private bucket, a metadata table, the upload and read rules, the team setting "players read reports" (T17), deletion and the purge after a plan ended. The web app does not parse the file. Reports are a paid part.

## Goal

A team keeps its statistics reports in one place, readable by the people who may read its statistics.

## Non-goals

- No UI (S181). No VolleyRef code.
- No per-player numbers in the web app (Backlog). No automatic upload.

## Legacy behaviour reference

NEW. Storage pattern: S103 (private bucket, storage policies, signed URLs of 1 hour).

## Design notes

**Blocker: contact the VolleyRef session before any code.** This spec changes what VolleyRef receives or sends. The agent that implements or orchestrates it must follow S172 section 7.7: send the contract part of this spec to the Claude session working in the VolleyRef repository, wait for its written answer, and record the answer in this spec under `## VolleyRef coordination`. Without a running VolleyRef session or without an answer the work stops and goes back to the owner.

**Bucket** `team-statistics-reports`: private, 5 MB, `application/pdf`. Path `<team_profile_id>/<session_id>.pdf`; the session id is a uuid made by VolleyRef.

**Upload (two steps, chosen over a signed upload URL because SQL cannot issue one).**

1. The app uploads the object with the user's session. Storage policy for insert and update: the bucket matches, the first path segment is a team where the caller is a manager or a linked statistician (`is_team_statistician`), and `team_has_feature(team, 'reports')`. Update (a second send) is allowed for the same uploader or a manager.
2. The app calls `register_team_statistics_report(p_team_profile_id uuid, p_session_id uuid, p_meta jsonb)`. It checks the same rights, that the object exists and is a PDF within the size limit, and upserts the metadata row. Returns the row.

**Table** `team_statistics_reports(id, team_profile_id references team_profiles on delete cascade, session_id uuid, match_id uuid null references matches on delete set null, title, opponent_name, played_on date, meta jsonb (max 4 KB), size_bytes, storage_path, uploaded_by references auth.users on delete set null, created_at, updated_at, unique (team_profile_id, session_id))`. RLS on, no policy (RPC only).

- `p_meta` keys read by the server: `match_id`, `title`, `opponent_name`, `played_on`; the rest (start and end time, mode, sets, language, app version, file name) is stored as sent.
- A `match_id` is accepted only when the team profile is linked to the home or away entry of that match.
- Cap `max_reports_per_team` (`app_config`, 200): `reports_limit_reached`.

**Read.** `team_profiles` gains `players_read_reports boolean not null default false` (managers change it; T17).

| Reader | Sees |
|---|---|
| manager, staff (S173) | every report of the team |
| a user on the statistics access list (`team_statistics_grants`, S110) | reports whose `match_id` the grant covers (team grant: all reports with a match) |
| player | every report, only when `players_read_reports` is true |

`list_team_statistics_reports(p_team_profile_id uuid)` returns the rows the caller may see. The storage select policy uses the same helper (`can_read_team_statistics_report(p_path text)`), so the app creates a signed URL of 1 hour with the user's session. Reads call `require_team_feature`.

**Delete.** `delete_team_statistics_report(p_report_id uuid)`: a manager. `set_players_read_reports(p_team_profile_id, p_value)`: a manager. `delete_team_reports(p_team_profile_id)`: the owner, works without a plan. The service removes the object first, then the row (S103 order).

**Purge.** `purge_lapsed_team_data()` (S175) also deletes the report rows of a team 3 months after its plan ended. Objects without a row are removed by the storage sweep (open question 1).

**Errors.** `not_authenticated`, `not_team_statistician`, `not_team_manager`, `not_team_member` (42501); `report_not_found` (P0002); `invalid_statistics_file`, `invalid_argument` (22023); `statistics_file_too_large`, `reports_limit_reached`, `plan_required` (P0001).

**Documents.** `docs/referee-app-contract.md`: upload section (path, two steps, metadata, errors, the confirmation rule T10).

## Files to create / change

Paths use the layout of today. If the regrouping of the app code by context (S172 T30) has landed, the files go to the matching context folder.

| Path | Action | Purpose |
|---|---|---|
| `supabase/migrations/<ts>_team_statistics_reports.sql` | create | bucket, storage policies, table, column, RPCs, purge extension |
| `supabase/tests/team_statistics_reports.test.sql` | create | pgTAP, storage policies included |
| `docs/referee-app-contract.md`, `docs/referee-integration-guide.md` | change | upload section |
| `supabase/CLAUDE.md`, `agent_docs/supabase-rls-rbac.md`, `agent_docs/error-codes.md` | change | file map, rules, identifiers |

## Service API

None in this spec (S181).

## Controller API

None in this spec.

## l10n keys

None (no UI).

## Acceptance criteria

- [ ] VolleyRef coordination done and recorded in `## VolleyRef coordination` before the first commit (blocker, S172 section 7.7).
- [ ] A statistician and a manager of the team upload and register a report; a player, a coach without the statistician role, a stranger and anon cannot.
- [ ] A second send of the same session replaces the file and keeps one row.
- [ ] A file over 5 MB or of another type is refused.
- [ ] Each reader of the table above sees exactly the listed reports, in the list and through the storage policy; a player sees none while the setting is false.
- [ ] With the flag on and no plan, upload, register and read raise `plan_required`; `delete_team_reports` works.
- [ ] The purge deletes the rows of a team whose plan ended more than 3 months ago.
- [ ] The contract document describes the upload.
- [ ] S172 measures: none applies (no free text field shown to a person; `title` and `opponent_name` are match labels).

## Tests to write

- `supabase/tests/team_statistics_reports.test.sql`

## Open questions

1. Removal of stored files after a row is deleted by the purge: default, a scheduled storage sweep (the one planned with S103); if S103 has not shipped it, this spec adds a small Edge Function for it.
2. The exact PDF size is an estimate of the VolleyRef session (50 to 300 KB). The limit stays 5 MB unless a measurement says otherwise.

## VolleyRef coordination

Not done yet. The implementing agent fills this in before any code: date, VolleyRef session, branches it read, what it confirmed or asked to change, and the id and file of the VolleyRef-side spec.

## Done when

- [ ] Acceptance criteria above all checked
- [ ] `supabase db reset`, `supabase db lint`, `supabase test db` green
- [ ] No new user-facing strings
- [ ] `supabase/CLAUDE.md` and the agent docs updated
- [ ] Roadmap row status updated in `specification/roadmap.md`
- [ ] One PR for this spec only
