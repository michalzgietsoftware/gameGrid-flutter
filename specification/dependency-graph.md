# Dependency graph

Arrows point from a spec to the specs that depend on it (`A --> B` = B needs A). Specs on the same *wave* have no dependency on each other and can be implemented in parallel by different agents (one PR each). Release boundaries are soft: a spec may start as soon as its own dependencies are merged. Generated from the `Depends on:` headers of the specs; `scripts/check_specs.sh` verifies that every spec appears here and in `roadmap.md`.

```mermaid
flowchart LR
  subgraph v0_1_0["v0.1.0 Foundation"]
    S01["S01 App shell, theme and responsive layout scaffold"]
    S73["S73 App branding and default team logo from the VolleyRef a"]
    S02["S02 Localisation EN + PL, locale controller, ARB sync test"]
    S03["S03 Supabase client bootstrap and environment config"]
    S72["S72 System users bootstrap and dev-only seed"]
    S04["S04 Result&lt;T&gt; and AppError types"]
    S05["S05 Service/fake pattern, dependency injection and widget-t"]
    S06["S06 go_router skeleton and route table"]
    S07["S07 Feedback components: snackbar service, loading, error, "]
    S08["S08 Feature flags (compile-time) and environment name"]
    S09["S09 CI: analyze, test, ARB check, web build"]
  end
  subgraph v0_1_1["v0.1.1 Foundation follow-ups"]
    S77["S77 Launcher icon and web favicon from the VolleyRef logo"]
    S78["S78 Foundation follow-ups: wiring, test gaps, avatar semantics"]
    S79["S79 Dev component gallery and mise run run-local"]
    S80["S80 Adopt the referee app design: palette, backdrop, component format"]
  end
  subgraph v0_1_2["v0.1.2 Version footer"]
    S81["S81 Version footer from the git tag"]
  end
  subgraph v0_2_0["v0.2.0 Auth & Profile"]
    S10["S10 AuthService and SessionController"]
    S11["S11 Route guard and auth redirects"]
    S12["S12 Login screen"]
    S13["S13 Register screen"]
    S14["S14 Reset password request screen"]
    S15["S15 Update password screen and auth callback / deep links"]
    S16["S16 Profile screen and change password"]
    S17["S17 Landing page, top bar and user menu"]
  end
  subgraph v0_3_0["v0.3.0 Leagues"]
    S18["S18 League model and LeagueService"]
    S19["S19 Dashboard: league list grouped by status"]
    S20["S20 Create league form"]
    S21["S21 League detail shell and tabs"]
    S22["S22 League lifecycle rules (pure Dart)"]
    S23["S23 Archive and delete league actions"]
    S82["S82 Demo data mise task for UI review"]
  end
  subgraph v0_4_0["v0.4.0 Teams & Schedule"]
    S25["S25 Team model and TeamService"]
    S26["S26 Teams tab: list and frozen states"]
    S27["S27 Team create / edit dialogs"]
    S28["S28 Delete team action"]
    S30["S30 Schedule generator (pure Dart port)"]
    S31["S31 Schedule generation service and controller"]
    S32["S32 Generate-schedule button and locked states"]
    S33["S33 Match model, MatchService (read) and Schedule tab list"]
    S83["S83 Schedule window: configurable dates and weekdays (pure Dart)"]
    S84["S84 Schedule options dialog and service wiring"]
  end
  subgraph v0_5_0["v0.5.0 Results & Standings"]
    S34["S34 Volleyball score validation (pure Dart port)"]
    S71["S71 Lifecycle trigger edge cases"]
    S70["S70 Match result audit log (trigger)"]
    S35["S35 Match result submission service"]
    S36["S36 Set-by-set result dialog"]
    S37["S37 Simple (score-only) result entry (optional)"]
    S38["S38 Standings calculation and sort (pure Dart)"]
    S39["S39 Standings controller and data source"]
    S40["S40 Standings tab table UI"]
    S41["S41 Standings refresh after results (revision-based)"]
  end
  subgraph v0_6_0["v0.6.0 Public pages"]
    S42["S42 Public match detail service and anonymous access"]
    S43["S43 Public match page"]
    S44["S44 Match QR code (owner only)"]
    S45["S45 Public league page: standings and schedule (NEW)"]
    S46["S46 VolleyRef privacy policy pages (EN / PL) (superseded)"]
    S67["S67 Static policy pages (HTML) for VolleyRef"]
    S47["S47 Public pages hosting and SEO: decision record"]
    S87["S87 League visibility: indicator and toggle"]
    S88["S88 Two QR codes on the match page: spectator and referee"]
  end
  subgraph v0_7_0["v0.7.0 Parity hardening (e2e, polish, cutover)"]
    S48["S48 End-to-end smoke tests on the web build"]
    S68["S68 Netlify edge function: per-page meta for link previews"]
    S49["S49 RLS and visibility integration tests against a real Sup"]
    S50["S50 Parity checklist and data verification"]
    S51["S51 Responsive layout and accessibility polish"]
    S52["S52 Error handling, offline and session-expiry behaviour"]
    S53["S53 Cutover: deployment, DNS, auth redirect URLs, rollback"]
    S85["S85 Referee app QR handoff and local run task"]
    S86["S86 GameGrid to VolleyRef link: referee QR, assignment, live"]
    S89["S89 Production hardening delta migration (legacy to baseline)"]
  end
  subgraph v0_7_1["v0.7.1 Branding and sharing"]
    S113["S113 App name GameGrid-volley and a top bar without the page title"]
    S114["S114 Policy pages in the look of the app"]
    S115["S115 Copy the public link of a league and of a match"]
    S116["S116 Download and print the QR codes"]
    S117["S117 Team logo from any HTTPS host (web)"]
  end
  subgraph v0_7_2["v0.7.2 UI polish"]
    S118["S118 League share toolbar and QR dialog"]
    S119["S119 Top bar brand without a hover or press effect"]
    S121["S121 Rename the product to SMYLE-volley (user-visible)"]
  end
  subgraph v0_8_0["v0.8.0 RBAC & invitations"]
    S24["S24 League version (optimistic concurrency) handling"]
    S54["S54 league_members table, enum and backfill"]
    S55["S55 Role helper SQL functions"]
    S56["S56 RLS policies rewrite on league_members"]
    S69["S69 One-time result entry and owner-only correction"]
    S57["S57 pgTAP tests for RLS and role helpers"]
    S58["S58 Flutter model and service for league members"]
    S59["S59 league_invitations table and policies"]
    S60["S60 Invite edge function and custom SMTP"]
    S61["S61 Members tab and role management UI"]
    S62["S62 Invitation acceptance flow"]
    S104["S104 Transactional email: outbox queue and worker"]
    S120["S120 Revoke TRUNCATE from the API roles"]
    S122["S122 League member management RPCs"]
    S123["S123 Members tab (existing users, without invitations)"]
    S124["S124 Guard finished matches against delete and team changes"]
    S125["S125 Email outbox payload retention (30 days)"]
    S126["S126 League name without control characters"]
    S127["S127 Deno tests for Supabase functions in CI"]
    S128["S128 Live check of the invitation flow"]
  end
  subgraph v0_8_1["v0.8.1 Teams core"]
    S90["S90 Teams and their managers: design record"]
    S91["S91 Remote config values in an app_config table"]
    S92["S92 Team profiles and team managers: schema, limit, RLS"]
    S93["S93 Team roster and staff: schema, constraints, RLS"]
    S94["S94 Team search RPC and league link requests"]
    S96["S96 Flutter models and services for team profiles"]
    S97["S97 My teams page and team editor"]
    S98["S98 League side: add team with search, link requests"]
    S132["S132 A league starts only when its start conditions are met"]
    S101["S101 GameGrid privacy policy pages and consent texts"]
    S131["S131 Tab bars without a background and a fixed profile rail"]
    S133["S133 League members (admin, viewer) can open the league page"]
    S135["S135 Test environment and the dev to test to master flow"]
  end
  subgraph v0_9_0["v0.9.0 Referee integration"]
    S63["S63 Referee role, assignment confirmation states and RLS"]
    S105["S105 Favourite referees per league and referee search"]
    S64["S64 Assign referee to match (UI)"]
    S65["S65 Referee result proposal and approval in GameGrid"]
    S106["S106 Referee assignment notifications, My refereeing page"]
    S107["S107 Result approval UI for referee proposals"]
    S75["S75 RPC my_assigned_matches for the referee app"]
    S76["S76 Supabase Auth configuration for the referee app clients"]
    S66["S66 Referee app integration contract and identity decision"]
    S108["S108 Statistician role from a team staff declaration"]
    S109["S109 Statistician link UI: declare, invite and accept"]
    S110["S110 VolleyRef match access and statistics intake"]
    S111["S111 VolleyRef contract update (assignments, approval, stats)"]
    S112["S112 Statistics access list UI"]
  end
  subgraph v0_9_1["v0.9.1 Team editor polish and account roles"]
    S136["S136 Staff list includes players with a staff role"]
    S137["S137 Account roles: schema, creation gates and backfill"]
    S138["S138 Account roles in the app: service, state and buttons"]
    S139["S139 Role-based dashboard"]
    S140["S140 Team invitation: cancel removes, decline marks"]
    S141["S141 Dashboard notifications section"]
    S142["S142 League invitations in the app"]
  end
  subgraph v0_9_2["v0.9.2 Admin panel"]
    S143["S143 Admin role, panel, user search and roles"]
    S144["S144 Admin account actions"]
    S162["S162 UI polish after the admin panel review"]
  end
  subgraph v0_9_3["v0.9.3 Polish after the v0.9.2 test"]
    S163["S163 Versioned web assets per deploy"]
    S164["S164 Result and form entry fixes"]
    S165["S165 Own team linked at once"]
    S166["S166 League page declutter"]
    S167["S167 Visual consistency"]
    S168["S168 Match page and profile layout"]
    S169["S169 Admin panel review fixes"]
    S170["S170 v0.9.1 review: backend docs gaps"]
    S171["S171 v0.9.1 review: guard tests and app fixes"]
  end
  subgraph v0_10_0["v0.10.0 Teams & managers"]
    S95["S95 Team visibility, seen state, public projection"]
    S99["S99 Claim link for a league entry: schema and RPCs"]
    S100["S100 Claim link UI: share and accept"]
    S102["S102 Public team page and the visibility notice"]
    S103["S103 Player photos: private bucket, consent gate"]
    S129["S129 Referee app integration (VolleyRef with the web app)"]
    S130["S130 Claim without an account: anonymous referee"]
    S134["S134 SMYLE account web flows for VolleyRef"]
    S145["S145 Tournaments and playoffs: design record"]
    S146["S146 Group sizes and draw options"]
    S147["S147 Group ranking and qualification"]
    S148["S148 Knockout bracket builder"]
    S149["S149 One-day timetable"]
    S150["S150 Tournament schema and RLS"]
    S151["S151 Tournament RPCs and advancement"]
    S152["S152 Tournament service and models"]
    S153["S153 Bracket view component"]
    S154["S154 Create tournament and group draw UI"]
    S155["S155 Tournament groups and bracket pages"]
    S156["S156 League playoff stage"]
    S157["S157 Playoff auto-generation in the database"]
    S158["S158 Match rules: schema and VolleyRef contract"]
    S159["S159 Match rules in the app"]
    S160["S160 Walkover result"]
    S161["S161 Redraw by league owner and draw log"]
  end
  subgraph v0_10_1["v0.10.1 Code structure"]
    S188["S188 App code regrouped by context: design record"]
  end
  subgraph v0_11_0["v0.11.0 Team management"]
    S172["S172 Team management: design record"]
    S173["S173 Team member links"]
    S174["S174 Team plan flag and seats"]
    S175["S175 Player notes: schema and RPCs"]
    S176["S176 Player notes UI"]
    S177["S177 Team member invitations UI"]
    S178["S178 Player and staff view"]
    S179["S179 VolleyRef team sync and event teams"]
    S180["S180 Statistics reports: storage"]
    S181["S181 Statistics reports UI"]
    S182["S182 Policies for team management"]
    S183["S183 Match squad: schema and RPCs"]
    S184["S184 Match squad UI"]
    S185["S185 Minor rule by checkbox only"]
    S186["S186 Friendly matches: schema"]
    S187["S187 Friendly matches UI"]
  end
  subgraph backlog["Backlog (deferred specs)"]
    S29["S29 Team logo upload to Supabase Storage (deferred)"]
  end
  S01 --> S02
  S01 --> S06
  S01 --> S07
  S01 --> S73
  S73 --> S77
  S73 --> S78
  S02 --> S07
  S02 --> S09
  S02 --> S78
  S03 --> S05
  S03 --> S08
  S03 --> S81
  S03 --> S10
  S04 --> S05
  S04 --> S07
  S04 --> S30
  S04 --> S34
  S05 --> S10
  S05 --> S18
  S05 --> S78
  S06 --> S79
  S07 --> S79
  S73 --> S79
  S78 --> S79
  S78 --> S81
  S01 --> S80
  S01 --> S81
  S07 --> S80
  S79 --> S80
  S06 --> S11
  S06 --> S43
  S06 --> S46
  S06 --> S47
  S06 --> S67
  S07 --> S12
  S07 --> S19
  S07 --> S21
  S07 --> S23
  S07 --> S28
  S07 --> S33
  S07 --> S40
  S07 --> S52
  S08 --> S19
  S08 --> S22
  S10 --> S11
  S10 --> S12
  S10 --> S15
  S10 --> S16
  S10 --> S18
  S10 --> S52
  S11 --> S12
  S11 --> S15
  S11 --> S17
  S11 --> S19
  S11 --> S42
  S11 --> S62
  S12 --> S13
  S12 --> S14
  S12 --> S16
  S14 --> S15
  S15 --> S53
  S16 --> S17
  S18 --> S19
  S18 --> S21
  S18 --> S22
  S18 --> S24
  S18 --> S25
  S18 --> S31
  S18 --> S58
  S19 --> S20
  S19 --> S21
  S19 --> S23
  S19 --> S82
  S79 --> S82
  S72 --> S82
  S21 --> S26
  S21 --> S33
  S21 --> S40
  S21 --> S61
  S22 --> S23
  S22 --> S26
  S22 --> S32
  S23 --> S24
  S25 --> S26
  S25 --> S31
  S25 --> S33
  S25 --> S39
  S26 --> S27
  S26 --> S28
  S26 --> S32
  S27 --> S29
  S27 --> S51
  S30 --> S31
  S30 --> S83
  S31 --> S32
  S31 --> S49
  S31 --> S84
  S32 --> S84
  S83 --> S84
  S33 --> S35
  S33 --> S36
  S33 --> S39
  S33 --> S42
  S33 --> S64
  S34 --> S35
  S34 --> S38
  S34 --> S65
  S35 --> S36
  S35 --> S37
  S35 --> S65
  S35 --> S69
  S36 --> S37
  S36 --> S41
  S36 --> S48
  S36 --> S51
  S38 --> S39
  S39 --> S40
  S39 --> S49
  S40 --> S41
  S40 --> S45
  S40 --> S48
  S40 --> S51
  S42 --> S43
  S42 --> S45
  S42 --> S49
  S43 --> S44
  S43 --> S48
  S43 --> S68
  S44 --> S66
  S45 --> S68
  S47 --> S53
  S47 --> S68
  S48 --> S50
  S49 --> S50
  S50 --> S53
  S44 --> S85
  S45 --> S87
  S44 --> S88
  S43 --> S86
  S44 --> S86
  S86 --> S85
  S86 --> S129
  S85 --> S129
  S86 --> S130
  S76 --> S130
  S130 --> S129
  S13 --> S134
  S14 --> S134
  S15 --> S134
  S67 --> S134
  S97 --> S136
  S109 --> S136
  S63 --> S137
  S92 --> S137
  S108 --> S137
  S137 --> S138
  S64 --> S138
  S97 --> S138
  S138 --> S139
  S19 --> S139
  S106 --> S139
  S97 --> S139
  S94 --> S140
  S98 --> S140
  S132 --> S140
  S139 --> S141
  S98 --> S141
  S106 --> S141
  S141 --> S142
  S59 --> S142
  S62 --> S142
  S137 --> S143
  S138 --> S143
  S143 --> S144
  S134 --> S144
  S143 --> S162
  S144 --> S162
  S162 --> S163
  S162 --> S164
  S162 --> S165
  S162 --> S166
  S162 --> S167
  S166 --> S168
  S167 --> S168
  S144 --> S169
  S167 --> S169
  S140 --> S170
  S142 --> S171
  S168 --> S171
  S53 --> S54
  S54 --> S55
  S55 --> S56
  S56 --> S57
  S57 --> S120
  S56 --> S122
  S58 --> S122
  S122 --> S123
  S58 --> S123
  S123 --> S61
  S21 --> S123
  S69 --> S124
  S104 --> S125
  S60 --> S125
  S60 --> S126
  S60 --> S127
  S104 --> S127
  S60 --> S128
  S56 --> S58
  S56 --> S59
  S56 --> S63
  S56 --> S69
  S58 --> S61
  S58 --> S64
  S59 --> S60
  S59 --> S62
  S60 --> S61
  S60 --> S62
  S63 --> S64
  S63 --> S65
  S63 --> S75
  S65 --> S66
  S65 --> S75
  S65 --> S76
  S67 --> S53
  S68 --> S53
  S70 --> S35
  S70 --> S69
  S71 --> S35
  S72 --> S10
  S75 --> S66
  S76 --> S66
  S53 --> S89
  S49 --> S89
  S53 --> S91
  S90 --> S91
  S91 --> S92
  S92 --> S93
  S56 --> S94
  S92 --> S94
  S93 --> S95
  S94 --> S95
  S93 --> S96
  S91 --> S96
  S96 --> S97
  S94 --> S98
  S97 --> S98
  S58 --> S98
  S94 --> S99
  S99 --> S100
  S98 --> S100
  S11 --> S100
  S71 --> S132
  S22 --> S132
  S67 --> S101
  S90 --> S101
  S16 --> S131
  S123 --> S133
  S53 --> S135
  S58 --> S133
  S95 --> S102
  S97 --> S102
  S45 --> S102
  S101 --> S102
  S102 --> S103
  S53 --> S104
  S104 --> S60
  S104 --> S94
  S63 --> S105
  S105 --> S64
  S63 --> S106
  S104 --> S106
  S64 --> S106
  S69 --> S65
  S104 --> S65
  S65 --> S107
  S36 --> S107
  S93 --> S108
  S63 --> S108
  S94 --> S108
  S108 --> S109
  S97 --> S109
  S108 --> S110
  S65 --> S110
  S66 --> S111
  S63 --> S111
  S75 --> S111
  S110 --> S111
  S110 --> S112
  S109 --> S112
  S17 --> S113
  S51 --> S113
  S67 --> S114
  S73 --> S114
  S113 --> S114
  S45 --> S115
  S87 --> S115
  S88 --> S115
  S88 --> S116
  S115 --> S116
  S115 --> S118
  S116 --> S118
  S113 --> S119
  S113 --> S121
  S114 --> S121
  S116 --> S121
  S73 --> S117
  S26 --> S117
  S27 --> S117
  S30 --> S145
  S38 --> S145
  S132 --> S145
  S90 --> S172
  S91 --> S172
  S93 --> S172
  S97 --> S172
  S101 --> S172
  S103 --> S172
  S108 --> S172
  S110 --> S172
  S139 --> S172
  S150 --> S172
  S172 --> S173
  S108 --> S173
  S93 --> S173
  S172 --> S174
  S91 --> S174
  S108 --> S174
  S172 --> S175
  S173 --> S175
  S174 --> S175
  S172 --> S176
  S175 --> S176
  S97 --> S176
  S172 --> S177
  S173 --> S177
  S109 --> S177
  S176 --> S177
  S172 --> S178
  S176 --> S178
  S177 --> S178
  S139 --> S178
  S141 --> S178
  S172 --> S179
  S173 --> S179
  S174 --> S179
  S150 --> S179
  S111 --> S179
  S172 --> S180
  S103 --> S180
  S110 --> S180
  S173 --> S180
  S174 --> S180
  S175 --> S180
  S172 --> S181
  S180 --> S181
  S178 --> S181
  S172 --> S182
  S101 --> S182
  S172 --> S183
  S173 --> S183
  S179 --> S183
  S172 --> S184
  S183 --> S184
  S97 --> S184
  S172 --> S185
  S93 --> S185
  S172 --> S186
  S183 --> S186
  S174 --> S186
  S158 --> S186
  S150 --> S186
  S94 --> S186
  S172 --> S187
  S186 --> S187
  S184 --> S187
  S145 --> S146
  S38 --> S147
  S145 --> S147
  S146 --> S147
  S145 --> S148
  S147 --> S148
  S30 --> S149
  S145 --> S149
  S148 --> S149
  S56 --> S150
  S132 --> S150
  S145 --> S150
  S71 --> S151
  S69 --> S151
  S65 --> S151
  S124 --> S151
  S150 --> S151
  S146 --> S152
  S147 --> S152
  S148 --> S152
  S149 --> S152
  S151 --> S152
  S73 --> S153
  S79 --> S153
  S148 --> S153
  S20 --> S154
  S152 --> S154
  S39 --> S155
  S45 --> S155
  S153 --> S155
  S154 --> S155
  S83 --> S156
  S155 --> S156
  S69 --> S158
  S65 --> S158
  S86 --> S158
  S111 --> S158
  S150 --> S158
  S38 --> S159
  S158 --> S159
  S152 --> S159
  S159 --> S154
  S104 --> S157
  S141 --> S157
  S147 --> S157
  S148 --> S157
  S151 --> S157
  S157 --> S156
  S69 --> S160
  S158 --> S160
  S151 --> S160
  S160 --> S155
  S151 --> S161
  S155 --> S161
```

## Waves (parallelisable groups)

Wave = longest dependency chain length to reach the spec. All specs in one wave can run in parallel.

| Wave | Specs |
|---|---|
| 0 | S01 (v0.1.0), S03 (v0.1.0), S04 (v0.1.0), S70 (v0.5.0), S71 (v0.5.0), S72 (v0.1.0), S90 (v0.8.1), S188 (v0.10.1) |
| 1 | S02 (v0.1.0), S05 (v0.1.0), S06 (v0.1.0), S08 (v0.1.0), S30 (v0.4.0), S34 (v0.5.0), S73 (v0.1.0) |
| 2 | S07 (v0.1.0), S09 (v0.1.0), S10 (v0.2.0), S38 (v0.5.0), S46 (v0.6.0), S47 (v0.6.0), S67 (v0.6.0), S77 (v0.1.1), S78 (v0.1.1), S83 (v0.4.0) |
| 3 | S11 (v0.2.0), S18 (v0.3.0), S52 (v0.7.0), S79 (v0.1.1), S81 (v0.1.2), S101 (v0.8.1) |
| 4 | S12 (v0.2.0), S19 (v0.3.0), S22 (v0.3.0), S25 (v0.4.0), S80 (v0.1.1) |
| 5 | S13 (v0.2.0), S14 (v0.2.0), S16 (v0.2.0), S20 (v0.3.0), S21 (v0.3.0), S23 (v0.3.0), S31 (v0.4.0), S82 (v0.3.0), S132 (v0.8.1) |
| 6 | S15 (v0.2.0), S17 (v0.2.0), S24 (v0.8.0), S26 (v0.4.0), S33 (v0.4.0), S131 (v0.8.1), S145 (v0.10.0) |
| 7 | S27 (v0.4.0), S28 (v0.4.0), S32 (v0.4.0), S35 (v0.5.0), S39 (v0.5.0), S42 (v0.6.0), S146 (v0.10.0) |
| 8 | S29 (Backlog), S36 (v0.5.0), S40 (v0.5.0), S43 (v0.6.0), S49 (v0.7.0), S84 (v0.4.0), S117 (v0.7.1), S147 (v0.10.0) |
| 9 | S37 (v0.5.0), S41 (v0.5.0), S44 (v0.6.0), S45 (v0.6.0), S48 (v0.7.0), S51 (v0.7.0), S148 (v0.10.0) |
| 10 | S50 (v0.7.0), S68 (v0.7.0), S86 (v0.7.0), S87 (v0.6.0), S88 (v0.6.0), S113 (v0.7.1), S149 (v0.10.0), S153 (v0.10.0) |
| 11 | S53 (v0.7.0), S85 (v0.7.0), S114 (v0.7.1), S115 (v0.7.1), S119 (v0.7.2) |
| 12 | S54 (v0.8.0), S89 (v0.7.0), S91 (v0.8.1), S104 (v0.8.0), S116 (v0.7.1) |
| 13 | S55 (v0.8.0), S92 (v0.8.1), S118 (v0.7.2), S121 (v0.7.2) |
| 14 | S56 (v0.8.0), S93 (v0.8.1) |
| 15 | S122 (v0.8.0), S57 (v0.8.0), S58 (v0.8.0), S59 (v0.8.0), S63 (v0.9.0), S69 (v0.8.0), S94 (v0.8.1), S96 (v0.8.1), S150 (v0.10.0) |
| 16 | S123 (v0.8.0), S124 (v0.8.0), S120 (v0.8.0), S60 (v0.8.0), S65 (v0.9.0), S95 (v0.10.0), S97 (v0.8.1), S99 (v0.10.0), S105 (v0.9.0), S108 (v0.9.0) |
| 17 | S133 (v0.8.1), S61 (v0.8.0), S62 (v0.8.0), S64 (v0.9.0), S75 (v0.9.0), S76 (v0.9.0), S98 (v0.8.1), S102 (v0.10.0), S107 (v0.9.0), S109 (v0.9.0), S110 (v0.9.0), S137 (v0.9.1), S151 (v0.10.0) |
| 18 | S66 (v0.9.0), S100 (v0.10.0), S103 (v0.10.0), S106 (v0.9.0), S112 (v0.9.0), S136 (v0.9.1), S138 (v0.9.1), S140 (v0.9.1), S152 (v0.10.0) |
| 19 | S111 (v0.9.0), S139 (v0.9.1), S143 (v0.9.2), S170 (v0.9.3) |
| 20 | S141 (v0.9.1), S144 (v0.9.2), S158 (v0.10.0), S172 (v0.11.0) |
| 21 | S142 (v0.9.1), S162 (v0.9.2), S157 (v0.10.0), S159 (v0.10.0), S160 (v0.10.0), S173 (v0.11.0), S174 (v0.11.0), S182 (v0.11.0), S185 (v0.11.0) |
| 22 | S154 (v0.10.0), S163 (v0.9.3), S164 (v0.9.3), S165 (v0.9.3), S166 (v0.9.3), S167 (v0.9.3), S175 (v0.11.0), S179 (v0.11.0) |
| 23 | S155 (v0.10.0), S168 (v0.9.3), S169 (v0.9.3), S176 (v0.11.0), S180 (v0.11.0), S183 (v0.11.0) |
| 24 | S156 (v0.10.0), S161 (v0.10.0), S171 (v0.9.3), S177 (v0.11.0), S184 (v0.11.0), S186 (v0.11.0) |
| 25 | S178 (v0.11.0), S187 (v0.11.0) |
| 26 | S181 (v0.11.0) |

## Critical path (migration)

S03 -> S05 -> S10 -> S18 -> S19 -> S21 -> S33 -> S35 -> S36 -> S48 -> S50 -> S53

## Notes

- S01-S09, S72 and S73 have no feature dependencies: start there; S01, S03, S04 can start immediately in parallel.
- After S05 + S10 + S11 land, leagues (S18-S23), and after S18/S25, teams and schedule domain work (S30, S34, S38 are pure Dart with no Supabase and can start right after S04).
- S30 (schedule domain), S34 (scoring domain) and S38 (standings domain) are pure-Dart and can be done in parallel with all UI work.
- Backend specs (S70, S71, S72) are small migrations with pgTAP tests; S70 and S71 must land before S35 is released, S72 before S10.
- S47 is the decision record for public pages (Flutter Web + Netlify edge meta + static policy pages): it spawned S67 (static policy pages, supersedes S46) and S68 (edge meta injection); S53 (cutover) needs both.
- S29 (logo upload) is deferred to the Backlog; S73 provides the default team avatar meanwhile. S41 keeps only the revision-based refresh.
- S24 (version handling) moved to v0.8.0; v0.8.0 and v0.9.0 start only after S53 (cutover).
- v0.8.1 (S90-S94, S96-S98, S101, teams core) and v0.10.0 (S95, S99, S100, S102, S103): S91, S92, S93, S96, S97 and S101 do not touch league tables and can start right after the cutover, in parallel with v0.8.0; S94 and everything after it wait for S56 (`has_league_role`), S98 also for S58.
- v0.9.0 additions of 2026-12-09: S104 (email outbox, v0.8.0) feeds S60, S65, S94 and S106. The statistician specs S108-S112 build on v0.8.1 (S93, S94, S97, S98), which comes before v0.9.0.
- v0.10.0 tournaments (S145-S159): S146-S149 and S153 are pure Dart or presentation and can start now (S145 approved 2026-12-29); S150 waits for S56; S151 also for S65, S69 and S124; S158 (match rules, VolleyRef contract) needs S150 and is coordinated with the refereeApp repo.
- S66 (v0.9.0) records the identity decision (referee app uses Supabase Auth only); the referee-app side is a Backlog thread, not a spec here. Decision 0020 (2026-12-17) supersedes it: this project is the SMYLE identity provider; S134 builds the web account flows the referee app links to.
