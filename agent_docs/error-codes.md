# Error codes

How raw backend errors become `AppError` (`lib/domain/app_error.dart`) in `lib/services/error_mapper.dart`. Keep this table and the mapper in sync: a new mapped code means a new row here and a case in `test/services/error_mapper_test.dart`.

## Postgres / PostgREST (`PostgrestException.code`)

| Code | Meaning | `AppError` | Where it comes from |
|---|---|---|---|
| `23505` | `unique_violation`: a unique or primary key already exists | `Conflict(duplicateTeamName)` | Only primary keys today, the schema has NO unique constraint on team name (see TODO below) |
| `42501` | `insufficient_privilege`: RLS or grant rejected the statement | `Forbidden` | RLS policies, revoked grants |
| `42501`, message `league_start_date_locked` | the start date of a league that is no longer PLANNED (S132, guard trigger `leagues_guard_start_date`) | `Conflict(leagueStateForbidsStartDateChange)`, matched by message in `SupabaseLeagueService.updateStartDate` before the generic mapping | `leagues` start date guard |
| `42501`, message `match_rules_locked` | the match rules of a league or stage changed after a match in that scope started or finished (S158, triggers `leagues_guard_match_rules` and `league_stages_guard_match_rules`) | `Forbidden` | writes to `leagues.match_rules` and `league_stages.match_rules` |
| `P0001`, message `invalid_match_rules` | the rules object has an unsupported value of a known key or is not an object (S158, `valid_match_rules`) | `Conflict(businessRuleViolation)` | writes to `leagues.match_rules` and `league_stages.match_rules` |
| `PGRST116` | PostgREST: a single-row request (`.single()`) matched 0 or many rows | `NotFound` | `select ... .single()` on a missing id |
| `P0001` | `raise_exception`: PL/pgSQL `raise exception` with no custom SQLSTATE; the message is the text from the function | `Conflict(businessRuleViolation)` (server message dropped, never shown) | `validate_set_scores` (set score rules), `created_by`/`updated_by` audit triggers, other `raise exception` in migrations |
| message contains `row-level security` | RLS `with check` failure reported without a code | `Forbidden` | RLS policies |
| anything else | unexpected | `Unknown(cause)` | - |

## Supabase Auth (`AuthException.statusCode`)

| Status | `AppError` |
|---|---|
| 400, 422 | `Validation(message)` |
| 401 | `Unauthenticated` |
| PostgREST `PGRST301` or message `JWT expired` (S52) | `Unauthenticated`; the provider's `report` ends the session once (`SessionController.expire`) |
| 403 | `Forbidden` |
| other / missing | `Unknown(cause)` |

### Match result (S35, `SupabaseMatchService.submitResult` only)

Not mapped in `error_mapper.dart`: the service decides these before or around the write.

| Signal | `AppError` |
|---|---|
| Input fails the S34 checks (final score, set rules, tally vs final score) | `Validation` with field keys `homeScore`, `awayScore`, `setN` or `setScores`; no request is sent |
| Second entry of a FINISHED match: `guard_finished_result` raises P0001 with message `result_already_submitted` (S69), matched by message before the generic P0001 mapping | `Conflict(resultAlreadySubmitted)` (the database refuses it even with `allowOverwrite` true) |
| RPC `record_walkover` / `clear_walkover` (S160) raise P0001 `match_started`, `match_finished`, `not_a_walkover`, `next_match_has_referee` (a pending or confirmed referee on the next knockout match or the third place match), 22023 `invalid_winner`, `reason_required`, `reason_too_long`, 42501 `not_league_admin` / `not_league_owner` and the S151 locks `group_stage_locked` / `knockout_result_locked`; matched by message (`mapWalkoverRpcError`, also tested directly in `test/services/error_mapper_test.dart`) | `Conflict(matchAlreadyStarted)`, `Conflict(matchFinished)`, `Conflict(businessRuleViolation)` (`not_a_walkover` and the two locks), `Conflict(walkoverNextMatchAssigned)`, `Validation({winner: invalid})`, `Validation({reason: required / tooLong})`, `Forbidden` (the two 42501 role messages go through `mapError`) |
| Update matched no row (other league, unknown id, or hidden by RLS) | `NotFound` |
| `validate_set_scores` raises P0001 on the update | `Conflict(businessRuleViolation)` (mapper row above) |

### Result correction (S69, `SupabaseMatchService.correctResult`)

| Signal | `AppError` |
|---|---|
| Blank reason, or reason over 500 characters | `Validation` with field `reason` (`required`, `tooLong`); no request is sent |
| Missing set scores, or an input that fails the S34 checks | `Validation` (as above); no request is sent |
| Match of another league (scope check before the RPC) | `NotFound` |
| RPC `correct_match_result` raises `not_league_owner` (SQLSTATE 42501): admin, viewer, referee, stranger, anon | `Forbidden` (generic `42501` mapping) |
| RPC raises `correction_no_change` (P0001): the values are unchanged | `Conflict(businessRuleViolation)` (generic `P0001` row) |
| RPC raises `match_not_finished` (P0001) | `Conflict(businessRuleViolation)` |
| RPC raises `reason_required` or `reason_too_long` (SQLSTATE 22023) | `Unknown` (the client checks both first, so it is a bug report) |

### Finished match guards (S124, migration `20261214190000_finished_match_guards.sql`, no Dart caller)

No Dart code deletes a match, moves its teams or inserts a match with a result: the schedule goes through `generate_league_schedule` (SCHEDULED rows), and a league delete cascades. The codes reach the client only from a hand-written request, so they fall to the generic mappings.

| Signal | Generic `AppError` |
|---|---|
| `finished_match_protected` (P0001): delete of a FINISHED match by authenticated or anon | `Conflict(businessRuleViolation)` |
| `finished_match_teams_locked` (P0001): home or away team of a FINISHED match changed | `Conflict(businessRuleViolation)` |
| `result_not_pending` (P0001, S107 `approve_match_result` and `reject_match_result`: the proposal was already decided) | `Conflict(resultNotPending)` (`mapResultProposalRpcError`) |
| `invalid_reject_reason` (P0001, S107 `reject_match_result`: reason over 500 characters) | `Conflict(businessRuleViolation)` |
| `not_league_admin` (42501, S107 approval read and decisions, non owner or admin) | `Forbidden` (generic 42501 mapping) |
| `match_insert_not_scheduled` (P0001): insert of a match that is not SCHEDULED or carries a score or set list | `Conflict(businessRuleViolation)` |
| `match_league_immutable` (42501): `league_id` of a match changed | `Forbidden` |

### Tournament RPCs and locks (S151, migrations `20261231100200` and `20261231100300`, no Dart caller until S152)

The codes are the message of the exception; the service (S152) maps them by message. SQLSTATE 42501 is a refused state or permission, 23514 a refused input shape, P0002 a missing stage. Until S152 the mapper knows only some of them: `not_authenticated` is `Unauthenticated`, `stage_not_found` is `NotFound`, every other 42501 is the generic `Forbidden` and every other 23514 is `Unknown`. The trigger codes (`group_stage_locked`, `knockout_result_locked`, `knockout_result_invalid`, `stage_match_protected`) already reach today's result entry, correction and approval calls the same way.

| Message | SQLSTATE | Raised by | Meaning |
|---|---|---|---|
| `not_authenticated`, `not_league_admin` | 42501 | every S151 RPC | no caller, or not owner or admin of the league |
| `league_state_forbids_stage` | 42501 | `configure_stage`, `remove_stage`, `draw_groups`, `draw_seeding`, `generate_group_schedule`, `set_manual_ranks`, `generate_bracket`, `delete_bracket` | wrong league state or format (archived; not PLANNED, or for `configure_stage` of a tournament knockout stage not PLANNED or STARTED; the bracket exists; wrong format) |
| `stage_in_use` | 42501 | `remove_stage` | a match of the stage started or finished, the stage has a draw log, or it is the knockout stage of a tournament that is drawn or started |
| `stage_not_ready` | 42501 | `draw_groups`, `draw_seeding`, `generate_group_schedule`, `set_manual_ranks`, `generate_bracket`, `delete_bracket` | no knockout stage configured before a draw, groups or seeding not drawn, no playoff stage for the tie order, group matches not all FINISHED, the league is FINISHED, the bracket exists already or does not exist yet; trigger `guard_tournament_start`: a status change of a tournament (groups_knockout, knockout) from PLANNED before its first stage is drawn and its first matches exist (the S132 cron and the match trigger do not raise, they wait) |
| `already_drawn` | 42501 | `draw_groups`, `draw_seeding` | the stage has `drawn_at` |
| `draw_invitations_open` | 42501 | `draw_groups`, `draw_seeding` | the league has a pending or declined invitation entry (S150 decision D4) |
| `group_stage_locked` | 42501 | `set_manual_ranks`, `generate_league_schedule`, triggers `guard_tournament_results`, `guard_tournament_match_insert` | the bracket exists: no group result, regular season result, schedule (playoff) or client insert of a match without a stage (playoff), manual rank or playoff tie order can change |
| `knockout_result_locked` | 42501 | trigger `guard_tournament_results` | the match fed by this knockout result started or has a result |
| `knockout_started` | 42501 | `delete_bracket` | a knockout match started or has a result |
| `use_tournament_rpc` | 42501 | `generate_league_schedule`, trigger `guard_tournament_match_insert` | the league is a tournament (also: an API client inserted a match without a stage into a tournament) |
| `stage_match_protected` | 42501 | trigger `guard_stage_match_changes` | an API client deleted a stage match or changed its teams |
| `stage_not_found` | P0002 | `remove_stage` | the league has no stage of that kind |
| `stage_shape_invalid` | 23514 | `configure_stage`, `draw_groups` | unknown key, wrong type or range, settings that do not fit the kind or format; q or k that do not fit the (planned or drawn) group sizes |
| `groups_invalid` | 23514 | `draw_groups` | fewer than 4 or more than 64 teams, a group count the size rule refuses or above 16, seeded teams repeated, foreign or more than the groups |
| `seeding_invalid` | 23514 | `draw_seeding` | team count out of 4 to 64, protected teams repeated or foreign |
| `group_schedule_invalid` | 23514 | `generate_group_schedule` | a team outside the group, another league, a pair twice, a bad court or date |
| `ranks_invalid` | 23514 | `set_manual_ranks` | unknown scope, rank below 1, a team twice or not in the groups (scope group, cross) or not in the league (scope playoff), scope playoff in a tournament |
| `bracket_invalid` | 23514 | `generate_bracket` | not a full tree of 2^r, wrong links or sources (a round 2 side holds the winner source, or the source and team of the bye team of its round 1 bye feeder: the S148 shape), wrong teams, round 1 not in the drawn order at the standard seeding positions, playoff round 1 not at the standard positions `table:n`, a third place node for fewer than 4 teams in round 1 or missing for 4 or more (the exception detail names the reason) |
| `knockout_result_invalid` | 23514 | trigger `advance_knockout_winner` | a knockout match was finished without a winner (tie or missing score) |

### Playoff automation (S157, migrations `20261231110000` and `20261231110100`)

| Message | SQLSTATE | Raised by | `AppError` |
|---|---|---|---|
| `playoff_tie_blocks` | 42501 | `generate_playoff_bracket` (detail: the tied team ids as a JSON array) | `Conflict(businessRuleViolation)` (`mapTournamentRpcError`); decide the order with `set_manual_ranks` scope playoff, then call again |
| `stage_not_ready` | 42501 | `generate_playoff_bracket` only (it raises it when the internal `build_playoff_bracket` returns `{result: not_ready}`; the trigger treats `not_ready` as a no-op and logs nothing) | `Conflict(businessRuleViolation)`: no playoff stage with qualifiers, the bracket exists, the regular season is not over (a match is not FINISHED or there is none), fewer teams than N, not a league |
| `not_authenticated`, `not_league_admin` | 42501 | `generate_playoff_bracket`, `playoff_ranking` | `Unauthenticated`, `Forbidden` |
| `league_state_forbids_stage` | 42501 | `generate_playoff_bracket` | `Conflict(businessRuleViolation)` (archived league) |

The trigger `playoff_auto_generate` raises nothing for the expected outcomes (not ready, blocking tie are results of `build_playoff_bracket`; a tie notifies instead); an unexpected error fails the result entry. `playoff_ranking(league)` raises `not_authenticated` and `not_league_admin` only.

### Sign-up duplicate email (S13, `SupabaseAuthService.signUp` only)

Mapped in the service, not in `error_mapper.dart`, because only sign-up has this meaning.

| Signal | `AppError` |
|---|---|
| `AuthException.code == 'user_already_exists'`, or the message contains `already registered` (case-insensitive) | `Conflict(emailAlreadyRegistered)` |
| Success response whose `user.identities` is an EMPTY list (not null): obfuscated success when email confirmation is on | `Conflict(emailAlreadyRegistered)` |

The last row is unverified against the live project (S10 open question, see the S13 Backtrack).

### Referee live guard (S86, migration `20261208140000_referee_link_schema.sql`)

Raised by trigger `guard_live_match` on `matches` (client writes only; the referee RPCs set `app.referee_rpc = 'on'` transaction-locally and are exempt). Both use the default SQLSTATE `P0001`.

| Signal | Meaning | `AppError` today |
|---|---|---|
| `P0001`, message `match_is_live` | owner writes `status`, `home_score`, `away_score` or `set_scores` of a LIVE match (`started_at` set and status not FINISHED), or moves a started FINISHED referee match to another status (reopen). A FINISHED referee match can still be corrected by the owner, keeping FINISHED (decision 0002) | `Conflict(businessRuleViolation)` (generic `P0001` row, the message is dropped) |
| `P0001`, message `match_state_rpc_only` | client writes `started_at`, `started_by` or `stats_status`, at any time (also as an authenticated user calling `set_config('app.referee_rpc', 'on')`) | `Conflict(businessRuleViolation)` (same) |

The mapper does not yet tell these apart (it drops the server message). When the referee app slice maps them, add a case in `lib/services/error_mapper.dart` and a test.

### Referee RPCs (S86 A1b, migration `20261208150000_referee_link_rpcs.sql`)

Mapped by `mapRefereeRpcError` in `lib/services/error_mapper.dart` (S86 A2): the service reads `PostgrestException.message` first, then falls back to `mapError`. The table below is the mapping as implemented. Every row is a `raise exception` (SQLSTATE `P0001`) unless the Signal column says otherwise.

| Signal | Meaning | Proposed `AppError` |
|---|---|---|
| `42501`, message `not_authenticated` | RPC called without a user id (no session) | `Unauthenticated` (the mapper's `42501` row gives `Forbidden` today; the service checks the message first) |
| `42501`, message `not_league_owner` | owner-only RPC (`create_referee_invite`, `abort_live_match`) called by someone else | `Forbidden` |
| `42501`, message `not_match_referee` | referee RPC called by a user not assigned to the match | `Forbidden` |
| `42501` with no message (anon, no `execute` privilege) | the RPC is not granted to anon | `Forbidden` |
| JSON result `{"error":"invalid_or_expired_claim"}` (returned, NOT raised) | any invalid, expired, revoked, claimed or wrong token, or a match that does not exist | `Conflict(ConflictKind.claimInvalid)` (kind added in A2). GameGrid makes no claim call, so no GameGrid code reads this key yet; the referee app checks the `error` key |
| `P0001`, message `claim_rate_limited` | 5 failed claims by one user on one match within 10 minutes | `Conflict(claimRateLimited)` |
| `P0001`, message `match_already_has_referee` | a valid token, but another user is the active referee | `Conflict(matchAlreadyHasReferee)` |
| `P0001`, message `match_already_started` | `create_referee_invite` or `start_match` on a live match | `Conflict(businessRuleViolation)` (`matchAlreadyStarted`) |
| `P0001`, message `match_not_started` | `push_match_live`, `submit_match_result` or `abort_live_match` on a match that is not live | `Conflict(businessRuleViolation)` (`matchNotStarted`) |
| `P0001`, message `match_finished` | any referee write, `start_match`, `create_referee_invite` or `abort_live_match` on a finished match | `Conflict(businessRuleViolation)` (`matchFinished`) |
| `P0001`, message `invalid_live_payload` | `push_match_live` or `start_match` with an out-of-range, malformed or missing value, `completed_sets` whose length is neither `current_set - 1` nor (`current_set` when one side has 3 sets), or `p_rev` outside 0..1000000 (also a null `p_home_is_team_a`) | `Validation` (the app should never send it; treat as a bug report, `Unknown` is acceptable) |
| `P0001`, message `invalid_result` | `submit_match_result` with a null score or a null `set_scores` | `Validation` (fields `homeScore`, `awayScore`, `setScores`) |
| `P0001`, message `invalid_stats_status` | `set_match_stats_status` with a value other than `recording` or `available` | `Validation` |
| `P0001`, message `stats_status_window_closed` | statistics flag outside the live window and the 24 hours after the finish | `Conflict(businessRuleViolation)` (`statsWindowClosed`) |
| `P0001` from `validate_set_scores` | the final result breaks the set rules | `Conflict(businessRuleViolation)` (existing row) |
| `P0001`, message `match_is_live` / `match_state_rpc_only` | owner direct writes while live (A1a guard) | see the referee live guard section above |

All kinds above are in `lib/domain/app_error.dart`. Mapping is covered by `test/services/supabase_match_live_service_test.dart`.

### League member RPCs (S122, migration `20261214180000_league_member_rpcs.sql`)

The five RPCs share the codes 42501 and P0001, so `mapLeagueMemberRpcError` (`lib/services/error_mapper.dart`) reads the message first and falls back to `mapError`.

| Code, message | Meaning | AppError |
|---|---|---|
| `42501`, `not_league_owner` | add, change or remove by a non-owner | `Forbidden` |
| `42501`, `not_league_admin` | list by a viewer, stranger or anon | `Forbidden` |
| `42501`, `not_league_member` | leave by a non-member | `Forbidden` |
| `42501`, `owner_cannot_leave` | the owner leaves | `Forbidden` |
| `42501`, `role_not_grantable` | a role other than admin or viewer is granted | `Forbidden` |
| `42501`, `owner_row_locked` | change or remove of the owner row | `Conflict(ownerRowLocked)` |
| `42501`, `rate_limited` | 21st add by one owner in an hour (20 per hour) | `Conflict(rateLimited)` |
| result `user_not_found` (a returned row, not an error) | blank, unknown, unconfirmed, banned, deleted or ambiguous e-mail on add | `Conflict(userNotFound)` (`addByEmail` maps the result) |
| `P0002`, `member_not_found` | change or remove of a user who is not a member | `NotFound` |
| result `already_member` (a returned row, not an error) | add of a current member | `Conflict(alreadyMember)` (`addByEmail` maps the result) |
| result `added` (user_id set) | add succeeded | `Ok` |

The `userNotFound`, `alreadyMember`, `ownerRowLocked` and `rateLimited` kinds show the generic texts until S123 adds its own. `add_league_member_by_email` returns `user_not_found` and `already_member` as results, not errors, so the attempt's count row commits and every attempt past the owner and role checks counts toward the rate limit (see the S122 Backtrack).

### Team profiles (S92, migration `20261216120000_team_profiles.sql`)

Mapped in `error_mapper.dart` (S96): the message is read first (`_namedConflict`), then the code. The services are `SupabaseTeamProfileService` and `SupabaseTeamRosterService`.

| Signal | Meaning | `AppError` |
|---|---|---|
| `P0001`, message `team_limit_reached` | a team is created (or a manager row added) while the user already manages `max_teams_per_manager` teams (`app_config`, default 3; every managed team counts). The whole create is rolled back | `Conflict(teamLimitReached)` |
| `42501`, message `last_team_owner` | the only owner of a team that still exists and whose account still exists tries to leave (delete own `team_managers` row). Cascades from a deleted team or account pass | `Conflict(lastTeamOwner)` |
| `42501`, message `team_declaration_immutable` or `team_creator_immutable` | an update of the declaration fields or of `created_by`; clients have no grant, only a trigger-level write reaches it | `Forbidden` (generic) |
| `42501`, message containing `row-level security` | insert with another user's `created_by` or with an unconfirmed e-mail | `Forbidden` |

### Team roster (S93, migration `20261217100000_team_people.sql`)

Mapped in `error_mapper.dart` (S96). The client checks the same rules first in `lib/domain/roster_rules.dart`, so a user normally sees the error before the write. Constraint names come in `PostgrestException.message` (SQLSTATE in `code`).

| Signal | Meaning | `AppError` |
|---|---|---|
| `23514`, constraint `team_people_player_fields`, `team_people_captain_is_player`, `team_people_roles_*`, and other check names (consent, name, age, height, jersey range) | a row rule is broken | `Unknown` (no kind yet; the roster rules show the problem before the write) |
| `22P02`, message names an enum (role, position, gender) | a value outside its enum | `Unknown` |
| `22P02`, message names `uuid` | a malformed person or team id | `NotFound` (`isInvalidUuid` in the roster service) |
| `23505`, constraint `team_people_jersey_unique` | the same jersey number twice in one team | `Conflict(duplicateJerseyNumber)` |
| `23505`, constraint `team_people_one_captain` | a second captain in one team | `Conflict(duplicateCaptain)` |
| `P0001`, message `team_roster_full` | the 41st person of a team (cap 40, also for one multi-row insert) | `Conflict(teamRosterFull)` |
| `42501`, message `team_profile_immutable` | a change of `team_profile_id` of a roster row | `Forbidden` (generic) |
| `42501`, message containing `row-level security` | insert or update of a roster of a team the caller does not manage | `Forbidden` |
| `42501`, message `permission denied` | a client writes `public_consent_by`, `id`, `created_at` or `updated_at`, or reads with no privilege (anon) | `Forbidden` |

### Team links (S94, migration `20261217110000_team_links.sql`)

The five RPCs raise with the code shown. The mapping is in `error_mapper.dart` (S96; the five link kinds S98). The service is `SupabaseTeamLinkService` (S98): it reads the RPC answer as a list of one row or a single object.

| Code, message | Meaning | `AppError` |
|---|---|---|
| `42501`, `not_league_admin` | request or revoke by a viewer, stranger or other user; the entry is not visible to them | `Forbidden` |
| `42501`, `not_team_manager` | respond to a request by a user who does not manage the profile | `Forbidden` |
| `42501`, `not_allowed` | unlink by someone who is neither league owner or admin of the entry nor manager of the linked profile | `Forbidden` |
| `42501`, `not_authenticated` | an RPC call without a user id | `Unauthenticated` |
| `42501`, `team_profile_link_forbidden` | a client `update` of `teams.team_profile_id` (any role, the league owner too); only the RPCs and the profile delete cascade may change it | `Forbidden` |
| `P0001`, `team_already_linked` | request for an entry that is linked; accept when the entry was linked meanwhile (the request stays pending) | `Conflict(teamAlreadyLinked)` |
| `P0001`, `link_request_pending` | a second request for an entry with a pending request | `Conflict(linkRequestPending)` |
| `P0001`, `team_profile_not_found` | request for a profile id that does not exist | `Conflict(teamProfileNotFound)` |
| `P0001`, `link_request_not_pending` | respond, revoke of a request that is not pending | `Conflict(linkRequestNotPending)` |
| `P0001`, `team_not_linked` | unlink of an entry that is not linked | `Conflict(teamNotLinked)` |
| `P0002`, `team_not_found` | request, unlink for an entry id that does not exist | `NotFound` |
| `P0002`, `link_request_not_found` | respond, revoke for a request id that does not exist | `NotFound` |
| `22023`, `decision_required` | respond with a null decision | `Unknown` (the client always sends a boolean) |

### Team invitation entries (S140, migration `20261228120000_team_invitation_entry.sql`)

The entry RPC `add_team_with_link_request`, the renewal in `request_team_link` and the schedule raise these codes. The mapping is in `error_mapper.dart` (`_namedConflict`, by message, so the code does not matter). The service is `SupabaseTeamLinkService` (`addTeamWithLinkRequest`, `declinedForLeague`) and `SupabaseScheduleService`.

| Code, message | Meaning | `AppError` |
|---|---|---|
| `42501`, `not_league_admin` | add or renew by a viewer or stranger | `Forbidden` |
| `42501`, `league_not_planned` | add or renew in a league that is not PLANNED | `Conflict(leagueStateForbidsTeamChange)` |
| `P0001`, `team_name_required` | the trimmed name is empty | `Validation({name: required})` |
| `P0001`, `team_name_too_long` | the trimmed name is longer than 100 characters | `Validation({name: tooLong})` |
| `P0001`, `duplicate_team_name` | the name is already used in the league | `Conflict(duplicateTeamName)` |
| `P0001`, `team_profile_mismatch` | renew of a declined entry for another profile than its declined request | `Conflict(businessRuleViolation)` |
| `P0001`, `team_declined` | a schedule with a declined entry (the app leaves them out, so only a race reaches it) | `Conflict(businessRuleViolation)` |
| `P0002`, `league_not_found` | add for a league id that does not exist (unreachable for a non-member, who gets `not_league_admin`) | `NotFound` |

### League invitations in the app (S142, migration `20261228130000_league_invitations_in_app.sql`)

`respond_league_invitation(id, accept)` and `accept_league_invitation(token)` share one logic in the database, so their `{error: key}` values are the same kinds (`invitationConflictFor` in `error_mapper.dart`, read by `SupabaseInvitationAcceptService`). `my_league_invitations()` returns rows and no error key.

| Code or key | Meaning | `AppError` |
|---|---|---|
| `{error: declined}` | the invitation was declined (by the invitee in the app; the token path too) | `Conflict(invitationDeclined)` |
| `{error: email_not_confirmed}` | respond only: the account's e-mail is not confirmed (same rule as `my_league_invitations`) | `Conflict(invitationEmailNotConfirmed)` |
| `{error: not_found}` | respond only: no invitation with this id | `NotFound` (mapped in `SupabaseInvitationAcceptService.respond`, not in `invitationConflictFor`) |
| `{error: revoked}`, `already_accepted`, `expired`, `email_mismatch`, `invalid_token` | unchanged from S59 and S62 | `Conflict(invitation...)` as before |
| `42501`, `not_authenticated` | no session, from either RPC | `Unauthenticated` (`mapInvitationRpcError`) |
| `22023`, `decision_required` | respond with a null `accept` | `Unknown`. Unreachable from the app: the client always sends a boolean, so it is not given a kind |

### Statistics access (S112 client over S110, migration `20261222200000_my_statistics_grants.sql` for the two reads)

Mapped by `mapStatsAccessRpcError` and `statsGrantConflictFor` in `lib/services/error_mapper.dart`. The service is `SupabaseStatisticsAccessService`.

| Code, message | Meaning | `AppError` |
|---|---|---|
| `42501`, `not_authenticated` | an RPC call without a user id | `Unauthenticated` |
| `42501`, `not_allowed` | list, grant, revoke or the match list by someone who is not a manager, statistician or owner of the team (or a grantee who is not the grantee) | `Forbidden` (generic 42501 mapping) |
| `P0002`, `team_profile_not_found` / `grant_not_found` | grant of an unknown team, or revoke of an unknown grant | `NotFound` |
| `22023`, `email_required` | the grant got a blank address (the client trims and checks first) | `Unknown` (a bug report) |
| `P0001`, `match_not_for_team` | a one-match grant for a match of another team | `Conflict(businessRuleViolation)` (generic) |
| result `{"error": "user_not_found"}` (returned, NOT raised) | unknown, unconfirmed, banned or ambiguous e-mail | `Conflict(statsUserNotFound)` (text `statsAccessUserNotFound`) |
| result `{"error": "already_has_access"}` (returned, NOT raised) | the person is a manager or statistician of the team, or already holds the grant | `Conflict(statsAlreadyHasAccess)` (text `statsAccessAlreadyHasAccess`) |

### Referee app sign-in (contract v1, decision 0020; no Dart caller in this app)

The Supabase Auth `error_code` values the referee app maps (sign-in, `getUser` after account deletion, refresh) are listed and partly verified in `docs/referee-integration-guide.md` section 1a. That table is the shared reference for both apps; change it only with a new contract version.

### Admin panel (S143, decision 0024, migration `20261229100100_admin_panel.sql`)

Mapped by `mapAdminRpcError` (the message decides first, the rest goes to `mapError`).

| Code, message | Meaning | `AppError` |
|---|---|---|
| `42501`, `not_admin` | `admin_search_users`, `admin_set_user_role` or `admin_audit_entries` called without `platform_admin` | `Forbidden` |
| `P0001`, `role_not_assignable` | `admin_set_user_role` with `platform_admin`: the panel cannot grant or revoke it | `Conflict(roleNotAssignable)` (l10n `roleNotAssignable`) |
| `22023`, `invalid_argument` | a null user id, role or switch (a client bug) | `Unknown` |
| returned `no_user` | `admin_set_user_role` for an id that no longer exists | `NotFound` (mapped by the service) |

### Admin account actions (S144, decision 0024, migration `20261229110000_admin_account_actions.sql`)

The RPC `admin_update_full_name` is mapped by `mapAdminRpcError`; the Edge Function `admin-account` by `mapAdminAccountFunctionError` (the `error` key of the body decides first, then the status). Nothing from the body is shown to the user.

| Code, message or answer | Meaning | `AppError` |
|---|---|---|
| `42501`, `not_admin` | `admin_update_full_name` without `platform_admin` | `Forbidden` |
| `P0002`, `no_user` | `admin_update_full_name` for an id that does not exist or for the system and archive accounts | `NotFound` |
| `P0001`, `full_name_required` | the name is empty after trimming | `Validation({'fullName': 'required'})` |
| `P0001`, `full_name_too_long` | the name is over 100 characters | `Validation({'fullName': 'tooLong'})` |
| function 401 `missing_token`, `invalid_token` | no or a dead access token | `Unauthenticated` |
| function 403 `not_admin` | the caller is not a platform admin (checked before any service-role call) | `Forbidden` |
| function 404 `no_user` | the target account does not exist, or is the system or archive account | `NotFound` |
| function 400 `invalid_email` | the new e-mail does not look like one, or Auth refuses it (400 or 422 of the update) | `Validation({'email': 'invalid'})` |
| function 409 `same_email` | the new e-mail is the current one | `Conflict(sameEmail)` (l10n `adminSameEmail`) |
| function 409 `email_taken` | the new e-mail belongs to another account (found by `admin_email_in_use` before the update: the Auth update answers 500 for a duplicate) | `Conflict(emailTaken)` (l10n `adminEmailTaken`) |
| function 409 `no_email` | send_password_reset for an account without an e-mail | `Conflict(noEmail)` (l10n `adminNoEmail`) |
| function 429 `rate_limited` | more than 10 actions per admin per minute, or Auth refused the mail | `Conflict(rateLimited)` |
| function 400 `invalid_body`, 405, 500 `internal`, `not_configured` | a client bug or a server fault | `Unknown` |

## Transport

| Exception | `AppError` |
|---|---|
| `TimeoutException`, `SocketException`, `ClientException` (matched by `toString()` prefix, see mapper comment) | `Network` |
| `http.RequestAbortedException` (S52: a request past the 15 s `requestTimeout` in `TimedHttpClient`) | `Network` |
| `AuthRetryableFetchException` (S52: auth transport failure, timeout or 5xx) | `Network` |

### Referee assignment (S64, `assign_match_referee`, `unassign_match_referee`, S63 migration `20261222100000_referee_role_and_assignment_states.sql`)

Mapped by `mapMatchRefereeRpcError` in `lib/services/error_mapper.dart`: the message is read first, then `mapError`.

| Code, message | Meaning | `AppError` |
|---|---|---|
| `P0001`, `not_a_referee` | assign of a user without the referee role | `Conflict(notAReferee)` (text `refereeNotAReferee`) |
| `P0001`, `match_already_has_referee` | the match has an active (pending or confirmed) referee | `Conflict(matchAlreadyHasReferee)` (generic text) |
| `P0001`, `match_is_live` | unassign of a live match | `Conflict(matchIsLive)` (generic text) |
| `P0001`, `match_already_started` / `match_finished` | assign or unassign on a started or finished match | `Conflict(matchAlreadyStarted)` / `Conflict(matchFinished)` |
| `P0001`, `no_active_referee` | unassign with no active row | `Conflict(businessRuleViolation)` (generic) |
| `42501`, `not_league_admin` / `not_league_member` | owner-admin RPC by a viewer or stranger | `Forbidden` |

`list_league_match_referees` (migration `20261222120000_list_league_match_referees.sql`) raises `not_authenticated` and `not_league_member` (42501), mapped by `mapError`.

### Statistician link (S108 RPCs, S109 client; migration `20261222170000_statistician_role.sql`)

Mapped by `mapStaffLinkRpcError` in `lib/services/error_mapper.dart`: the raised message is read first, then `mapError`. The two returned values of `claim_staff_link` (not exceptions) go through `staffClaimConflictFor`. The service is `SupabaseTeamRosterService` (`link_staff_self`, `create_staff_link`, `claim_staff_link`, `unlink_staff`, `my_staff_links`).

| Code, message | Meaning | `AppError` |
|---|---|---|
| `42501`, `not_authenticated` | an RPC call without a user id | `Unauthenticated` |
| `42501`, `not_team_manager` | link, invite or create by a user who does not manage the team | `Forbidden` |
| `42501`, `not_allowed` | unlink by someone who is neither the linked account nor a manager of the team | `Forbidden` |
| `22023`, `declaration_version_required` | the declaration version is missing or empty (the app always sends `StatisticianDeclaration.version`) | `Unknown` (a bug report, no user text) |
| `P0002`, `person_not_found` | the entry does not exist or is not visible | `NotFound` |
| `P0001`, `not_a_statistician_entry` | link or invite of an entry without the statistician role | `Conflict(notAStatisticianEntry)` (`appErrorStaffNotStatistician`) |
| `P0001`, `already_linked` | the entry is linked, or the account already holds an entry of the team | `Conflict(staffAlreadyLinked)` (`appErrorStaffAlreadyLinked`) |
| `P0001`, `not_linked` | leave of an entry that is not linked | `Conflict(staffNotLinked)` (`appErrorStaffNotLinked`) |
| JSON `{"error": "invalid_or_expired_claim"}` (returned, NOT raised) | `claim_staff_link`: unknown, used, revoked or expired token, or an entry without the statistician role (attempt recorded) | `Conflict(claimInvalid)` (`staffLinkInvalid`), via `staffClaimConflictFor` |
| JSON `{"error": "rate_limited"}` (returned, NOT raised) | `claim_staff_link`: more than 5 failed attempts in 10 minutes (no new attempt recorded) | `Conflict(claimRateLimited)` (`staffLinkRateLimited`), via `staffClaimConflictFor` |
| `22P02`, message names `uuid` | a malformed person id | `NotFound` (`isInvalidUuid` in the roster service) |
| JSON `{"team_name": ...}` from `peek_staff_link` (S109 iteration 2, read-only, NOT raised) | the team name of a token, for the declaration; claims nothing and spends nothing | `Ok(team name)` (`peekStaffLink`) |
| JSON `{"error": "invalid_or_expired_claim"}` or `{"error": "rate_limited"}` from `peek_staff_link` | the same refusals as the claim, sharing its attempts bucket; a failed preview is recorded | `Conflict(claimInvalid)` / `Conflict(claimRateLimited)` (as above) |

## TODO

- `23505` maps by constraint name for the roster indexes (S96: `team_people_jersey_unique`, `team_people_one_captain`); every other unique violation is `duplicateTeamName`. A new unique index that needs its own kind goes into `_namedConflict` in `error_mapper.dart`, matched by name, not by code alone.
- `23514` (check violations) and `22P02` for enum labels stay `Unknown` (S96 left them: the client rules show the problem first, and a server message is never shown to users). Give them a kind only when a screen needs the text.
