# S90 Teams and their managers: design record

**Status:** Draft | **Release:** v0.8.1 Teams core | **ID:** S90

**Depends on:** -

## TLDR

Owner request 2026-12-09: people with a manager role create and manage their own teams (limit from a remote config value, default 3); a league creator finds teams with type-ahead search (after 3 characters); a manager adds a description, players (number, position) and staff, where one person can hold several predefined volleyball roles; a team page is public or private, and becomes public automatically while the team plays in a public league (the manager sees a one-time notice when that state changes); players may carry name, surname, height, gender, photo and alias, which brings GDPR (RODO) duties. This spec is the design record: it compares the options, recommends one for each question, records the GDPR engineering analysis, and splits the work into the slice specs S91 to S103. It contains no code. The owner decided all ten questions on 2026-12-09 (section 0); the slices implement those decisions.

## Goal

One agreed architecture for team identities, managers, rosters, visibility, search and personal data, before any schema is written.

## Non-goals

- No implementation in this spec (the slices S91 to S103 do it).
- No change to league roles (S54 enum stays `owner`, `admin`, `viewer`; decision 0008).
- No change to the referee contract (`docs/referee-app-contract.md`): QR v2 carries only the match id and the claim token; team names still come from the league entry.
- Not legal advice: the GDPR section is an engineering analysis for a lawyer to confirm.

## Legacy behaviour reference

NEW scope. Related legacy and backlog items: Backlog "Team roster (players with name and number)", Backlog "Public team pages (slug, social links, gallery)", Backlog "Unique team name per league" (Q-08), S29 (team logo upload, deferred), S86 follow-up idea "Teams and players roster".

## Design notes

### 0. Owner decisions (2026-12-09)

| # | Question | Decision |
|---|---|---|
| D1 | Who may be a manager | Any registered user. A person can also register from a claim link: the team is assigned to the new account automatically when the email is confirmed (S99, S100, section 3). |
| D2 | Verification | Declaration at creation; two-sided consent for league links, EXCEPT when the team has no manager yet (then the league owner/admin links it directly). When the team has a manager, the manager gets a request and confirms that the team really takes part in that league. |
| D3 | Limit | 3 per user, every managed team counts (owner or manager), no per-user override in v1. |
| D4 | Public roster without consent | Number and position only: no alias, no name part. Gender never public. |
| D5 | Minors | Optional age field (stored as birth year, see section 7) plus an independent "minor" checkbox. A person is a minor when the checkbox is set OR the age is below `app_config.minor_age_threshold` (default 15; country-dependent, so configurable). Minors: never public by name or photo, no photo upload. |
| D6 | Search of private teams | Every team is findable by search (name, city, logo). Privacy only limits what an independent user sees when opening the team URL. No "hide from search" switch (no hard reason found to keep it). |
| D7 | Visibility after a league ends | The owner's chosen default (`team_profiles.is_public`) is stored and restored when the league ends, unless the team is still linked to another ongoing (PLANNED or STARTED, not archived) public league. |
| D8 | Orphan teams | Private at once, purged after 12 months (lawyer to confirm). |
| D9 | Player accounts / self-consent | Not in v1 and not planned: no player profiles, no player accounts, no player self-consent link. (Statistician staff entries may be linked to an account for the v0.9.0 statistician role, S108; that is not a player profile.) **Amended 2026-12-31 by decision 0026 (S172): adult players get accounts in v0.11.0; the self-consent link stays not planned.** |
| D10 | Release | First answer: v0.10.0 after v0.9.0. Amended the same day: v0.9.0 must not wait on v0.10.0, so everything v0.9.0 needs (S90, S91, S92, S93, S94, S96, S97, S98, plus S101 because personal data is stored from then on) moves to a new release **v0.8.1 Teams core** between v0.8.0 and v0.9.0; v0.10.0 keeps S95, S99, S100, S102, S103. |

### 1. Ownership model: team identity vs. team-in-league entry

Today `teams` is a league entry: `teams.league_id not null`, and `matches.home_team_id/away_team_id`, `league_standings`, `generate_league_schedule`, the S86 referee RPCs (`join teams th on th.id = m.home_team_id`), the S70 audit log, S28 hard delete, S82 demo data and the S89 delta all key on it.

| Option | Idea | Impact |
|---|---|---|
| (a) New identity table named `teams`, current table renamed to a participation table | `teams` becomes the manager-owned identity; today's rows move to `league_teams`; matches point to `league_teams` | Rewrites `matches` FKs, the standings view, `generate_league_schedule`, five S86 RPCs, RLS on three tables, every pgTAP file that names `teams`, the S89 delta assumptions and the Flutter `Team` model and services. Legacy data needs one identity row per entry (no owner for them). High risk, no user benefit over (b). |
| **(b) Keep `teams` as the league entry, add a team identity table and a nullable link** | New `team_profiles` (manager-owned identity: name, city, description, visibility); `teams.team_profile_id uuid null references team_profiles(id) on delete set null` | Additive only. Matches, standings, schedule, referee RPCs, QR, audit log and demo data are untouched. Existing entries stay unlinked (`null`) and behave exactly as today. |

**Recommendation: (b).** The league entry keeps its own `name` as a snapshot taken when the link is made, so standings and finished leagues never change when a manager renames the team. No automatic name sync in v1 (a league admin may edit the entry name as today while the league is `PLANNED`). Naming: the SQL table is `team_profiles` (UI: "Team" / "Drużyna"; the league entry stays "team in league"). `profiles` (user profiles) is unrelated; the prefix `team_` keeps them apart.

Migration impact: new migrations only, timestamped after the S86 files (`20261208150200`) and after the S89 delta; the squashed baseline and every applied file stay unchanged. Existing pgTAP files keep passing because no existing column, policy or function changes, except the `teams` column added in S94 (the S86 RPCs select named columns, not `*`).

### 2. Role model: team managers vs. league roles

| Option | Idea | Verdict |
|---|---|---|
| `team_manager` in `league_role` (old sketch in `agent_docs/supabase-rls-rbac.md`) | Manager is a member of each league with a `team_id` | Rejected: a team exists without a league, a manager of a team in three leagues would need three rows, and decision 0008 fixed the league enum. |
| **Separate team-scoped membership `team_managers(team_profile_id, user_id, role)`** | `role` enum `team_manager_role ('owner','manager')`: owner = creator (delete team, invite co-managers later), manager = edit everything else | Recommended. Independent of S54-S56; helper `is_team_manager(team_profile_id)` mirrors `has_league_role` (security definer, stable, `search_path` set). |

Who may become a manager (D1): any registered user with a confirmed email may create teams up to the limit; "manager" means "has a `team_managers` row". There is no granted app-level manager role.

Effects on the S54+ plan: S54's open question already put `team_manager` out of scope; it gets a dated note that team management lives in `team_managers` (S92). S56 gets a note: the lifecycle guard on team writes must allow a change of `teams.team_profile_id` alone in any league status (link and unlink are metadata), and the link RPCs written in S94 use `has_league_role` once S56 exists. S59 gets a note: the claim link (S99) is a separate token table, not a new row kind in `league_invitations`.

### 3. Manager verification

| Option | Proof | Abuse | Cost |
|---|---|---|---|
| Self-declaration at creation (checkbox + statement version stored) | Weak: only the statement | Anyone can create "AZS Warszawa"; the declaration deters and gives a basis to remove | Lowest |
| League admin defines the team and invites the manager by link | The league admin vouches for the person | Only as good as the league admin; needs a league | Low (token pattern exists: S86 claim, S59) |
| Claim an existing entry, league admin approves | League admin approves | Same as above, plus a review queue | Medium |
| Paper form / signed declaration upload | Strongest on paper | Unverifiable by us anyway; adds a document store with personal data | High, GDPR burden |

**Decided (D2): self-declaration for creating a team, plus two-sided consent for every league link to a team that has a manager.**

- Creating a team: the manager accepts a declaration ("I represent this team and may publish its data"); `team_profiles.declaration_version` and `declared_at` are stored. Limit per user (section 4).
- Linking a team that has at least one manager needs both sides: the league owner/admin finds the team by search and sends a link request; a manager confirms that the team really takes part in that league (S94, S98). Neither side can attach such a team alone.
- A team with no manager yet (an entry without a profile, or an orphaned profile found by search) is linked by the league owner/admin directly; nobody else can object.
- Claim link (S99, S100): the league owner/admin creates an entry and shares a single-use link. A signed-in user accepts it, picking one of their teams or creating one from the entry. A person without an account registers from the link: the token goes into the signup metadata, and a trigger on `auth.users` claims the entry (new team owned by the new account) when the email is confirmed. This works when the confirmation mail is opened on another device, because the token travels with the account, not with the browser.
- No global "verified" badge in v1. The public page shows the leagues the team plays in, which is the social proof.

Abuse and impersonation analysis:

| Threat | Mitigation in v1 |
|---|---|
| Fake team with a real club's name | Allowed to exist (names are not unique), but it cannot appear in a league without the league admin's request; the city field and the "plays in" list help league admins tell teams apart; report by email (policy page) and removal by the operator (`hitl-todo.md`). |
| League admin forces a private team public by linking it | Impossible for a managed team: the link needs a manager's acceptance. A team with no manager can be linked directly (D2); it has no roster to expose until someone claims it. |
| League admin attaches a team to a league it does not play in | Same: manager acceptance. |
| Claim link forwarded to the wrong person | Single use, expires after 7 days, revocable, attempts rate-limited like S86 (`match_referee_claim_attempts` pattern); the league admin sees who claimed it and can unlink. |
| Mass team creation (spam, name squatting) | Server-side limit (default 3) and email-confirmed accounts only. |
| Search used to enumerate private data | Search returns only `id`, `name`, `city`, `logo_url` (plus whether the team has a manager); no roster, no manager identity. |
| Token in signup metadata | Stored in `raw_user_meta_data` only until the email is confirmed; the trigger removes it in the same transaction. Unconfirmed accounts never get a session, so the token is not in any JWT. |

### 4. Team limit from remote config

| Option | Server-side enforcement | Fit |
|---|---|---|
| **Supabase table `app_config` (key, jsonb value), readable by clients, written only by the operator** | Yes: a trigger reads it inside the same transaction | Recommended: no new SDK, one source for app and database, editable in the Supabase dashboard without a release. |
| Firebase Remote Config | No: Postgres cannot read it; the client would enforce | Rejected: not in this project (it lives only in the referee app), client-side only. |
| Build-time define / env | No | Rejected: not remote, needs a rebuild. |

Enforcement: a `before insert` trigger on `team_managers` counts the user's rows under `pg_advisory_xact_lock` and raises `team_limit_reached` when the count reaches `app_config_int('max_teams_per_manager', 3)` (default 3 when the row is missing or invalid). The count includes every team the user manages (owner or manager) (D3). The client shows "2 of 3 teams" and disables "Create team" at the limit, but only the trigger decides (S91, S92). Per-user overrides (for clubs with many teams) are Backlog, together with the monetisation tiers idea.

### 5. Team search for league creators

- RPC `search_team_profiles(p_query text, p_limit int default 10)`, `security definer`, `stable`, granted to `authenticated` only (not `anon`). Returns `id`, `name`, `city`, `logo_url` and `has_manager` for every team, private ones included (D6). The query is trimmed; fewer than 3 characters returns an empty list server-side (not only in the UI); `p_limit` is clamped to 1..20.
- Matching: `pg_trgm` GIN index on `lower(name)`, `where lower(name) like '%' || lower(q) || '%'` (escape `%` and `_`), ordered by prefix match first, then `similarity`, then name. Chosen over a prefix-only btree because users type the middle word ("Warszawa"). The extension is created in schema `extensions` in the S94 migration.
- RPC instead of a view: a view would expose every column PostgREST can filter on and makes the 3-character rule client-side.
- Client: debounce 300 ms, cancel stale responses (keep only the latest query id), show at most 10 suggestions, always offer "Add as a new team without a profile" (today's flow).
- Rate limiting: no custom limiter in v1. The minimum length, the row limit, the authenticated-only grant and the Supabase API rate limits are enough for team names. Revisit if abuse shows up.
- Search ignores page visibility (D6): a private team is found by name, so it can be invited; opening its URL as an outsider still shows nothing (section 6). There is no `discoverable` flag.

### 6. Team page visibility

- `team_profiles.is_public boolean not null default false`: the owner's chosen default (D7). The manager may change it at any time, also while a league forces visibility; the new default applies as soon as nothing forces it.
- Effective visibility, function `team_profile_is_public(id)`: `is_public` OR the team has a linked entry (`teams.team_profile_id`) in a league with `is_public = true`, `status in ('PLANNED','STARTED')` and `archived_at is null`. A league that becomes FINISHED, is archived or made private, an unlinked entry or a deleted entry stops forcing; the function then returns the stored default, unless another ongoing public league still forces it. Nothing is copied or restored by a job: the value is computed on every read, so "restore" cannot be missed.
- Forced reasons for the UI: `team_profile_forced_by(id)` lists those ongoing public leagues.
- Seen state (one-time notice): column `team_managers.acknowledged_public boolean not null default false`, per manager and server-side (works across devices). The manager's team page shows a notice while `acknowledged_public <> team_profile_is_public(team)`, in both directions ("Your team page is now public because ..." / "Your team page is private again"). The RPC `acknowledge_team_visibility(team_profile_id)` stores the current effective value. A device-local preference was rejected: it repeats on every device and is lost on reinstall.
- pgTAP cases (S95): default private + no link = private; link to public PLANNED league = public; same league STARTED = public; league FINISHED = back to default (private); FINISHED but a second linked public STARTED league = public; league made private = default; league archived = default; entry unlinked = default; default public + everything else gone = public; default changed while forced = still public, then the new default after the force ends; notice flips in both directions and clears per manager.
- Public projection: anonymous readers never read `team_profiles` or `team_people` tables directly. They call `get_public_team(p_team_profile_id)` (security definer), which returns `null` unless the team is effectively public, and returns only minimised fields (section 8). League owners, admins and viewers of a league the team is linked to get the same projection for a private team.

### 7. Staff roles and positions

- One row per person in `team_people`; roles are an array column `roles team_role[]` on the same row. An array (instead of a join table) makes every rule a plain `check` constraint on one row, which PostgREST writes atomically.
- `team_role` enum: `player`, `captain`, `head_coach`, `assistant_coach`, `statistician` (scout), `physiotherapist`, `doctor`, `team_manager` (staff function, not the account role), `board_member`, `president`.
- `volleyball_position` enum: `setter`, `outside_hitter`, `opposite`, `middle_blocker`, `libero`, `defensive_specialist`.
- Constraints: at least one role; `player` requires `jersey_number` and `position`, and both are null without `player`; `captain` requires `player`; `jersey_number between 0 and 99`; partial unique index on `(team_profile_id, jersey_number)` for players; partial unique index on `team_profile_id` where `'captain' = any(roles)` (one captain). Duplicate roles in the array are rejected (`check` via a stable helper `team_roles_distinct(roles)`).
- Age (D5): optional `birth_year smallint` (an age typed once would be wrong a year later; a birth year is less data than a birth date). The UI asks for the age and stores `current year - age`, or the year directly. Minor rule, function `team_person_is_minor(person)`: `is_minor` checkbox OR (`birth_year` set AND `extract(year from now()) - birth_year <= app_config_int('minor_age_threshold', 15)`). The `<=` is deliberate: with only a year, a person who may still be below the threshold counts as a minor.
- UI flow (owner's format): first and last name, then roles (multi-select chips), then, only if `player` is chosen, number and position.

### 8. Personal data and GDPR (RODO)

> **Engineering analysis, not legal advice.** Every point marked "lawyer" is listed in `hitl-todo.md` for the owner to confirm with a lawyer before S102 (public team page) or S103 (photos) ships.

**People concerned:** roster and staff members, who usually have no account; managers (account holders); minors in amateur and youth teams.

**Roles (controller / processor).** Recommended model: the GameGrid operator (the owner) is the controller: it decides what is stored, what is public and for how long. A manager is a user who enters data about other people and declares that they informed them and hold their consent (or parental consent). Supabase (database, storage, auth) and Netlify (hosting, logs) are processors under their DPAs. Alternative the lawyer may prefer: joint controllership with the manager (art. 26) or the manager/club as controller with GameGrid as processor (art. 28) for roster data. Lawyer.

**Fields, purpose, legal basis and exposure (v1):**

| Field | Required | Purpose | Legal basis (proposal) | Shown publicly |
|---|---|---|---|---|
| First name, last name | yes | Identify the person on the roster for the manager and league admins | Legitimate interest of the team and league (art. 6(1)(f)) for non-public use; consent for public display | Only with public consent (D4) |
| Alias (nickname) | no | Display name | Consent | Only with public consent; then it replaces the full name |
| Jersey number, position, roles | yes for players | Roster and match sheet | Legitimate interest | Yes, also without consent (D4); not shown for staff without consent beyond the role |
| Birth year (age) | no | Apply the minor rule | Legitimate interest / child protection | Never |
| Height (cm) | no | Team presentation | Consent | Only with public consent |
| Gender | no | Mixed-league composition rules | Consent; not special-category data (art. 9) but sensitive in practice | Never in v1 |
| Photo | no | Team presentation | Consent; image rights (Polish copyright law art. 81) | Only with public consent and never for minors in v1 |
| Minor flag | yes (default false) | Apply stricter rules (D5) | Legal obligation / child protection | Never |
| Account link of a statistician staff entry (S108) | no | Grant the statistician role in VolleyRef | Contract with the account holder (art. 6(1)(b)) | Never |
| Statistics access list (S110, S112) | no | Who may read a team's match statistics | Legitimate interest of the team | Never |

No full date of birth, contact data, address, licence number or health data is stored in v1 (data minimisation). Free-text description of the team must not contain personal data of others (hint text in the UI).

**Consent model for people without an account (decided, D9):** manager attestation only. For each person the manager can tick "this person (or a parent) agreed to public display", stored as `public_consent_at`, `public_consent_by` (manager user id) and `consent_text_version`. Unticking withdraws at once. There is no player self-consent link and no player account (not planned). Every person can withdraw through the manager or by email to the operator (privacy policy).

**Minors (D5):** the checkbox or the age threshold (`minor_age_threshold`, default 15) marks a minor. A minor is never shown by name or photo on any public page, even with consent, and photo upload is disabled for minors. Threshold and checkbox are both honoured; the lawyer confirms the threshold per country. Parental consent for non-public storage: lawyer (the art. 8 age threshold, 16 in Poland, applies to information society services offered directly to a child, which the roster is not).

**Photos (S103):** private Storage bucket `team-person-photos`, path `<team_profile_id>/<person_id>.webp`; the client re-encodes to WebP or JPEG, max 512 px side, which drops EXIF/GPS metadata; bucket limits: 1 MB, `image/webp`, `image/jpeg`, `image/png`. Storage RLS: managers write and read their team's objects; anonymous and other readers may read an object only when `get_public_team` would show that photo (team effectively public, person consented, not a minor). Readers get signed URLs valid 1 hour, never a public bucket URL (a public URL cannot be revoked once copied).

**Rights of the data subject:** access and rectification through the manager (who sees and edits every field) or by email to the operator; erasure: deleting a person is a hard `delete` of the row; the service deletes the photo object first; a scheduled sweep (Backlog, or S103 if small) removes orphan objects. Deleting a team cascades to its people and links (the league entries stay with their snapshot name). Deleting a manager's account cascades `team_managers`; a team left without managers turns private (trigger; it stays findable by search so a league admin can link it or someone can claim it) and is purged after 12 months without a manager and without links (D8, lawyer to confirm). No audit log of personal-data edits in v1 (it would itself be a store of personal data); the consent fields on the row are the record.

**Retention:** roster data lives as long as the person is on the roster. Proposal: teams without managers and without links are purged after 12 months. Lawyer.

**Privacy policy:** GameGrid has no privacy policy page today (`web/policies/` holds only VolleyRef). S101 adds static GameGrid policy pages (EN/PL), a declaration text for managers and the consent text version strings; the body text comes from the owner/lawyer.

**Email processing (S104 outbox, v0.8.0 onward):** the outbox stores recipient email, user id, locale and template data (league, team and match names, links). Purpose: transactional notices (invitations, referee assignments, link requests, result approvals); legal basis: contract / legitimate interest. Links with tokens are scrubbed from the payload once sent; `sent` rows are deleted after 30 days, `dead` rows after 90 days. The email provider (not chosen, decision 0009) becomes a processor and must be listed in the policy.

**Match statistics (S110, S112, v0.9.0):** statistics sent by VolleyRef may refer to players by jersey number, which links to roster rows, so they are personal data. Stored per match and team, never public, readable ONLY by the team's statisticians, all managers of the team (roles owner and manager, implicit access, owner decision 2026-12-09) and registered users on the team's access list (`team_statistics_grants`, per team or per match, granted and revoked by a statistician of the team or the owner). League owners and admins have no automatic access. The access list itself holds user ids of the readers (deleted with their account or the team). Lawyer item.

**Cross-border transfer:** the hosted Supabase project region must be confirmed (EU expected); Supabase and Netlify DPAs signed or accepted; Netlify CDN edges outside the EU process request logs. Owner (hitl).

### 9. Interaction with existing features

| Feature | Effect |
|---|---|
| S25-S28 teams tab | Unchanged for unlinked entries. S98 adds search to the add dialog and a "linked" badge; deleting a linked entry (S28 rules unchanged) also deletes its link request rows (FK cascade) and the team profile stays. |
| Standings (S38-S41), parity S49 | Unchanged: they read `teams` and `matches` only. |
| S43 / S45 public match and league pages | Team names stay the entry names. S102 adds a link to the public team page when the entry is linked and the team is effectively public. |
| S86 / S88 QR and referee RPCs | Unchanged. A roster for the referee scoresheet is a later cross-project idea. |
| S29 team logo (deferred) | `team_profiles.logo_url` is added as a plain URL like `teams.logo_url`; upload reuses the S103 Storage pattern later. S29 gets a note. |
| Backlog "Unique team name per league" | Still app-level (S27); a linked entry copies the profile name, and the S27 duplicate check runs on it. |
| Backlog "Team roster" and "Public team pages" | Covered by S93, S102 (social links and gallery stay Backlog). |
| v0.9.0 statistician role (S108) | A staff entry with role `statistician` may carry the account id of that person; the system-level statistician role is derived from it (revoked automatically when the role or entry goes). |
| Email outbox (S104) | S94 enqueues `team_link_requested` for the team's managers. |
| Account deletion (`handle_profile_deletion`) | `team_managers` rows cascade with the user; section 8 orphan rule. |

### 10. Slices, order and release placement

| ID | Slice | Depends on | Needs RBAC (S56)? | Release |
|---|---|---|---|---|
| S91 | `app_config` table and `RemoteConfigService` | S53, S90 | no | v0.8.1 |
| S92 | `team_profiles`, `team_managers`, limit trigger, RLS, pgTAP | S91 | no | v0.8.1 |
| S93 | Roster schema: `team_people`, roles, positions, constraints, RLS, pgTAP | S92 | no | v0.8.1 |
| S94 | Team search RPC and league link requests (schema, RPCs, pgTAP, request email) | S92, S56, S104 | yes | v0.8.1 |
| S95 | Effective visibility, seen state and `get_public_team` | S93, S94 | yes (through S94) | v0.10.0 |
| S96 | Flutter models and services for team profiles and roster | S93, S91 | no | v0.8.1 |
| S97 | My teams page and team editor (description, roster, staff) | S96 | no | v0.8.1 |
| S98 | League side: add team with search, link requests inbox | S94, S97, S58 | yes | v0.8.1 |
| S99 | Claim link for a league entry (schema, RPC, pgTAP) | S94 | yes | v0.10.0 |
| S100 | Claim link UI: share and accept | S99, S98, S11 | yes | v0.10.0 |
| S101 | GameGrid privacy policy pages and consent texts | S67, S90 | no | v0.8.1 |
| S102 | Public team page and visibility notice | S95, S97, S45, S101 | yes | v0.10.0 |
| S103 | Player photos: private bucket, consent gate, signed URLs | S102 | yes | v0.10.0 |

Release (D10 as amended): **v0.8.1 Teams core** holds S90, S91, S92, S93, S94, S96, S97, S98 and S101; **v0.10.0 Teams & managers** holds S95, S99, S100, S102, S103. Reason: the v0.9.0 statistician specs need team profiles, rosters, the editor and league links (S108 needs S93; `is_match_statistician` needs the S94 links, which need the S98 UI to be created; S109 needs S97), and v0.9.0 must not wait on v0.10.0. S94 and S98 need S56/S58 (v0.8.0), so v0.8.1 follows v0.8.0. S91, S92, S93, S96, S97 and S101 can still start right after the cutover, in parallel with v0.8.0. S101 moves too because roster personal data is stored from v0.8.1 on; the policy must be published before that release ships.

## Files to create / change

| Path | Action | Purpose |
|---|---|---|
| `specification/2026-12-09_1300-teams-and-managers-design-record.md` | create | this record |
| `specification/2026-12-09_1305-app-config-remote-values.md` ... `2026-12-09_1405-player-photos-storage.md` | create | slices S91 to S103 |
| `specification/roadmap.md`, `specification/dependency-graph.md` | change | register v0.8.1, v0.10.0 and the slices |
| `hitl-todo.md` | change | owner and lawyer items |

## Service API

None in this spec.

## Controller API

None in this spec.

## l10n keys

None in this spec (each slice lists its keys).

## Acceptance criteria

- [x] The owner decided the ten questions (2026-12-09, section 0).
- [ ] `scripts/check_specs.sh` passes with S90 to S103 registered.
- [ ] The GDPR items in `hitl-todo.md` are confirmed by a lawyer before S102 or S103 moves to Approved.

## Tests to write

None (design record).

## Open questions

All ten questions were decided by the owner on 2026-12-09 (section 0). Remaining owner-level item: none for this record. Lawyer items stay in `hitl-todo.md`.

## Done when

- [x] Open questions decided by the owner (2026-12-09)
- [ ] Slices S91 to S103 registered in `specification/roadmap.md` and `specification/dependency-graph.md`; `scripts/check_specs.sh` green
- [ ] Owner-only items in `hitl-todo.md`
- [ ] One PR for this spec only (docs only)
