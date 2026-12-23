# lib/domain/ - pure Dart rules

**Responsibility:** business rules with no Flutter, no Supabase, no I/O: standings calculation (standings/), round-robin schedule generation, set / match score validation (scoring/).

## File map

```
result.dart    - sealed Result<T>: Ok<T> / Err<T>; when, map, valueOrNull
app_error.dart - sealed AppError: Unauthenticated, Forbidden, NotFound, Conflict(ConflictKind), Validation, Network, Unknown; enum ConflictKind
client_origin.dart - enum ClientOrigin {volleyref} (S134, decision 0020): queryKey `client`, brandName ("VolleyRef", not translated), parse(raw) (missing, empty or unknown -> null)
consent_texts.dart - TeamDeclaration.version (S97, `team-declaration-2027-01`, sent with a new team profile), StatisticianDeclaration.version (S109, `statistician-declaration-2027-01`, sent with a statistician link) and PublicConsentText.version (S97, `public-consent-2027-01`, sent with a granted consent); format YYYY-MM, bumped whenever the ARB text of the declaration or the consent changes (S101)
staff_link_url.dart - staffLinkUrl(siteUrl, token) -> `<siteUrl>/staff/claim#t=<token>` (S109, trailing slashes trimmed through siteBaseUrl; the token stays in the fragment); staffClaimTokenFromFragment(fragment) -> the token of `t=` or null when it is not 16 to 128 base64url characters (the fragment is parsed here only, never logged); imports router/routes.dart (constant only)
roster_rules.dart - validatePerson(TeamPerson, others) -> RosterValidation (S96): one RosterRule per S93 constraint (names, alias, birth year, height, roles, player fields, captain, jersey range and uniqueness, one captain, consent fields); isMinor(p, threshold, currentYear) mirrors team_person_is_minor (S93); the form builds a draft TeamPerson before the first save
app_env.dart  - enum AppEnv { local, integration, prod } (parsed from ENV_NAME by services/app_config.dart)
feature_flags.dart - FeatureFlags: four compile-time flags; FeatureFlags.forEnv(AppEnv?) (null = unknown env = all off)
league_rules.dart - LeagueRules(flags) (S22, S23; canManageTeamLinksAsRole owner and admin, not blocked by the status, S98): pure, read-only lifecycle gating: canModifyTeams, canGenerateSchedule(league, teamCount), canEditStartDate and canEditStartDateAsRole (S132: PLANNED, not archived, owner and admin), startDateBlocker, canDelete (PLANNED and deleteLeague), canArchive (STARTED/FINISHED and lifecycle); canEnterResults (S36: not archived); deleteBlocker / archiveBlocker / teamChangeBlocker return the ConflictKind for a state conflict or null (flags never produce a conflict); the *Status overloads (canDeleteStatus, canArchiveStatus, deleteBlockerForStatus, archiveBlockerForStatus) take a LeagueStatus for list rows (S23); role-aware overloads (S58) take the caller's LeagueRole? (null = non-member) and add the role check to the state rule: canDeleteAsRole and canArchiveAsRole (owner only), canManageOwnersAsRole (owner only), canModifyTeamsAsRole, canGenerateScheduleAsRole and canEnterResultsAsRole (owner and admin), canCorrectResultAsRole (S69, owner only), canViewMembersAsRole (S123, owner and admin), canManageMembersAsRole (S123, owner only); viewer and non-member get false
start_readiness.dart - StartReadiness(planned, teamCount, hasSchedule, startDateReached, minTeams = 4): isWaiting = PLANNED and start date reached and not (4 teams and a schedule) (S132); built by LeagueRules.startReadiness(league, {teamCount, hasSchedule, now}); LeagueRules.minTeams (4) is the one Dart source of the team minimum
validators/league_validators.dart - LeagueValidators (S20, S126, S132): startDate(day, {now}) is the day rule (today or later), shared with the start date edit; createLeague(CreateLeagueDraft, {now}) -> CreateLeagueErrors (name required after trim, <= 100 chars, and no control character U+0000-U+001F / U+007F checked on the raw value (`LeagueValidators.controlCharacter`); season required after trim and <= 100 chars; start date required and not before today by calendar day; LeagueFieldCode {required, tooLong, controlCharacter, startDatePast}); leagueStartInstant(day) = that day at 18:00 local (Q-04, sent as UTC ISO)
validators/team_validators.dart - TeamFieldCode {required, tooLong, duplicate, invalidUrl} (S27); validateTeamName(value) (trimmed, required, <= maxTeamNameLength = 100) and validateLogoUrl(value) (blank is valid, else an absolute http or https URI with a host); both return the code or null, duplicate is set by the server conflict, not here
validators/auth_validators.dart - AuthFieldError {emailRequired, emailInvalid, passwordRequired, currentPasswordRequired, passwordTooShort, confirmRequired, passwordsMismatch} and AuthValidators: email (zod email() rule), loginPassword (required, no min length, decision 0005), currentPassword (required, S16), password (register: required, then min 8), confirmPassword(password, confirm) (required, then equal); typed errors, pages map them to l10n
schedule/match_pair.dart - MatchPair {homeTeamId, awayTeamId}: immutable value object (S30)
schedule/round_robin.dart - generateDoubleRoundRobin, generateSingleRoundRobin (S30): circle method with a bye for odd counts, home/away flip by round parity, second leg swapped (legacy RULE-SCHEDULE); ArgumentError with the legacy messages
schedule/schedule_dates.dart - assignScheduledDates(matchCount, {startDate, required now}) (S30): UTC instants at 18:00 UTC, +7 days per match; future start = its UTC day, past start = next same UTC weekday (today allowed), no start = next Saturday (legacy RULE-DATES, Q-04)
schedule/schedule_window.dart - ScheduleWindow (S83): start/end day, playing weekdays, first match time, slot minutes; validateScheduleWindow -> sealed ScheduleWindowError (no weekdays, end before start, no candidate days, slot does not fit, too many matches with playing-day counts); planScheduleWindow -> ScheduleWindowPlan (dayCount, peak maxPerDay); assignMatchDates spreads the S30 order over playing days, local wall-clock times (Q-04 in UTC is replaced here)
schedule/schedule_options_window.dart - scheduleWindowOf(ScheduleOptions) (S84): the S83 window of the owner's options; pure
scoring/set_rules.dart - SetErrorCode (equalScores, belowTarget, leadTooSmall, deuceMustBeTwo, gap, bothRequired, afterFinished); validateSet(home, away, {isFifthSet}) -> SetErrorCode? (null = valid; 25 points, 15 in set 5, 2-point lead, deuce rule) (S34, legacy RULE-SETS)
scoring/set_draft.dart - SetDraft {home, away} (int?, null = empty field); fromText and parseScore (legacy parseInt: surrounding spaces, leading integer) (S34)
scoring/autofill.dart - autofill(SetDraft, setIndex) -> SetDraft: the empty side of a set with one side typed (target 25, 15 in set 5; typed >= target unchanged, < target-1 gets target, else typed + 2 capped at 99); maxSetScore = 99 (S36, legacy DLG-ADD-RESULT)
scoring/match_validation.dart - validateMatch(List<SetDraft>) -> MatchValidation {setErrors (first error per set index), formError (MatchFormError: tooFewSets, notFinished, countMismatch; only when there are no set errors), homeWins, awayWins, isValid} (S34, gaps, half-filled sets, afterFinished)
scoring/match_points.dart - isValidFinalScore(home, away) (3:0 to 0:3, RULE-SCORE); matchPoints({setsWon, setsLost}) (RULE-POINTS, ArgumentError with the legacy messages) (S34)
standings/standing_row.dart - StandingRow {teamId, teamName, played, wins, losses, points, setsWon, setsLost} (S38): setRatio (infinity when no set lost and some won, 0 when no sets, else the quotient), value equality, toString; no rank field (the rank is the position in the sorted list)
standings/compute_standings.dart - computeStandings(teams, matches) (S38, RULE-POINTS, API-STANDINGS without the view): FINISHED matches with both scores only, every team gets a row (left join), rows in team order; a side with an unknown team id gets no row; counted matches with an invalid final score are skipped and passed to the optional onInvalid callback (never thrown)
standings/sort_standings.dart - sortStandings(rows) (S38, RULE-SORT): points desc, setRatio desc, name asc case-insensitive (plain code-unit compare, Q-13); stable, returns a new list
match_display_status.dart - MatchDisplayStatus {scheduled, live, finished} and matchDisplayStatus(Match) (S86): FINISHED wins, SCHEDULED with startedAt is live; pure
match_public_url.dart - matchPublicUrl(siteUrl, matchId) (S88): `<siteUrl>/matches/<id>` via Routes.matchPath, trailing slashes trimmed; siteBaseUrl(siteUrl) (S86, shared trim); imports router/routes.dart (constants only), the one exception to the domain import rule
qr_png.dart - renderQrPng({data, caption, pixelSize = 1024}) -> Future<Uint8List> (S116): QrPainter from qr_flutter, EC level M and quiet zone 2 (constants qrErrorCorrectLevel, qrQuietZoneModules, shared with MatchQrCode), white background, caption under the code wrapped to the width (font shrinks to at most two lines); qrFileName(name) -> `smyle-<kebab>-qr.png` (Polish letters folded, empty -> `league`). The ONLY file in domain that imports Flutter (dart:ui, TextPainter from flutter/painting, qr_flutter); black and white come from `lib/design/palette.dart` (AppPaletteFixed)
public_league_url.dart - publicLeagueUrl(siteUrl, leagueId) (S115): `<siteUrl>/public/leagues/<id>` via Routes.publicLeaguePath, same trailing-slash rule through siteBaseUrl; empty siteUrl gives a relative path (caller checks it).
match_qr_payload.dart - matchQrPayloadV1(MatchDetail) (S44, renamed S86, no longer shown): compact JSON, legacy key order, golden test kept; matchQrPayloadV2(siteUrl, matchId, token) (S86): `<siteUrl>/referee/<id>#t=<token>&v=2`, token base64url only else ArgumentError; refereeLinkPath constant
match_visibility.dart - canView(LeagueInfo, viewerId) (public league, or the owner) and isOwner(LeagueInfo, viewerId) (S42): a signed-out viewer (null) is never the owner; a private league for others is NotFound in the service, never Forbidden
result_policy.dart - kAllowResultOverwrite = false (decision 0002; S69, v0.8.0: a result is entered once, the database refuses a second entry); the default of MatchService.submitResult reads it (S35)
build_info.dart - BuildInfo(version, envName): parses the `git describe` string (tag, commitsAhead, shortSha, dirty) and the footer label; `unknown` when empty
```

## Who calls whom

Controllers -> domain. Domain imports only `dart:*`, `lib/models/` and sibling domain files. `Result` and `AppError` are the shared vocabulary; services and controllers import them from here. `league_rules.dart` depends on `lib/models/league.dart` and `feature_flags.dart`. Nothing in domain imports `package:supabase_flutter`. `qr_png.dart` (S116) is the single exception: it imports `package:flutter/painting.dart`, `qr_flutter` and `dart:ui` for the PNG render, and `lib/design/palette.dart` for the two fixed colours; no other domain file may import Flutter.

## Invariants

- Pure functions / immutable value objects; deterministic (inject the clock or random source).
- The database also enforces key rules (constraints, RLS); domain code is for fast client feedback and display, never the only guard.
- Must stay 100% unit-testable without a widget tester.

## Where new behaviour goes

Any rule that can be expressed as input -> output without I/O. Add the test in test/domain in the same PR.

Size: soft limit ~400 LOC per file; split by rule family.
