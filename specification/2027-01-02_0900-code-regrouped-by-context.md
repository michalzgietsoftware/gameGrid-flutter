# S188 App code regrouped by context: design record

**Status:** Draft | **Release:** v0.10.1 Code structure | **ID:** S188

**Depends on:** none. It starts after v0.10.0 is released and lands before the first slice of v0.11.0 (S172 T30).

## TLDR

Owner decision 2027-01-02 (decision 0027). The app has grown to about 43,000 lines grouped by type: 98 files in `lib/pages/`, 51 in `lib/controllers/`, 51 in `lib/services/`. v0.11.0 adds team management on top. Before that, the code is regrouped by context: competitions, teams, officiating, statistics, accounts, and later plans, with a shared part and an app shell. A glossary fixes the words. This is the part of domain-driven design the project takes: contexts and a common language. Aggregates, repositories and domain events are not introduced, because the business rules live in the database. Nothing changes for the user, the database or the architecture inside a context (MVC, constructor injection, services behind interfaces). This spec is the design record: contexts, folder layout, import rules, the file mapping and the split into slices. It contains no code.

## Goal

A structure where a feature lives in one folder and where it is visible which part of the app may use which, in place before v0.11.0 adds about fifteen specs.

## Non-goals

- No behaviour change, no renamed class, no new dependency, no new state management.
- No tactical domain-driven design: no aggregates, repositories, value objects or domain events in Dart.
- No change to the database schema, table names, RLS or RPC names. Postgres stays one `public` schema.
- No change to `integration_test_db/`, `e2e/`, `netlify/`, `web/` or the Supabase functions.
- No change to l10n: one pair of ARB files stays in `lib/l10n/`.
- No regrouping while v0.10.0 is being implemented.

## Legacy behaviour reference

NEW. It replaces the "Project Structure" part of the root `CLAUDE.md` and the layer description of `agent_docs/architecture.md`, which follow the sibling referee app.

## Design notes

### 0. Decisions (owner, 2027-01-02)

| # | Topic | Decision |
|---|---|---|
| C1 | Approach | Contexts and a glossary from domain-driven design. No tactical patterns in the client. |
| C2 | Layout | Folders per context in `lib/`, each with the same inner folders as today. |
| C3 | Timing | A step of its own before v0.11.0, so v0.11.0 is built on the new structure. |
| C4 | Way | Step by step, one context per pull request, moves only. |

### 1. Why contexts and not full domain-driven design

- The rules that matter (who may do what, lifecycle, limits, results, squads) are enforced in Postgres by RLS, RPCs and triggers. The client shows state and sends intents. Aggregates in Dart would repeat rules the database decides anyway.
- The pain today is finding and isolating code, not modelling it. One feature is spread over five type folders, and nothing stops a statistics page from using a league controller.
- Contexts give the boundary, the glossary gives the words. Both are cheap and reversible.

### 2. Contexts

| Context | Folder | Holds |
|---|---|---|
| Competitions | `lib/competitions/` | leagues, tournaments and playoffs, league entries, league members and invitations, schedule, matches, results, standings, the public league and match pages |
| Teams | `lib/teams/` | team profiles, managers, roster and staff, account links of roster entries, link requests between a league entry and a team profile; from v0.11.0 notes, squads and friendlies |
| Officiating | `lib/officiating/` | referee assignments, favourite referees, result proposals and their approval, the match QR payload for VolleyRef |
| Statistics | `lib/statistics/` | statistics access list; from v0.11.0 the reports |
| Accounts | `lib/accounts/` | sign-in and registration, password flows, profile, account deletion, account roles, the admin panel |
| Plans | `lib/plans/` | created by the first v0.11.0 spec that needs it (S174 or S176): plan state, entitlement |
| Shared | `lib/shared/` | what every context uses and that knows no context: `Result`, `AppError`, error mapping, the Supabase provider, config and preferences services, base controller, connectivity, locale, validators without a domain meaning, `components/`, `design/` |
| App | `lib/app/` | the shell that joins the contexts: `main.dart` wiring, dependencies, router, dashboard and notifications, landing, splash, not-found, dev gallery |

`lib/main.dart` and `lib/l10n/` stay where they are.

### 3. Glossary (first version)

The full glossary becomes `docs/glossary.md` (slice 1). These are the words that are mixed up today:

| Word | Meaning | In code |
|---|---|---|
| League entry | a team as a participant of one league; has matches and a place in the table | `teams` table, `Team`, `TeamService`, `TeamsController` (Competitions) |
| Team profile | the lasting identity of a team, owned by its managers, independent of leagues | `team_profiles`, `TeamProfile`, `TeamProfileService` (Teams) |
| Roster entry | one person of a team profile: player or staff | `team_people`, `TeamPerson` |
| Team manager | an account that manages a team profile (owner or manager) | `team_managers` |
| Team member | an account linked to a roster entry: staff or player | S173 |
| League member | an account with a league role: owner, admin, viewer | `league_members` |
| Account role | what an account may create on the platform: organizer, team owner, referee, platform admin | `user_capabilities` |
| Access level | what an account is in one team: manager, staff, player | S173 |
| Referee assignment | a referee on one match, with a state | `match_referees` |
| Statistician | a linked staff entry with the statistician role | S108 |
| Competition | a league, a tournament or (v0.11.0) a friendly | `leagues` with a format |
| Match squad | up to 14 roster entries of one team for one match | S183 |
| Plan, seat | the entitlement of a team to the paid parts; one seat per linked account | S174 |

The classes keep their names in this release. Renaming `Team` to `LeagueEntry` is a Backlog item; the glossary is the bridge until then.

### 4. Folder layout

Each context has the inner folders of today, only those it needs:

```
lib/teams/
  controllers/
  models/
  services/            # abstract interfaces
  services/supabase/   # implementations; the only place that imports supabase_flutter
  domain/              # pure Dart rules of this context
  pages/
  CLAUDE.md            # micro map of the context
```

- `test/` mirrors `lib/`: `test/teams/controllers/...`. Fakes move to `test/<context>/fakes/`; helpers used by several contexts stay in `test/helpers/`.
- The layering inside a context is unchanged: pages -> controllers -> services and domain -> models.

| Option | Verdict |
|---|---|
| **`lib/<context>/<type>/`** | Chosen: a feature is one folder; the boundary is a path prefix, so it can be checked by a script. |
| `lib/<type>/<context>/` | Rejected: keeps a feature in five places, only adds a level. |
| Separate Dart packages per context | Rejected for now: more tooling (pubspecs, path dependencies, CI) than a single app of this size needs. The chosen layout can be turned into packages later. |

### 5. Import rules

1. `shared` imports nothing from a context or from `app`.
2. A context imports `shared` and itself.
3. A context may use another context only through that context's `services/*.dart` interfaces and `models/`. It never imports another context's controllers, pages, domain or `services/supabase/`.
4. `app` may import everything.
5. `package:supabase_flutter` is imported only under `**/services/supabase/` and in the shared Supabase provider (the rule of today, with a new path).

Allowed directions between contexts (an arrow means "may use the services and models of"):

```
officiating -> competitions, teams
statistics  -> competitions, teams
teams       -> competitions            (link requests, upcoming matches)
competitions -> teams                  (team search and link at the league entry)
accounts    -> (none)
every context -> accounts              (the signed-in user, account roles)
```

Competitions and teams use each other. That is accepted and limited to services and models; the link between a league entry and a team profile is the seam and lives in Teams.

The rules are checked by `scripts/check_context_imports.sh`: it reads the imports of `lib/` and reports a line that breaks a rule. It runs in CI, first as a report, and fails the build from the last slice on.

### 6. File mapping

By the rule "a file goes to the context of the thing it is about". The slices list every file; the table fixes the cases that are not obvious.

| Today | Goes to | Why |
|---|---|---|
| `teams_controller.dart`, `team_form_controller.dart`, `team_service.dart`, `models/team.dart`, `pages/league/team_*.dart` | Competitions | they are about league entries |
| `my_teams_controller.dart`, `team_editor_controller.dart`, `team_search_controller.dart`, `team_profile_service.dart`, `team_roster_service.dart`, `team_link_service.dart`, `link_requests_controller.dart`, `staff_link_*`, `statistician_roles_controller.dart`, `pages/teams/` | Teams | team profiles, roster, links |
| `pages/teams/statistics_access_*.dart`, `statistics_access_controller.dart`, `my_statistics_grants_controller.dart`, `pages/profile/statistics_grants_section.dart` | Statistics | the access list, although shown on team and profile pages |
| `match_referee_*`, `my_referee_assignments_controller.dart`, `referee_capability_controller.dart`, `result_approval_controller.dart`, `favourite_referee_service.dart`, `pages/referee/`, `pages/league/assign_referee_sheet.dart`, `pages/league/league_referees.dart`, `domain/match_qr_payload.dart` | Officiating | referees and their results |
| `match_detail_controller.dart`, `match_live_controller.dart`, `set_entry_controller.dart`, `simple_result_controller.dart`, `pages/match/`, `pages/public/`, `domain/scoring/`, `domain/standings/`, `domain/schedule/`, `domain/result_policy.dart` | Competitions | matches and results of a competition |
| `members_controller.dart`, `invitations_controller.dart`, `accept_invitation_controller.dart`, `league_member_service.dart`, `invitation_*service.dart`, `pages/invitations/` | Competitions | league members and league invitations |
| `login`, `register`, `reset_password`, `update_password`, `change_password`, `auth_callback`, `session`, `delete_account`, `account_roles`, `admin_*` controllers; `auth_service`, `profile_service`, `account_role_service`, `admin_service`; `pages/auth/`, `pages/account/`, `pages/profile/` (without the sections named above), `pages/admin/` | Accounts | identity and platform roles |
| `dashboard_*`, `notifications_controller.dart`, `pages/dashboard/`, `landing_page.dart`, `splash_page.dart`, `not_found_page.dart`, `placeholder_page.dart`, `config_error_page.dart`, `pages/dev_gallery/`, `router/`, `app.dart`, `app_bootstrap.dart`, `app_dependencies.dart` | App | they join contexts |
| `base_controller.dart`, `connectivity_controller.dart`, `locale_controller.dart`, `app_config.dart`, `remote_config_service.dart`, `preferences_service.dart`, `error_mapper.dart`, `supabase_provider.dart`, `timed_http_client.dart`, `file_download*.dart`, `connectivity_probe.dart`, `domain/result.dart`, `domain/app_error.dart`, `domain/app_env.dart`, `domain/build_info.dart`, `domain/feature_flags.dart`, `domain/client_origin.dart`, `domain/qr_png.dart`, `components/`, `design/` | Shared | no context meaning |
| `domain/consent_texts.dart`, `domain/roster_rules.dart`, `domain/staff_link_url.dart` | Teams | roster and declarations |
| `components/standings_table.dart`, `components/match_qr_code.dart`, `components/referee_avatar.dart`, `components/team_avatar.dart` | Shared | presentation only; they take plain values, no context type. A component that needs a context model moves to that context in its slice. |

A file that serves two contexts and cannot be split without a behaviour change stays in the context that owns the data, and the other uses it through the service. Such cases are listed in the slice's Backtrack.

### 7. Database and documents

- No migration. `supabase/CLAUDE.md` gains a table that maps each table and RPC group to its context.
- `docs/glossary.md` and `docs/context-map.md` (contexts, what each owns, the allowed directions) are new.
- The root `CLAUDE.md` ("Project Structure", "Architecture"), `agent_docs/architecture.md`, `test/CLAUDE.md` and the folder micro maps are rewritten for the new layout. Each context gets one `CLAUDE.md`; the maps of `lib/controllers/`, `lib/services/`, `lib/domain/` and `lib/pages/` are removed with their folders.
- `scripts/audit_claude_md.sh` and `scripts/loc_check.sh` work on any tree and need no change beyond what the moves require; the slice that removes the last type folder confirms it.
- The skill `.claude/skills/implement/SKILL.md` and the spec template (`specification/README.md`, "Architecture" rule and the `lib/` paths) are updated in the last slice.

### 8. How the move is done

- **Moves only.** `git mv`, then the import lines. No edit inside a class, no rename, no reformat beyond what `dart format` does to changed import blocks. A reviewer can check a slice with `git diff -M --stat` and a search for non-import changes.
- **One context per pull request,** tests moved in the same pull request. `flutter analyze` and `flutter test` are green after each.
- **Quiet window.** The moves touch most files, so every open feature branch would conflict. The regrouping runs after v0.10.0 is merged to `dev`, when no feature branch that touches `lib/` is open. The owner starts the window; the slices then run back to back. A branch opened during the window rebases after the last slice.
- **Imports** stay `package:` imports, so a move changes a path in one predictable place.
- **v0.11.0.** Its specs name paths in the layout of today with a note. When this release is done, each v0.11.0 slice uses the matching context folder; no respec is needed.

### 9. Slices

The ids are proposals; each gets its number when its file is written.

| Proposed id | Slice | Moves |
|---|---|---|
| S189 | Glossary, context map, import check in report mode, `lib/shared/` and `lib/app/` | shared and app files; the other type folders still exist |
| S190 | Accounts | auth, profile, account roles, admin |
| S191 | Competitions | leagues, entries, members, schedule, matches, results, standings, public pages |
| S192 | Teams | profiles, roster, links |
| S193 | Officiating | referees, proposals, approval |
| S194 | Statistics | access list |
| S195 | Close: old type folders gone, documents and micro maps rewritten, import check fails the build, spec template and implement skill updated | none |

Order: S189 first and S195 last; S190 to S194 in the order given, because later contexts use the services of earlier ones.

### 10. Risks

| Risk | Answer |
|---|---|
| Conflicts with open branches | the quiet window of section 8 |
| A hidden behaviour change in a "move" | moves only, checked by diff; tests untouched except paths |
| Competitions and teams depend on each other | allowed through services and models only; checked by the script |
| The structure is wrong for a later feature | folders are cheap to change; the glossary and the import rule are the lasting part |
| History is harder to follow | `git log --follow` works on moved files because content is unchanged |

## Files to create / change

| Path | Purpose |
|---|---|
| `specification/2027-01-02_0900-code-regrouped-by-context.md` | this record |
| `docs/decisions/0027-code-regrouped-by-context.md`, `docs/decisions/README.md` | owner decision, index |
| `specification/roadmap.md`, `specification/dependency-graph.md` | release v0.10.1, row and node S188 |
| `specification/2026-12-31_0900-team-management-design-record.md` | T30 points to S188 and decision 0027 |
| `scripts/check_specs.sh` | spec file names of any year (`20YY-`), not only 2026 |

## Service API

None (design record).

## Controller API

None (design record).

## l10n keys

None.

## Acceptance criteria

- [ ] Decision 0027 exists and is indexed.
- [ ] The owner approves the contexts (section 2), the layout (section 4), the import rules (section 5) and the mapping (section 6).
- [ ] The slices of section 9 exist as spec files and are registered in the roadmap and the dependency graph.
- [ ] `scripts/check_specs.sh` passes and accepts this file name.

## Tests to write

None (design record). S189 adds a test for the import check script; the moved tests are the regression net of every slice.

## Open questions

1. Is the release called v0.10.1? Default: yes, a release without a user-visible change, tagged like any other.
2. Does the dashboard belong to App? Default: yes, because it shows sections of every context; each section widget moves to its context when it needs that context's controller.
3. Are the slice specs S189 to S195 written now or when v0.10.0 is close to done? Default: when v0.10.0 is close to done, because the file lists must match the tree of that day.

## Done when

- [ ] The owner approves the record (status `Approved`).
- [ ] Acceptance criteria all checked; roadmap row and spec header status updated.
