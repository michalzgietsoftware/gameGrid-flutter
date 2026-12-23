# Integrating the VolleyRef referee app with the SMYLE-volley web app

**For:** the developer of the VolleyRef referee app (`refereeApp` repository) and the GameGrid owner. **Owner spec:** S85 (hand-off) and S86 (contract). **Written:** 2026-12-15, after the owner answered Q-S85-1 to Q-S85-3.
**This page is the overview and the checklist.** The exact RPC signatures, error texts and the QR format are in [`referee-app-contract.md`](referee-app-contract.md); the SQL wins over both pages. How to run both apps locally is in [`../agent_docs/referee-app-handoff.md`](../agent_docs/referee-app-handoff.md).

The product shown to users is now called **SMYLE-volley** (decision 0018). The repository, the Dart package and the deep link scheme of the web app still say GameGrid; do not rename identifiers in the referee app because of it.

## 1. How the two apps fit together

- ONE Supabase project and ONE set of Auth users: the SMYLE account (decision [0020](decisions/0020-smyle-identity-provider.md), this project is the SMYLE identity provider). The referee app signs in to it directly with e-mail and password; see section 1a.
- The referee app talks to Supabase directly, with the publishable (anon) key and the user's JWT. No Edge Function, no service-role key, no server code of ours in between. The referee app must never contain a service-role key.
- The web app is the owner's tool: it creates the leagues, matches and the referee QR code. The referee app is the match tool: it claims one match, scores it live and submits the result.
- The server is the source of truth for the league, the teams and the result. The referee app owns only the scoring session while a match is live.

```
Owner (web)                     Supabase                        Referee (app)
create_referee_invite  ----->   claim token (hash, expiry)
show QR  ───────────────────────────────────────────────>  scan QR (mobile_scanner)
                                claim_match_referee  <------   token + match id
                                start_match          <------   home/away mapping
public match page  <---------   match_live (rev)  <---------   push_match_live (rev+1 ...)
                                submit_match_result  <------   final sets
league standings   <---------   match FINISHED
```

## 1a. SMYLE account — contract v1 (2026-12-17)

Agreed between GameGrid and the referee app on 2026-12-17 (owner approved; GameGrid S134, refereeApp spec `2026-12-17_0946-league-account-sign-in.md`). A change of a path, a parameter or an error row below is a new contract version with its date; the referee app tests refer to this version.

**Sign-in.** The referee app calls Supabase Auth `signInWithPassword` on this project with the publishable key. No OAuth, no Firebase token, no own sign-up or reset screens. Firebase stays in the referee app only for live shares and their quota; it is no identity (decision 0020).

**Account pages (web only).** Every account action happens on the web app at `SITE_URL`. The referee app opens these pages in the browser:

| Action | Path |
|---|---|
| Create an account | `/register?client=volleyref` |
| Forgotten password | `/reset-password?client=volleyref` |
| Delete the account | `/account/delete?client=volleyref` (S134) |

**`client` parameter.** `client=<product>` names the product the user came from. For `volleyref` the web app (S134): after the e-mail confirmation or the password change it shows "Return to VolleyRef and sign in" instead of opening the league app, and an account created this way does not get the `league_organizer` capability (decision 0020; it can be switched on later in the profile). A missing or unknown value behaves exactly like the plain web flow, so other products can use the parameter later without a contract change. The value is carried through the confirmation and reset e-mails; it grants nothing.

**Errors (Supabase Auth, match on `error_code`, never on the message).** Rows marked \* were verified on the local stack (GoTrue v2.198.0, 2026-12-17); an unknown e-mail gives the same `invalid_credentials` as a wrong password, and a wrong password on an unconfirmed account gives `invalid_credentials` too.

| Call | Case | HTTP | `error_code` |
|---|---|---|---|
| `signInWithPassword` | wrong e-mail or password | 400 | `invalid_credentials` \* |
| `signInWithPassword` | e-mail not confirmed yet | 400 | `email_not_confirmed` \* |
| any auth call | too many requests | 429 | `over_request_rate_limit` (Supabase docs, not probed) |
| `getUser` | the account was deleted | 403 | `user_not_found` \* |
| refresh session | the account was deleted or the session revoked | 400 | `refresh_token_not_found` \* |
| any | no connection | none | the client's network exception |

**Deleted account.** PostgREST still accepts an issued access token until it expires (`jwt_expiry` 3600 s); it does not check that the user exists. The referee app therefore checks `getUser` when it returns to the foreground after opening the delete page (and on start) and signs out locally on `user_not_found`. The delete function of S134 also revokes every session of the account. League data of a deleted account is handed over or anonymised by the existing profile deletion trigger.

**Host.** Until the Supabase custom subdomain is active (decision 0020), `SUPABASE_URL` is the project URL `https://<ref>.supabase.co` (decision 0022, 2026-12-23): VolleyRef test builds use the test project (decision 0021) with the test site as `SITE_URL` and `ENV_NAME=integration`; production builds use the S53 project with `https://gamegrid-volley.netlify.app`. Local builds use the local stack. The league sign-in stays behind the flag `league_account_enabled` per environment; the URL is a build value, never a remote-config value. After the switch to the subdomain a new VolleyRef build is needed.

**Status (S134, shipped on branch `feat/s134-smyle-account-flows`, pending merge; 2026-12-22).**

- `/register?client=volleyref` and `/reset-password?client=volleyref` are live. The `client` value is carried through the confirmation and reset e-mails to `/auth/callback?client=volleyref`, which shows "Return to VolleyRef and sign in". On the local stack the redirect allow-list accepts the callback with the query as is; the hosted project is not checked yet (owner step in `hitl-todo.md`).
- `user_metadata.client` is set at sign-up for information only; it grants nothing.
- `/account/delete?client=volleyref` (signed in only) calls the Edge Function `delete-account`. It is a hard delete of the account, after a global sign-out of every session. Answers: 204 deleted; 401 `invalid_credentials` (wrong password, nothing deleted); 401 `missing_token` or `invalid_token`; 403 `anonymous_not_allowed` (anonymous accounts cannot delete themselves); 403 `no_email_account`; 429 `rate_limited` (5 attempts per 10 minutes per user); 400 `invalid_body`; 500 `internal`. Match on `error_code`.
- Deleted-account detection is unchanged: `getUser` gives 403 `user_not_found` and refresh gives 400 `refresh_token_not_found` (both verified on the local stack, 2026-12-22).
- The "League account (optional)" section of the VolleyRef policy pages (section 16 in EN and PL) is a DRAFT pending owner approval. It is marked as a draft inside the section; besides that section only the "Last updated" date and the number of the contact section (now 17) changed.

## 1b. Claim without an account (planned, S130, not part of contract v1)

Draft, owner decisions of 2026-12-15 kept by decision 0020. Sign-in with an account is section 1a; this is only the path for a referee who has no SMYLE account yet. The app signs in anonymously to this project, claims the match, and the referee types an e-mail address at the claim; the app calls `updateUser({email})` and the referee sets a password from the confirmation mail, after which the account signs in as in section 1a (same uuid, the assignment stays). Until then the web shows the "anonymous referee". The app must warn that clearing app data before activation loses access to the match; unactivated accounts are deleted after 7 days. Anonymous accounts cannot delete themselves on `/account/delete` (403) and are never federated. Whether an anonymous claim passes the referee role check (`referee_role_required`, S63) is an open owner question in S130; do not build this path before S130 is approved.

## 2. Decisions that shape the referee app (owner, 2026-12-15)

| Question | Decision | What it means for the referee app |
|---|---|---|
| Q-S85-1 what "starting" a match means | Both, depending on state | If the match exists on the server (the claim succeeds): open it and start/continue it through the RPCs. If it does not exist on the server: create a local match from the ids. See the gap in section 7: a v2 QR carries only the match id and the token. |
| Q-S85-2 where the data comes from | This Supabase project, through the contract RPCs | The scan carries the token; league, teams and schedule come back from `claim_match_referee`. No second copy of the league data is kept. |
| Q-S85-3 where the scanner lives | In the referee app `lib/`, package `mobile_scanner` | Camera permission text (EN and PL), store listing change, and a scan screen in the referee repo. |

## 3. The flow step by step

1. **Owner (web):** on the match page, "referee QR" calls `create_referee_invite`; the page shows the QR for `https://<SITE_URL>/referee/<match_uuid>#t=<token>&v=2`. The token is returned once and sits in the URL fragment only. The owner can create a new invite (the old one stops working) or call `abort_live_match`.
2. **Scan:** the app scans the QR (or opens the link as an App Link / Universal Link, or the custom form `volleyref://referee/<match_uuid>?t=<token>`). Parse the fragment yourself; reject a `v` other than `2` with an "update the app" message; reject a malformed uuid or an empty token before any network call. Test vectors: `test/contract/referee_link_v2_vectors.json` (GameGrid), the `invalidTokens` list must be rejected.
3. **Sign in:** the referee needs a signed-in user before the claim (the RPCs are granted to `authenticated` only). Keep the scanned match id and token while the sign-in screen is shown, and resume after it.
4. **Claim:** `claim_match_referee(match_id, token)`. Check the `error` key on EVERY claim (an invalid token is returned, not raised). On success you get the header (league name, scheduled time, home and away teams, status). Show it and let the referee confirm.
5. **Start:** `start_match(match_id, home_is_team_a)`. After this the web app shows the match as live and the owner's direct edits are locked (`match_is_live`).
6. **Score:** push the live state after each rally or set with `push_match_live(match_id, rev, live)`, `rev` strictly increasing. Undo is a normal push with a higher `rev`. Offline: keep the highest state locally, push when the connection is back; a stale or equal `rev` is harmless.
7. **Submit:** when one side has 3 sets, `submit_match_result(match_id, home_sets, away_sets, set_scores)`. Write-once. The server sets FINISHED, writes the audit log row and removes the live row.
8. **Stats flag:** optionally `set_match_stats_status('recording' | 'available')`. Only the flag is stored; the statistics stay in the referee app.

## 4. What the web app guarantees and shows

- The public match page polls the live row about every 10 seconds, so a push shows up with a short delay (not a push channel).
- Home and away are fixed on the server. The referee app may swap sides for display; every push carries the values of the CURRENT mapping, and `home_is_team_a` is set once by `start_match`.
- Team names typed in the referee app never overwrite the league's names.
- Access is by assignment: one active referee per match. A revoked or aborted assignment stops every write at once (`not_match_referee`); show it and stop writing.
- A FINISHED result is one-time (S69, S124): the referee cannot change it after submit. Only the league owner can correct it later, through `correct_match_result` with a reason, logged in `match_result_log`. Nothing for the referee app to implement; do not offer a "resubmit".
- Roles (v0.8.0): a referee is NOT a league role. The referee has rights on one match only, through the assignment. A league admin or viewer gets no referee rights from their role, and a referee does not become a league member.

## 5. Checklist for the referee app repository

- [ ] QR scan screen with `mobile_scanner`; camera permission copy (EN and PL); store listing text updated.
- [ ] Link parser for the QR URL, the App Link / Universal Link and the `volleyref://` form; shared test vectors green.
- [ ] Android intent filter with `autoVerify` for `/referee/<uuid>`; iOS associated domains; the hosted association files (`web/.well-known/`) still have TODO values (owner step in `hitl-todo.md`).
- [ ] Sign-in to the SMYLE account as in section 1a (refereeApp spec `2026-12-17_0946-league-account-sign-in.md`); the claim spec adds the resume after sign-in with the scanned match kept in memory only (never log the token, never write it to disk or analytics).
- [ ] Claim, start, push, submit and the stats flag as in section 3; every error text of contract section 7 handled.
- [ ] Error handling follows the client guidance of contract sections 2, 3.3, 3.4 and 7 (map by `message`, refresh once on `PGRST301`, compare `rev` in the push result).
- [ ] `rev` handling and an offline queue; restart recovery: if `start_match` says `match_already_started`, read the live row and continue with a higher `rev`.
- [ ] Reads `SUPABASE_URL`, `SUPABASE_ANON_KEY`, `SITE_URL`, `ENV_NAME` from the dart-defines (S86 phase B); no service-role key anywhere.
- [ ] Local test with `mise run run-referee` and the curl walk-through in `agent_docs/referee-app-handoff.md`.

## 6. Test plan (both apps, local stack)

1. `mise run db-start`, `mise run db-reset-demo`, `mise run run-local -- -d chrome`, `mise run run-referee -- -d <device>`.
2. As `demo-owner@example.com` open a SCHEDULED match of a started league, create the referee QR.
3. In the referee app: scan (or paste the custom-scheme link on an emulator), sign in as `demo-empty@example.com`, claim, start, push a few rallies, finish a set, submit.
4. In the browser: the match page shows the live state within about 10 seconds, then FINISHED; standings update; the owner sees the audit row.
5. Negative cases: wrong token, second referee, sixth failed claim within 10 minutes (`claim_rate_limited`), push with a stale `rev`, submit twice, owner aborts mid-match, owner edits while live (`match_is_live`).
6. Real devices and the App Link only after the web app is deployed (the local site is `127.0.0.1`, which a phone cannot open from a QR).

## 7. Open points

- **Local match without a server match (Q-S85-1, second half).** The v2 QR has only the match id and the claim token (the v1 JSON with team ids is gone, decision 0015). If the server has no such match, the app has no team names or league to build a local match from. Needs an owner decision: (a) the referee app offers a manual local match (names typed by the referee, never uploaded), or (b) this case shows "match not found" and no local match is created. Until decided, implement (b).
- **Production values.** The App Link association files and the final site domain are TODO (Q-S86-12, `hitl-todo.md`); the real link and the store listing are checked after the first deploy.
- **Live row transport.** Polling every 10 seconds is the contract today. A realtime channel would be a new spec on both sides.
- **Name in the referee app.** The web app now shows SMYLE-volley; whether VolleyRef's own texts mention the league app by name is for the referee repository to decide.
