# S86 GameGrid to VolleyRef link: referee QR, assignment, live score and status

**Status:** Approved | **Release:** v0.7.0 Parity hardening | **ID:** S86

**Depends on:** `2026-12-06_1230-public-match-page.md`, `2026-12-06_1235-match-qr-code.md`

## TLDR

This spec owns the communication contract between GameGrid and the VolleyRef referee app (`/home/zgietmt/Documents/Development/refereeApp/`). The owner shows two QR codes on the match page: a public "follow the match" QR (always) and a referee QR (owner only, only before the match starts). The referee scans the referee QR, which opens VolleyRef through a universal link (web page with store links as fallback). VolleyRef checks the Supabase session (same Auth users as GameGrid), claims the match with a short-lived token (assignment), then starts the match, pushes the score and finishes it through narrow Postgres RPCs. VolleyRef talks to the SAME Supabase project directly with the anon key and the referee's JWT; there is no Edge Function and no service-role key in either app. The teams and players roster feature is a later follow-up (idea only, section "Follow-up").

## Goal

One end-to-end flow, agreed by both repos, with a data contract (QR, RPCs, tables, RLS) that is testable on the GameGrid side with pgTAP and described precisely enough for the separate VolleyRef change.

## Non-goals

- No change in the referee repo from this spec (section "VolleyRef side" only describes the work; it is its own spec and PR there).
- No league roles, invitations or `league_members` (v0.8.0); no referee management UI for admins (S64, v0.9.0).
- No teams and players roster fetch (follow-up idea below); no statistics sync (only a status flag, see "Statistics status").
- No result correction after finish (S69, v0.8.0); no push notifications; no live stream over Realtime beyond what the public page already reads (Realtime wiring on the web page is a separate decision, Q-S86-9).
- No service-role key in any app; no new Edge Function.

## Legacy behaviour reference

See [`docs/legacy/behaviour-inventory.md`](../docs/legacy/behaviour-inventory.md).

- SCR-MATCH QR (owner-only), `reference-code/qrcode.ts`, `MatchQRData`. NEW scope otherwise (owner request 2026-12-08); the legacy mobile API-key endpoint stays dead (decision 0010).

## What is true today (read-only inspection, 2026-12-08)

GameGrid (this repo):

- `lib/domain/match_qr_payload.dart` builds the v1 JSON `{"league_uuid","match_uuid","teams":{"home_team_id","away_team_id"}}`; `lib/components/match_qr_code.dart` renders it; S44 shows it to the owner. All ids in it are public (the public match page is readable by anyone), so it carries no secret.
- `matches` (`supabase/migrations/20260101000000_schema.sql`): `status match_status ('SCHEDULED','FINISHED')`, `home_score`, `away_score` (sets won), `set_scores jsonb`. The trigger `validate_set_scores` (`..._functions_triggers_views.sql`) requires a complete result (winner has 3 sets, scores consistent), so in-progress points cannot be stored in `set_scores`. `league_standings` counts `FINISHED` only. The trigger `update_league_status_from_matches` finishes a league when no `SCHEDULED` match remains.
- RLS on `matches` (`..._rls.sql`): owner (`leagues.user_id = auth.uid()`) has all writes; everyone sees matches of visible leagues. No referee concept exists. `20261208130000_match_result_log.sql` logs result changes by `auth.uid()`.
- `agent_docs/supabase-rls-rbac.md` and decision 0008: `referee` is scoped to ONE match through `match_referees`, not a league role.

Already specified in the next phase (v0.9.0), which this spec extends and partly pulls forward:

| Spec | What it already says | Relation to S86 |
|---|---|---|
| S66 `2026-12-06_1425-referee-app-integration-contract.md` (Approved) | Decision: VolleyRef signs in with Supabase Auth only (decision 0010); contract doc `docs/referee-app-contract.md`; golden QR test; the referee side is a Backlog thread | S86 keeps the identity decision as is and ADDS the content S66 left open: the QR v2 and its claim token, the match-start and live-score RPCs, status values, deep links, phasing. S66 stays the home of the contract DOCUMENT (S86 content is added to it when S66 is implemented) |
| S63 `2026-12-06_1410-match-referee-assignment-schema.md` | `match_referees(match_id, referee_user_id, assigned_by, assigned_at)`, `is_assigned_referee(match_id)`, unique `(match_id, referee_user_id)`, depends on S56 (v0.8.0 RBAC) | S86 creates this exact table early (same name and columns) with owner-based RLS; S63 later only swaps the owner predicate for the role helpers and adds admin |
| S65 `2026-12-06_1420-referee-result-submission.md` | RPC `submit_match_result(match_id, home_score, away_score, set_scores)`, security definer, no direct UPDATE for referees, write-once | S86 delivers this RPC with the same signature; S65 later adds admin/owner callers and the S69 correction rules |
| S75 `2026-12-06_1422-my-assigned-matches-rpc.md` | `my_assigned_matches()` | Stays in v0.9.0 (list screen). S86 does not need it: the referee reaches a match through the QR |
| S76 `2026-12-06_1423-auth-config-for-referee-app.md` | redirect URLs, deep-link scheme placeholder, JWT settings | S86 needs the referee scheme and the universal link domain values early; see "Auth configuration" |

Referee app (`/home/zgietmt/Documents/Development/refereeApp/`):

- Checked out on `master` at `0.3.0+46` (`pubspec.yaml`). The "v0.5.0" work is on its `dev` branch (live sharing: `specification/2026-11-27_1000b-live-match-sharing.md`, `lib/domain/sharing/`, `lib/services/firebase_share_gateway.dart`, `functions/src/share/`).
- That "live score" is the Firebase share: an anonymous Firebase uid creates a share through the callable `createShare`, writes a derived read model (`SharePayloadBuilder`: status `live`/`finished`, team names, `sets`, serving, levels `result`/`history`/`stats`/`playerStats`) to Firestore, a web viewer reads it by an unguessable id, and everything is purged 3 hours after the last update. It does NOT talk to Supabase, has no GameGrid match id, and is deliberately ephemeral. There is NO Supabase client, NO sign-in UI, NO QR scanner and NO deep link in the referee app (`pubspec.yaml` has no `supabase_flutter`, `mobile_scanner`, `app_links`; `AndroidManifest.xml` has only the launcher intent filter; Android id `io.github.aboshii.referee`).
- Consequence: the owner's premise "the score is already pushed to a GameGrid match by v0.5.0" is only partly true. What exists and is reusable is the pure-Dart state source (`ShareSource`/`ShareSourceSnapshot` in `lib/domain/sharing/share_source.dart`, the change detection `share_flush_scheduler.dart`, `share_publisher.dart` with revs and retry). The GameGrid sync is a NEW publisher behind the same port (see "VolleyRef side"). Recorded as Q-S86-2 for the owner to confirm.
- Referee mutating state lives in `lib/controllers/volleyball_match_controller.dart` (`startGame`, `startSet`, `addPointForTeamA/B`, `endMatchEarly`) and `MatchSnapshot` (`lib/models/match_snapshot.dart`: `aTeamScore`, `bTeamScore`, `aTeamSets`, `bTeamSets`, `setScores`, names). Team A/B can be swapped in the referee app (`swapCount`, `originalATeamName`), so the home/away mapping must be explicit in the payload (see "Home/away mapping").

## Scope: end-to-end sequence

```
Owner (GameGrid web/mobile)                 Referee phone (VolleyRef)                   Supabase
1. opens the match page
   QR 1 "follow" (always, bottom-left) --> public URL /matches/<match_uuid>
   QR 2 "referee" (owner, status SCHEDULED, not started)
      owner taps "Show referee QR" ------------------------------------------> rpc create_referee_invite(match_id) -> token (hash stored)
2.                                         scans QR 2 with any camera / VolleyRef scanner
                                           universal link https://<site>/referee/<match_uuid>#t=<token>
                                           - app installed: opens VolleyRef on that link
                                           - not installed: web fallback page (store links, "open in app")
3.                                         session check (supabase.auth.currentSession)
                                           none -> sign in (same GameGrid account), then back to the link
4.                                         rpc claim_match_referee(match_id, token) -----> validates token, inserts match_referees
                                           -> returns match header (teams, league, time) = the "assigned" screen
5.                                         referee starts the match in VolleyRef
                                           rpc start_match(match_id, home_is_team_a) ---> matches.started_at set, match_live row created
   GameGrid match page now shows "Live" (public page too)
6.                                         each point / set change
                                           rpc push_match_live(match_id, rev, live) ----> match_live upsert (rev must grow)
7.                                         match ends (VolleyRef "save match")
                                           rpc submit_match_result(match_id, home, away, set_scores) -> status FINISHED, match_live deleted
8.                                         (optional) rpc set_match_stats_status(match_id, 'available'|'none')
   GameGrid shows FINISHED result and, if flagged, "statistics available"
```

Steps 5 and "Starting a match in GameGrid happens at the same moment VolleyRef sends the match-started information" are one call: `start_match` is the only way a match becomes live; there is no separate start button in GameGrid for a referee-driven match (the owner keeps manual result entry, S35, for matches without a referee).

## Data contract

### 1. QR 1: follow the match (public)

Payload: the canonical public match URL `https://<SITE_URL>/matches/<match_uuid>` (the route already in `lib/router/app_router.dart`, `Routes.match`; its "URL contract" comment keeps `/matches/<uuid>` stable). No secret. Shown to the owner on every match page, every status, bottom-left, with the existing `MatchQrCode` widget. It replaces nothing: it is new.

### 2. QR 2: referee QR (owner only, not started)

Shown iff `isOwner && status == SCHEDULED && started_at is null`. After start or finish the referee QR is replaced by a hint text; the follow QR stays.

Payload version 2 is a URL, not JSON:

```
https://<SITE_URL>/referee/<match_uuid>#t=<token>&v=2
```

- `<match_uuid>`: the match id (public anyway).
- `t`: a random 128-bit claim token (base64url, 22 chars). In the fragment so it is never sent to the web server or logs; the fallback web page reads it client-side only to forward it into the app link.
- `v=2`: payload version. The referee app rejects unknown versions with a clear "update the app" message; GameGrid never changes the meaning of `v=2`, new versions use new numbers.
- Why a token: the v1 JSON contains only public ids. With v1 any signed-in user could assign themselves to any public match. The token proves the claimant saw the owner's screen.

Compatibility with v1 (`matchQrPayload`): the legacy JSON stays as `matchQrPayloadV1` with its golden test (S66 test vector) because the legacy contract says "do not change". It is no longer rendered on the match page. This supersedes S44's "payload must not change" for what is DISPLAYED; recorded as decision `docs/decisions/0015-referee-qr-v2-link-and-claim-token.md` (created by this spec) and in the S44 Backtrack. VolleyRef never shipped a v1 scanner, so no deployed client breaks (verified: no scanner in the referee repo). Q-S86-3 asks the owner to confirm dropping v1 from the screen.

Deep links: `https://<SITE_URL>/referee/*` is an Android App Link and an iOS Universal Link for VolleyRef. Needs `web/.well-known/assetlinks.json` and `apple-app-site-association` served by Netlify with correct headers (`netlify.toml`), the referee app's intent filter (`autoVerify`) and associated domain. The fallback page `web/referee/index.html` (plain HTML like `web/policies/`, no JavaScript beyond reading the fragment) shows "Open VolleyRef" (custom scheme `volleyref://referee/<match_uuid>?t=<token>` as a button), Play Store and App Store links (TODO values in `hitl-todo.md`) and a note that the code expires. The custom scheme is only a fallback for in-app browsers and is the same scheme S76 reserves for auth redirects.

### 3. Tables and columns (additive migration, new timestamped file)

No change to existing columns, to the `match_status` enum or to existing policies.

```sql
-- who referees which match (same shape as S63)
create table match_referees (
  match_id        uuid not null references matches(id) on delete cascade,
  referee_user_id uuid not null references auth.users(id) on delete cascade,
  assigned_by     uuid references auth.users(id) on delete set null, -- owner who issued the token; null for system
  assigned_at     timestamptz not null default now(),
  source          text not null default 'qr_claim' check (source in ('qr_claim','owner')),
  primary key (match_id, referee_user_id)
);

-- short-lived claim tokens (only the hash is stored)
create table match_referee_invites (
  id          uuid primary key default gen_random_uuid(),
  match_id    uuid not null references matches(id) on delete cascade,
  token_hash  bytea not null,                 -- sha256 of the token
  created_by  uuid not null references auth.users(id),
  created_at  timestamptz not null default now(),
  expires_at  timestamptz not null,
  revoked_at  timestamptz,
  claimed_by  uuid references auth.users(id),
  claimed_at  timestamptz
);

-- when a match was started and by whom (status enum is NOT touched)
alter table matches
  add column started_at timestamptz,
  add column started_by uuid references auth.users(id) on delete set null,
  add column stats_status text not null default 'none'
    check (stats_status in ('none','recording','available'));

-- live state of a match in progress; one row per live match
create table match_live (
  match_id       uuid primary key references matches(id) on delete cascade,
  rev            integer not null,            -- strictly increasing, rejects stale writes
  home_is_team_a boolean not null,            -- VolleyRef team A = GameGrid home when true
  current_set    smallint not null check (current_set between 1 and 5),
  home_points    smallint not null check (home_points between 0 and 99),
  away_points    smallint not null check (away_points between 0 and 99),
  home_sets      smallint not null check (home_sets between 0 and 3),
  away_sets      smallint not null check (away_sets between 0 and 3),
  completed_sets jsonb not null default '[]'::jsonb, -- [{"home":25,"away":20}, ...]
  serving        text check (serving in ('home','away')),
  updated_at     timestamptz not null default now(),
  updated_by     uuid references auth.users(id) on delete set null
);
```

Why `match_live` and `started_at` instead of a new `LIVE` enum value: `validate_set_scores` demands complete results, `league_standings` and `update_league_status_from_matches` assume two statuses, and `alter type ... add value` cannot be used in the same transaction. A separate table and a nullable column leave standings, the league lifecycle and all existing tests untouched. The derived display status is `scheduled` (`started_at is null`, `SCHEDULED`), `live` (`started_at is not null`, `SCHEDULED`), `finished` (`FINISHED`). Q-S86-4.

### 4. Status transitions

| From | To | Who | How |
|---|---|---|---|
| scheduled | live | assigned referee | `start_match` (sets `started_at`, creates `match_live`, rev 0). Fails if already started or finished |
| live | live | assigned referee | `push_match_live` with a higher `rev` |
| live | finished | assigned referee (or owner via S35) | `submit_match_result` (status `FINISHED`, scores, `set_scores`, deletes `match_live`); validated by the existing trigger |
| live | scheduled | owner only | `abort_live_match(match_id)`: clears `started_at`, deletes `match_live`, revokes referees (for a mistaken start). Logged |
| finished | any | owner only | S69 (v0.8.0), not here |

A finished match can never be started or pushed. The owner's existing direct UPDATE (S35) keeps working for matches without a referee; once `started_at` is set, a BEFORE UPDATE trigger rejects owner writes to `status`, `home_score`, `away_score`, `set_scores` except through `submit_match_result` or `abort_live_match`, so two writers cannot race (pgTAP covers it). Q-S86-5.

### 5. RPCs (the only write path for the referee)

All `security definer`, `set search_path = public`, `revoke all ... from public, anon`, `grant execute ... to authenticated`, body starts with an `auth.uid() is not null` check, and every function re-checks assignment itself (the table RLS is not relied on inside definer code). Errors use distinct SQLSTATE or messages mapped in `agent_docs/error-codes.md`.

| RPC | Caller | Effect |
|---|---|---|
| `create_referee_invite(p_match_id uuid) returns jsonb` `{token, expires_at}` | league owner | Requires `match.status = 'SCHEDULED' and started_at is null`. Revokes older open invites of the match, inserts a new one (TTL: until `scheduled_at + 6 h`, at most 24 h from now). Returns the plain token once |
| `claim_match_referee(p_match_id uuid, p_token text) returns jsonb` | any authenticated user | Hash-compares, requires not expired, not revoked, not claimed (single use), match not finished. Inserts `match_referees` and marks the invite claimed in one transaction. Returns match header `{match_id, league_id, league_name, scheduled_at, home:{id,name}, away:{id,name}, status}`. Idempotent for the same user. Max one active referee per match by default (Q-S86-6) |
| `start_match(p_match_id uuid, p_home_is_team_a boolean) returns jsonb` | assigned referee | See transitions; returns the live row |
| `push_match_live(p_match_id uuid, p_rev integer, p_live jsonb) returns jsonb` | assigned referee | Upserts `match_live` only when `p_rev > rev` (stale write returns the stored row and does not error, so a retry after reconnect is safe). Validates ranges and the shape of `completed_sets` server side |
| `submit_match_result(p_match_id uuid, p_home_score smallint, p_away_score smallint, p_set_scores jsonb)` | assigned referee | S65 signature. Write-once for referees. Deletes `match_live`. Sets `FINISHED` through the existing trigger chain so standings and league status update as today |
| `set_match_stats_status(p_match_id uuid, p_status text)` | assigned referee | `stats_status` to `recording` or `available`; only while live or within 24 h after finish |
| `abort_live_match(p_match_id uuid)` | league owner | See transitions |

Referees get NO table privileges on `matches`, `match_live`, `match_referees` or `match_referee_invites` beyond the SELECT policies below, and no direct INSERT/UPDATE/DELETE anywhere.

### 6. RLS

| Table | anon | authenticated non-owner | assigned referee | owner |
|---|---|---|---|---|
| `match_referees` | none | none | select own rows | select/delete rows of own league matches |
| `match_referee_invites` | none | none | none | none (no select: the hash is never read by clients; creation only through the RPC) |
| `match_live` | select if the league is visible (same predicate as `matches_select`) | same as anon | same | select (writes only through RPCs; no insert/update/delete policies) |
| `matches` (new columns) | as today (read) | as today | as today (read; assigned referee also reads a private-league match they are assigned to) | as today, plus the lock trigger |

A referee assigned in a private league may read that one match (and its teams and league header columns needed for display) through a narrow SELECT policy `matches_select_assigned` using `exists (select 1 from match_referees where match_id = matches.id and referee_user_id = auth.uid())`; no other table is opened. This is the S63 rule, early.

pgTAP (`supabase/tests/`, `supabase test db` in CI), minimum matrix: anon, authenticated stranger, owner of another league, assigned referee of match A attacking match B, expired / revoked / reused / wrong token, double start, push with a stale `rev`, push after finish, submit twice, owner write after start, abort, deleting a match or user cascades. A referee of match A must fail every write on match B (acceptance criterion).

### 7. Home/away mapping

VolleyRef calls its sides Team A and Team B and can swap them (`swapCount`). `start_match` takes `p_home_is_team_a` (default true from the header the claim returned: the referee app labels A = home at claim time) and `push_match_live` always sends `home_*`/`away_*` computed by the app from the CURRENT mapping, so a side swap or the tie-break swap never corrupts the stored home/away. Team NAMES typed in VolleyRef never overwrite GameGrid names.

### 8. Statistics status

The referee app tells GameGrid only a flag (`stats_status`), never statistics content, because VolleyRef statistics are premium, may contain player data and are shared through its own ephemeral Firebase link (3 h). GameGrid shows "Statistics available (shared by the referee)" only as a label. An optional `stats_url` (the Firebase viewer link) is Q-S86-7, default off.

### 9. Public page behaviour

The public match page (S43) reads `match_live` for status "Live" and the running score, with a polling refresh in v0.7.0 (every 10 s while live, pause when the tab is hidden). Supabase Realtime is deferred (Q-S86-9). Standings and the public league page keep counting finished matches only.

### 10. Auth configuration (pulls the needed part of S76 forward)

Same Supabase project, same Auth users, referee app uses only the anon key + user JWT (decision 0010). Needed for v0.7.0: the referee redirect scheme and the universal link host added to `supabase/config.toml` `additional_redirect_urls` (no wildcard on foreign hosts), documented in `docs/auth-redirect-urls.md`. Token lifetimes and the rest of S76 stay in v0.9.0. The referee app keeps Firebase for premium, Remote Config, Crashlytics and the live share (decision 0010 only replaces user identity); linking the Firebase share to the GameGrid match is out of scope (Q-S86-8).

## Security

- RLS is the boundary: every state change goes through an RPC that checks `auth.uid()` against `match_referees`; no client check is trusted; no service-role key in GameGrid or VolleyRef; only the publishable key ships.
- The claim token is the only secret: 128-bit random, stored as sha256, single use, expires, revocable, shown only to the owner who is signed in; the fragment placement keeps it out of server logs and `Referer`. Rate limit: `claim_match_referee` counts failed attempts per user per match in the function (5 per 10 minutes, then error) to stop guessing.
- Public ids in the follow QR and in the URL are not secrets; knowing a `match_uuid` gives no write access.
- A referee sees and writes only matches they are assigned to; a revoked or aborted assignment stops all writes at once (the RPCs re-check on every call, so a leaked or old JWT does not help).
- Live data is public by design (same as the public match page); it holds no personal data beyond what the match page already shows. Names of players are NOT part of this spec.
- Abuse: `push_match_live` is capped by `rev` ordering and range checks; Supabase API rate limits apply. `match_result_log` keeps recording changes, now with `changed_by` = the referee.

## VolleyRef side (separate spec and PR in the referee repo; described only)

1. Add `supabase_flutter`; `SUPABASE_URL`/`SUPABASE_ANON_KEY` via dart-define; a small `lib/services/gamegrid/` (gateway interface + Supabase implementation + fake) and an auth page (sign in with the GameGrid account; password reset reuses GameGrid). Firebase anonymous auth stays only for the Firebase share until Q-S86-8 is decided.
2. Deep link handling: `app_links` (or equivalent), Android intent filter with `autoVerify` for `https://<SITE_URL>/referee/`, iOS associated domains, parser for the v2 URL (rejects unknown `v`, malformed ids), plus an in-app "scan QR" button using `mobile_scanner` for users whose camera app does not open links (closes Q-S85-3).
3. Claim screen: shows match header from `claim_match_referee`, then offers "Start match here" which pre-fills team names (read only) and `p_home_is_team_a`.
4. A `GameGridPublisher` implementing the existing sharing port (`ShareSource`/`ShareSourceSnapshot`, `share_flush_scheduler.dart` change detection, rev counter, retry with backoff) that calls `start_match` on the first started set, `push_match_live` on score/set/serving change (debounced about 1 s, always flushed on set end and app background) and `submit_match_result` when the referee saves the finished match; an offline queue keeps only the LATEST live state (older ones are obsolete) and ALWAYS delivers the final result. Undo is just a normal push with a higher `rev`.
5. A visible sync state ("synced / offline, will send") and the rule that the local match is the source of truth: a failed push never blocks scoring.
6. `set_match_stats_status` when the referee starts and ends a Statistics session on the same match.
7. Store listing: camera permission copy (only if the in-app scanner ships), privacy policy and `web/policies/volleyref` update (S67 source) for the account and network use, Data Safety form. Release as a normal VolleyRef version (their own roadmap), not tied to the numbering here.

## Phased plan

| Phase | Release | Content | Needs |
|---|---|---|---|
| A (this spec, GameGrid) | v0.7.0 | Migration (tables, columns, RPCs, RLS, lock trigger), pgTAP; QR 1 and QR 2 UI, `matchQrPayloadV2`, fallback page, `.well-known` files; public page "Live" + score; decision record 0015; contract doc section | owner approval of Q-S86-1 (backend frozen rule), Netlify headers, store URLs TODO |
| B (VolleyRef repo) | VolleyRef next minor | Section "VolleyRef side" | phase A deployed to a hosted project; Q-S86-2 |
| C (S63/S64/S65/S66/S75/S76) | v0.8.0/v0.9.0 | Admin roles, referee management UI, list of assigned matches, auth tuning, correction rules; they build on the tables and RPCs of phase A instead of creating them (their specs get a Backtrack note when S86 is implemented) | v0.8.0 RBAC |
| D (follow-up idea, not designed) | later | Teams and players roster, see below | owner brainstorming |

### Follow-up spec idea: teams and players roster (not designed here)

Today a team is a name and a logo inside one league. The owner wants either (a) the league owner declares teams and optionally players (number, name, position) per league, or (b) teams live in a database managed by their own managers and are assigned to leagues (`team_manager` role, the older RBAC sketch in `agent_docs/supabase-rls-rbac.md`). VolleyRef would then fetch the roster of the claimed match (read RPC, e.g. `match_roster(match_id)` for the assigned referee only) so team names and players on court are prefilled. Open design points for that spec: ownership model (a vs b), privacy and minors (names of players are personal data; the VolleyRef share flag `share_player_names_enabled` and its declaration show the same concern), roster lock at match start, who may edit after start, mapping of VolleyRef `Player`/`MatchSnapshot` fields (number, position) and positions vocabulary (FIVB positions, spec `2026-05-19_1200-fivb-position-refactor.md` in the referee repo). Register as a Backlog row when the owner confirms; S86 keeps a nullable `roster` extension point out of the contract on purpose (no empty column now).

## Files to create / change (GameGrid, phase A)

| Path | Action | Purpose |
|---|---|---|
| `supabase/migrations/<ts>_referee_link.sql` | create | tables, columns, trigger, RPCs, RLS, grants (may be split in two migrations: schema then functions) |
| `supabase/tests/referee_link.test.sql`, `referee_link_rls.test.sql` | create | pgTAP matrix above |
| `lib/domain/match_qr_payload.dart` | change | add `matchQrPayloadV2(...)`, `matchFollowUrl(...)`; keep `matchQrPayloadV1` (rename of today's function, golden test kept) |
| `lib/models/match_live.dart`, `lib/models/referee_invite.dart` | create | plain data classes |
| `lib/services/match_live_service.dart`, `lib/services/supabase/supabase_match_live_service.dart` | create | read `match_live`; `createRefereeInvite`, `abortLiveMatch` (owner) |
| `lib/controllers/match_controller.dart` | change | live state, invite state, QR visibility rule, 10 s polling |
| `lib/pages/match/match_page.dart`, `lib/components/match_qr_code.dart` | change | two QR blocks (follow bottom-left, referee on demand), live badge and score |
| `lib/l10n/app_en.arb`, `lib/l10n/app_pl.arb` | change | keys below |
| `web/referee/index.html`, `web/.well-known/assetlinks.json`, `web/.well-known/apple-app-site-association` | create | fallback page and link association (TODO values) |
| `netlify.toml` | change | route `/referee/*` to the fallback page before the SPA redirect, headers for `.well-known` |
| `supabase/config.toml`, `docs/auth-redirect-urls.md` | change | redirect URLs (see section 10) |
| `docs/decisions/0015-referee-qr-v2-link-and-claim-token.md`, `docs/decisions/README.md` | create / change | owner decision record |
| `docs/referee-app-contract.md` | create (or change if S66 landed) | the contract for the other repo |
| `agent_docs/referee-app-handoff.md` | change | (owned by S85) link to the contract |
| folder `CLAUDE.md` files | change | lib/domain, lib/models, lib/services, lib/controllers, lib/pages, lib/components, supabase, test |

## Service API

```dart
abstract class MatchLiveService {
  /// Current live row of a started match, null when not live.
  Future<Result<MatchLive?>> getLive(String matchId);

  /// Owner only. Returns the plain claim token once.
  Future<Result<RefereeInvite>> createRefereeInvite(String matchId);

  /// Owner only: undo a mistaken start.
  Future<Result<void>> abortLiveMatch(String matchId);
}
```

(`start_match`, `push_match_live`, `claim_match_referee`, `submit_match_result` and `set_match_stats_status` are called by VolleyRef only; GameGrid has no Dart wrapper for them.)

## Controller API

`MatchController` (existing) gains: `ValueNotifier<MatchLive?> live`, `MatchDisplayStatus get displayStatus` (`scheduled`/`live`/`finished`), `bool get showRefereeQr` (`isOwner && displayStatus == scheduled`), `Future<void> showRefereeQrCode()` (creates the invite, exposes `RefereeInvite? invite` and `String? refereeQrData`), `void startLivePolling()` / `stopLivePolling()` (called by the page, cancelled in `dispose`).

## l10n keys

Add to BOTH `lib/l10n/app_en.arb` and `lib/l10n/app_pl.arb`, then `flutter gen-l10n`.

| Key | EN | PL |
|---|---|---|
| `matchFollowQrLabel` | Follow this match | Obserwuj ten mecz |
| `matchRefereeQrLabel` | QR code for the referee (VolleyRef) | Kod QR dla sędziego (VolleyRef) |
| `matchRefereeQrShow` | Show referee QR | Pokaż kod QR sędziego |
| `matchRefereeQrExpires` | The code expires at {time} | Kod wygasa o {time} |
| `matchRefereeQrStarted` | The match has started, the referee code is no longer needed | Mecz się rozpoczął, kod sędziego nie jest już potrzebny |
| `matchStatusLive` | Live | Na żywo |
| `matchLiveSet` | Set {number} | Set {number} |
| `matchLiveRefereeAssigned` | Referee assigned | Sędzia przypisany |
| `matchStatsAvailable` | Statistics available | Statystyki dostępne |
| `matchAbortLive` | Cancel live match | Anuluj mecz na żywo |
| `matchAbortLiveConfirm` | Return this match to scheduled? Live data is removed. | Przywrócić mecz do zaplanowanych? Dane na żywo zostaną usunięte. |

## Acceptance criteria

- [ ] The match page shows the follow QR to the owner in every status, bottom-left, encoding `https://<SITE_URL>/matches/<match_uuid>`; non-owners and anon see no QR.
- [ ] The referee QR is shown only to the owner and only while `status = SCHEDULED and started_at is null`; its payload is the v2 URL with a fresh token; after start it disappears.
- [ ] `matchQrPayloadV1` output is byte-identical to the S44 payload (golden test kept); `matchQrPayloadV2` has its own golden test and the fragment format `#t=<token>&v=2`.
- [ ] pgTAP: a user who is not assigned to match B cannot call `start_match`, `push_match_live`, `submit_match_result` or `set_match_stats_status` on B, and cannot read `match_referee_invites` at all.
- [ ] pgTAP: token is single use, expires, can be revoked, a wrong token never assigns, and a second token replaces the first open one.
- [ ] pgTAP: `start_match` twice fails, `push_match_live` with a stale `rev` does not change the row, nothing can be pushed after finish, the owner's direct UPDATE of the result is rejected while a match is live, `abort_live_match` restores `scheduled`.
- [ ] pgTAP: `league_standings` and the league status are unchanged by live matches; a finished match submitted by the referee updates both exactly as an owner entry does and is logged in `match_result_log` with the referee as `changed_by`.
- [ ] The public match page shows "Live" and the running score within 10 s of a push, and "Finished" after `submit_match_result`; private league matches stay hidden from anon (S49 matrix extended).
- [ ] A scan of the QR with the VolleyRef app not installed opens the fallback page with store links; with the app installed (after phase B) it opens the claim screen. Verified manually on one Android and one iOS device, recorded in `agent_docs/referee-app-handoff.md`.
- [ ] Contract document `docs/referee-app-contract.md` lists every RPC (signature, caller, errors), the QR v2 format, status values and the versioning rule (additive changes only inside `v=2`; breaking change = new `v`, old one supported for at least one VolleyRef release).
- [ ] No file in `lib/`, the referee repo or any migration contains a service-role key; no hardcoded user-facing strings.

## Tests to write

- `supabase/tests/referee_link.test.sql`, `supabase/tests/referee_link_rls.test.sql` (pgTAP, section 6 matrix).
- `test/domain/match_qr_payload_test.dart` (V1 golden, V2 golden, follow URL, token never in V1).
- `test/controllers/match_controller_live_test.dart` (display status, QR visibility rule, polling start/stop, invite creation, errors) with a fake `MatchLiveService`.
- `test/pages/match/match_page_qr_test.dart` (owner sees follow QR always and referee QR only when scheduled; anon sees none).
- `test/services/supabase_match_live_service_test.dart` (mapping of RPC errors to `AppError`).
- `test/contract/referee_link_contract_test.dart` (shared test vector file for the v2 URL, committed in both repos).
- Manual: two-device scenario on the local stack (`mise run db-start`, `mise run run-referee` from S85) before the VolleyRef PR merges.

## Open questions

Each has a default used if the owner does not answer.

- Q-S86-1 (ANSWERED 2026-12-08: yes) Backend frozen rule: `specification/README.md` and the roadmap say schema changes start in v0.8.0 except approved small specs. Does the owner approve this additive migration (new tables, 3 columns, RPCs) in v0.7.0? Default: yes, additive only, no change to existing columns, the enum or existing policies; S86 is added to the "approved backend specs" list when approved.
- Q-S86-2 (ANSWERED 2026-12-08: yes, a new GameGrid publisher in VolleyRef, Firebase share stays until GameGrid is functional and replaces it) The owner said live score is "already handled in VolleyRef v0.5.0". Inspection shows v0.5.0 (branch `dev`) publishes to Firebase/Firestore for a web viewer, not to Supabase. Is a NEW GameGrid publisher in VolleyRef (phase B) intended? Default: yes; the existing Firebase share stays unchanged and independent.
- Q-S86-3 Drop the legacy JSON QR (v1) from the screen in favour of the v2 URL? Default: yes; v1 builder and golden test stay in code (decision 0015).
- Q-S86-4 Represent "live" as `started_at` + `match_live` instead of a new `LIVE` enum value? Default: yes (no change to standings, lifecycle trigger, existing tests). Alternative: add `LIVE`, update both views and the league trigger.
- Q-S86-5 Lock owner result edits while a match is live (single writer)? Default: yes, owner can abort the live match and then edit.
- Q-S86-6 One referee per match or several (e.g. line judges later)? Default: one active referee per match; a second claim fails unless the owner revokes. The table allows more rows for S63.
- Q-S86-7 Share the Firebase viewer URL of the referee's live share as `stats_url`? Default: no (flag only; the link expires after 3 h and is premium-gated).
- Q-S86-8 Does VolleyRef keep Firebase anonymous auth for its share after the Supabase sign-in? Default: yes, until a separate decision; only user identity moves (decision 0010).
- Q-S86-9 Realtime on the public page instead of 10 s polling? Default: polling in v0.7.0 (no Realtime publication or policy review now); revisit after S49.
- Q-S86-10 Token TTL: until `scheduled_at + 6 h`, max 24 h? Default as stated; owner can regenerate any time.
- Q-S86-11 Must the referee be signed in BEFORE the link opens or may the app sign in and resume? Default: resume (the pending link is kept in the app until the sign-in completes), per the sequence above.
- Q-S86-12 Universal link host: `SITE_URL` (Netlify default domain until S53 cutover) vs a final domain. Default: `SITE_URL`; the host is a build-time value in both apps, so the final domain needs a new VolleyRef release (risk below). *2026-12-09 (decision 0016):* the Netlify default domain `https://gamegrid-volley.netlify.app` is the production `SITE_URL`; there is no cutover host change. A custom domain is a later optional owner step, decided before referee QR codes are printed.
- Q-S86-13 Play Store / App Store URLs and the iOS team id for the association file (TODO in `hitl-todo.md`, owner provides). The referee app has Android only today (`applicationId io.github.aboshii.referee`); is iOS in scope? Default: Android first, iOS association prepared but not required for acceptance.
- 2026-12-09 (owner requirements C, D, E; S63, S65, S110, S111): v0.9.0 changes this contract. `submit_match_result` becomes a proposal approved in GameGrid (match not FINISHED at submit), only confirmed referees may start/push/submit, `set_match_stats_status` also accepts statisticians, and GameGrid starts storing statistics content. From S63 a QR claim also requires the referee role, which only the user's own profile declaration creates (owner decision 2026-12-09): a claim without it returns `{"error":"referee_role_required"}` and the token stays valid; claiming never grants the role. Statistics content is readable only by the team's statistician, team owner and users they authorise (S110). The contract document is updated by S111; until then it describes the S86 behaviour.

## Risks

- Cross-repo drift: both apps ship on different schedules. Mitigation: contract doc with a version rule, shared test vector, additive-only changes, RPC errors that name the minimum supported contract version.
- VolleyRef premise (Q-S86-2): if the owner expects reuse of the Firebase share, the sync design changes (an Edge Function bridge would then be needed). Mitigation: the `GameGridPublisher` sits behind the existing `ShareSource` port, so either route works.
- Offline venues: halls often have no signal. Mitigation: local match stays the source of truth; only the latest live state and the final result are queued.
- Token leakage by photo of the owner's screen: expiry, single use, revoke, and the owner sees "Referee assigned". A referee wrongly assigned is removed by `abort_live_match` or revoke.
- Host change at cutover (S53) invalidates App Links verification and printed QRs; keep the old host redirecting and verify the association files in S53. *2026-12-09 (decision 0016):* S53 deploys on the existing `gamegrid-volley.netlify.app` host, so the risk now applies only to a later custom domain.
- Lock trigger on `matches` can surprise the owner mid-match; the UI explains it and offers abort.
- Backend frozen rule and the v0.9.0 specs (S63, S65, S75) now partly implemented earlier: their Backtrack notes must be written when S86 ships, or two migrations will collide.

## Relation to S85

S85 (`2026-12-08_1000-referee-app-qr-handoff.md`) is narrowed to the local-run tooling (`mise run run-referee`, `scripts/run_referee_local.sh`, the two-app test procedure in `agent_docs/referee-app-handoff.md`) and depends on this spec. S86 owns the payload, the RPCs and the referee-side work description; it answers S85's questions: Q-S85-1 (what "starting" means: `claim_match_referee` then `start_match` against the existing GameGrid match, no local copy by ids), Q-S85-2 (the referee app reads and writes this Supabase project through the RPCs above), Q-S85-3 (deep link first, in-app `mobile_scanner` as a complement, in the referee repo).

## Done when

- [ ] Acceptance criteria above all checked
- [ ] `flutter analyze` clean and `flutter test` green; `supabase test db` green
- [ ] New strings present in both ARB files, `flutter gen-l10n` run, no hardcoded user-facing strings
- [ ] Relevant `CLAUDE.md` maps and `agent_docs/` updated
- [ ] S44, S63, S65, S66, S85 Backtrack notes written as described
- [ ] Roadmap row status updated in `specification/roadmap.md`
- [ ] One PR for this spec only (plus its counterpart in the referee repo)

## Backtrack

- 2026-12-08: owner answered Q-S86-1 (yes) and Q-S86-2 (yes, Firebase share stays until GameGrid replaces it). Q-S86-3..13 keep their stated defaults. Implementation is split in three slices: A1 migration + pgTAP, A2 Flutter (domain, models, services, controller, page), A3 fallback page, `.well-known`, Netlify, decision record 0015, contract doc.
- 2026-12-08, slice A1a (migration `20261208140000_referee_link_schema.sql`, fixes in `20261208140100_referee_link_schema_fixes.sql`, pgTAP `referee_link_schema.test.sql`). Deviations from sections 3, 4 and 6:
  1. Helper functions `is_match_referee(uuid)` and `is_match_owner(uuid)` (security definer, search_path pinned, EXECUTE for authenticated only) back the policies. Without them `matches_select_assigned` and the `match_referees` owner policy recurse through each other's RLS. Not in section 6.
  2. `match_live` has two SELECT policies: `match_live_select` (exactly the `matches_select` predicate) and `match_live_select_assigned` (assigned referee on a private league). Section 6 requires the referee read, which one predicate would hide.
  3. The lock trigger `guard_live_match` also rejects non-RPC writes of `started_at`, `started_by` and `stats_status` always, with message `match_state_rpc_only` (section 4 named only `match_is_live` for status and scores).
  4. The lock applies to every caller without `app.referee_rpc = 'on'`, including postgres, service_role and cron. Tests seed live matches by setting the setting on and back off.
  Fixes after the verifier review (iteration 2):
  - the guard is `before insert or update`: an owner insert with `started_at`, `started_by` or `stats_status` set is rejected;
  - the FK action `started_by on delete set null` passes the guard (deleting an auth user who started a match);
  - `match_referee_invites.created_by` is nullable, and `created_by` and `claimed_by` are `on delete set null`;
  - unique index on `match_referee_invites(token_hash)`.
  Note: dashboard edits of a live match are blocked by the lock; the escape hatch is the RPC setting.
- 2026-12-08, slice A1b (migration `20261208150000_referee_link_rpcs.sql`, pgTAP `referee_link_rpcs.test.sql`, 109 assertions). Deviations from sections 4 and 5:
  1. `claim_match_referee` does NOT raise for an invalid, expired, revoked, claimed or wrong token. It returns `{"error":"invalid_or_expired_claim"}` (same value for every cause). Reason: the rate limit counts failed attempts in `match_referee_claim_attempts`, and a raise rolls back the insert of the same transaction, so raised failures would never be counted. Clients must check the `error` key. If the owner prefers a raise, the rate limit has to move to another mechanism first.
  2. New table `match_referee_claim_attempts` (user_id, match_id, attempted_at; RLS on, no policy, no client privilege) holds the failed attempts. The rate limit is 5 failures per user and match in 10 minutes; the 6th call raises `claim_rate_limited` before the token is checked. Rows older than 1 hour are deleted opportunistically.
  3. New internal helper `referee_json_int_in_range(jsonb, int, int)` (not an RPC, no client execute) for the payload checks.
  4. `push_match_live` updates the `match_live` row guarded by `rev < p_rev` instead of an upsert. `start_match` creates the row, so no insert branch is reachable.
  5. Error messages beyond the table in section 5, all in `agent_docs/error-codes.md`: `not_authenticated` (42501, no `auth.uid()`), `not_league_owner` and `not_match_referee` (42501), `match_not_started`, `invalid_result` (submit with a null score or null `set_scores`), `invalid_stats_status`, `stats_status_window_closed`, `claim_rate_limited`, `invalid_live_payload`.
  6. Statistics window: `matches` has no finish timestamp, so "within 24 h after finish" uses `max(match_result_log.changed_at)` where `new_status = 'FINISHED'`. "Live" means `started_at` is set and `status` is `SCHEDULED`.
  7. Claim idempotency: the same user repeating the claim gets the header only while still assigned. A claimed invite is detected by `claimed_at` (not `claimed_by`), so an invite whose claimer was deleted (FK set null) stays claimed. An already claimed token ignores its expiry for the same user.
  8. `abort_live_match` revokes the "open" invites of the match: not revoked and not claimed. Claimed invites stay as used.
  9. A claim for a match that does not exist returns the generic error without recording an attempt (the attempts table has a foreign key to `matches`).
  10. Observed side effect, not changed: the league status trigger runs inside the RPC, and `handle_audit_fields` sets `leagues.updated_by` to `auth.uid()`, so a league status change caused by a referee's write shows the referee as `updated_by`. Changing this needs a new migration; the owner should decide.
  11. `submit_match_result` returns void; `create_referee_invite`, `claim_match_referee`, `start_match` and `push_match_live` return jsonb as specified.
- 2026-12-08, slice A1b iteration 2 (migration `20261208150100_referee_link_fixes.sql`, pgTAP `referee_link_rpcs.test.sql`, 124 assertions). Changes to the items above and new deviations:
  - Item 10 is FIXED: `handle_audit_fields` keeps `leagues.updated_by` (the owner) when `app.referee_rpc = on` and the table is `leagues`. A referee deleted after `start_match` or `submit_match_result` no longer fails on the FK; tests cover both.
  - Decision 2 (owner decision, keeps the owner's existing overwrite policy, decision 0002): the lock applies only while a match is live (`started_at` set and `status` not FINISHED). The owner may correct a FINISHED referee-submitted match through the normal path; the change is logged in `match_result_log` as `overwritten`. The referee stays write-once because the RPCs reject FINISHED matches. `started_at`, `started_by` and `stats_status` stay protected at all times. Error `match_is_live` now means "live" only. S69 may tighten this later.
  - Bypass hardening: `guard_live_match` lifts the lock only when `app.referee_rpc = on` AND `current_user` is not `authenticated` or `anon`. A plain `set_config('app.referee_rpc', 'on')` made by a client does not bypass the lock (test covers it).
  - Claim order (section 5): the match row is read without a lock for existence and the rate limit. The invite is matched by hash; only a usable invite takes `for update` on the match and the invite, and both are re-checked under the lock (helper `referee_invite_claimable`, internal, no client execute).
  - Index on `match_referee_claim_attempts(attempted_at)`.
  - `push_match_live` requires `jsonb_array_length(completed_sets) = current_set - 1` and caps `p_rev` at 1000000; both raise `invalid_live_payload`.
- 2026-12-08, slice A1b iteration 3 (final; migration `20261208150200_referee_link_fixes2.sql`, pgTAP `referee_link_rpcs.test.sql`, 130 assertions):
  - `guard_live_match` refuses a client move of a started FINISHED match to another status (reopen) with `match_is_live`. Score corrections that keep FINISHED stay allowed (decision 0002, the owner's existing overwrite policy; S69 may tighten). A finished match that never started is unaffected and can be reopened by the owner as before (tested).
  - `push_match_live` accepts `completed_sets` of length `current_set - 1`, or of length `current_set` when one side has 3 sets (the final state before `submit_match_result`, 3-0 or 3-2). Other length values raise `invalid_live_payload`. Tests cover 3-0, 3-2 and a bad length.
  - Known limit, accepted: the failed-attempt rate limit in `claim_match_referee` is not serialised. A burst of parallel calls from one user can slightly exceed 5 failed attempts before the limit applies. It is not exploitable in practice: the token is 128 random bits, so guessing is not feasible at any rate.
- 2026-12-09, slice A2 (Flutter side; no migration, no supabase/ change). Deviations from sections 2, 3, 5, 9, "Files to create / change", "Controller API" and "l10n keys":
  1. Controller: the live state lives in a new `MatchLiveController` (`lib/controllers/match_live_controller.dart`), composed by the page with the existing `MatchDetailController` (it reads the match, the owner check and calls its silent `refresh()`), not in `MatchController` (the file is `match_detail_controller.dart` in this repo). Test file `test/controllers/match_live_controller_test.dart`.
  2. `displayStatus` is `MatchDisplayStatus?` (null while no match is loaded). `showRefereeQr` is `isOwner && scheduled` as specified; `canShowRefereeQr` adds `SITE_URL` non-empty, and the page offers the button only then. Without SITE_URL there is no referee button (the S88 rule for the follow code).
  3. Polling: a 10 s periodic timer with an injected scheduler; a tick refreshes the detail, then reads `match_live` only while live; a FINISHED match stops the timer. The page also pauses the poll when the app is not resumed (`WidgetsBindingObserver`), which is how "pause when the tab is hidden" is met on web. Not a Visibility API call.
  4. Referee QR is created on a button press ("Show referee QR"), not on page load, and it is replaced by the hint text only when `started_at` is set (live, or finished after a start). A match finished without a referee never started shows no hint.
  5. Payload: `matchQrPayloadV1` (renamed, golden kept, not shown), `matchQrPayloadV2(siteUrl, matchId, token)`; the token is checked for base64url characters only (not the 22-character length). The shared trim is `siteBaseUrl` in `match_public_url.dart`. No `matchFollowUrl` helper: `matchPublicUrl` already builds the follow URL.
  6. `matchFollowQrLabel` is not added: the S88 keys `matchQrSpectatorLabel` and `matchQrSpectatorCaption` stay for the follow code. `matchQrLabel` and `matchQrRefereeCaption` were removed (unused after the change). `matchRefereeQrLabel` is both the caption and the semantics label of the referee code.
  7. Service: `MatchLiveService` has the three methods of the spec. The `invalid_or_expired_claim` JSON result (`claimInvalid`) has no producer in GameGrid, which makes no claim call; the kind exists for the vocabulary only.
  8. Errors: `mapRefereeRpcError` (in `lib/services/error_mapper.dart`) maps the message of every referee RPC row of `agent_docs/error-codes.md`. `ConflictKind` gained seven values (`claimInvalid`, `claimRateLimited`, `matchAlreadyHasReferee`, `matchAlreadyStarted`, `matchNotStarted`, `matchFinished`, `statsWindowClosed`). Only the three live-state kinds have their own text; the others use `errorConflict`.
  9. `Match` gained `startedAt` and `statsStatus` (strict `fromJson`, like `LeagueStatus`). Every `matches` projection must select `stats_status`; the list and detail projections now select `started_at,stats_status`. Existing service and model fixtures were updated.
  10. The abort is confirmed with the existing `showConfirmDialog` (the dialog shows errors inline), and the detail is refreshed after a successful abort.
  11. Tests: `test/contract/referee_link_contract_test.dart` with `test/contract/referee_link_v2_vectors.json`; `test/pages/match/match_page_qr_test.dart` rewritten for the button flow (the v1 referee QR is no longer built); `match_page_live_test.dart` and the shared `match_page_harness.dart` are new.
  12. Not done in A2 (phase A3 or later): the fallback page, `.well-known` files, netlify, decision 0015, the contract doc.

- 2026-12-09, slice A3 (static files and docs; no lib/, test/ or migration change). Deviations from the phase A list:
  1. The fallback page is ONE page with EN and PL sections (`web/referee/index.html`), not a `/pl/` variant: the path carries the match uuid, so a language path is not possible.
  2. Section 2 said "no JavaScript beyond reading the fragment". The page loads `web/referee/referee.js` (same origin, no network, no storage) which validates the uuid and `#t=...&v=2`, fills the open button and removes the fragment from the address bar with `history.replaceState`. No inline script.
  3. The custom-scheme button is `volleyref://referee/<match_uuid>?t=<token>` exactly as written in section 2, without `v=2` (the scheme URL is not the QR; the app must accept it with the same token rules). Q for the owner: add `v=2` to the scheme URL too?
  4. `supabase/config.toml` `additional_redirect_urls` got `volleyref://auth-callback` only. The universal link host (`<SITE_URL>/referee/*`) is not an auth redirect target and is not listed (section 10 said "and the universal link host"); `docs/auth-redirect-urls.md` documents why.
  5. `assetlinks.json` names the Android package `io.github.aboshii.referee` (from section "What is true today", not an owner value). The SHA-256 fingerprint and the Apple team id are TODO placeholders; the Apple bundle id is assumed (iOS is Q-S86-13). Store URLs in the page are TODO placeholders. Owner items are in `hitl-todo.md`.
  6. Netlify: `Referrer-Policy: no-referrer` for `/referee/*` on top of the `/*` value. Whether Netlify merges or replaces the two values is not verified without a deploy; check with `curl -I` in the owner's post-deploy check. The page also has `<meta name="robots" content="noindex">`, which is not in the spec.
  7. The contract doc `docs/referee-app-contract.md` is written from the SQL of 20261208140000 to 20261208150200 (SQL wins over the doc). Not verified against a running PostgREST in this slice: HTTP status codes of raised errors are described as typical, not tested.
  8. Flutter copies `web/.well-known/` into `build/web/.well-known/` only if the build keeps dot-directories; this is to be checked on the first build-web artifact (not verified locally).
  9. Status of S86 unchanged: A3 completes only part of the spec.
