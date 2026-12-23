# S107 Result approval UI for referee proposals

**Status:** Done | **Release:** v0.9.0 Referee integration | **ID:** S107

**Depends on:** `2026-12-06_1420-referee-result-submission.md`, `2026-12-06_1155-set-by-set-result-dialog.md`

## TLDR

Owner requirement D (2026-12-09). A match with a pending referee proposal (S65) shows an "Awaiting approval" badge on the schedule row and the match page. Owner/admin opens the proposal (set scores, referee name, time), then approves (the result counts) or rejects with an optional reason (then the normal S36 result dialog is offered). The public match page shows the final live score with "awaiting confirmation" but standings do not change until approval.

## Goal

The approval step is one tap for the common case and visible enough not to be forgotten.

## Non-goals

- No bulk approval. No approval by team managers.

## Legacy behaviour reference

TAB-SCHEDULE, SCR-MATCH, DLG-RESULT (S36).

## Files to create / change

| Path | Action | Purpose |
|---|---|---|
| `lib/models/result_proposal.dart` | create | model |
| `lib/services/match_service.dart` (+ Supabase implementation, fake) | change | `proposalFor(matchId)`, `approveProposal`, `rejectProposal` |
| `lib/controllers/result_approval_controller.dart` | create | load, approve, reject |
| `lib/pages/match/result_approval_dialog.dart` | create | view (reuses the set table of S36 read-only) |
| `lib/pages/league/match_row.dart`, `lib/pages/match/match_owner_section.dart`, `lib/pages/match/match_centre.dart` | change | badge, entry point, public "awaiting confirmation" label |
| `lib/l10n/app_en.arb`, `lib/l10n/app_pl.arb` | change | keys below |

## Service API

```dart
Future<Result<ResultProposal?>> proposalFor(String matchId);
Future<Result<void>> approveProposal(String matchId);
Future<Result<void>> rejectProposal(String matchId, {String? reason});
```

## Controller API

```dart
class ResultApprovalController extends BaseController {
  ResultApprovalController(String matchId, MatchService matches, LeagueRevision revision);
  ResultProposal? get proposal;
  Future<void> load();
  Future<Result<void>> approve(); // bumps LeagueRevision so standings refresh (S41)
  Future<Result<void>> reject({String? reason});
}
```

## l10n keys

| Key | EN | PL |
|---|---|---|
| `resultAwaitingApproval` | Awaiting approval | Czeka na zatwierdzenie |
| `resultProposalBy` | Result from referee {name}, {time} | Wynik od sędziego {name}, {time} |
| `resultApprove` | Approve result | Zatwierdź wynik |
| `resultReject` | Reject | Odrzuć |
| `resultRejectReason` | Reason (optional) | Powód (opcjonalnie) |
| `resultRejectedEnterManually` | Result rejected. Enter the correct result. | Wynik odrzucony. Wpisz poprawny wynik. |
| `publicAwaitingConfirmation` | Awaiting confirmation | Czeka na potwierdzenie |

## Acceptance criteria

- [x] The badge appears only for pending proposals; only owner/admin can approve or reject.
- [x] Approve refreshes standings through the revision (S41); reject opens the S36 dialog.
- [x] Public page shows the label and the final live score; standings unchanged until approval.
- [x] Both languages; no overflow at 320 dp and text scale 2.

## Tests to write

- `test/controllers/result_approval_controller_test.dart`
- `test/pages/match/result_approval_dialog_test.dart`
- `test/pages/league/match_row_test.dart` (extend)

## Open questions

None beyond S65.

## Done when

- [x] Acceptance criteria above all checked
- [x] `flutter analyze` clean and `flutter test` green
- [x] New strings present in both ARB files, `flutter gen-l10n` run, no hardcoded user-facing strings
- [x] Relevant `CLAUDE.md` maps updated
- [x] Roadmap row status updated in `specification/roadmap.md`
- [ ] One PR for this spec only

## Backtrack

Recorded during the implementation (S107, branch `feat/s107-result-approval-ui`):

1. **Base class.** The spec says `ResultApprovalController extends BaseController`. The repo has no `BaseController` class: the controllers use `ChangeNotifier` with the `LoadableController` mixin from `lib/controllers/base_controller.dart`, as S64 and S106 do. The constructor keeps the spec's order (`matchId`, `MatchService`, `LeagueRevision`).
2. **Service additions.** The spec lists three service methods. Added to `MatchService`:
   - `pendingProposalMatchIds(leagueId)`: the schedule badge needs the pending matches of the league in one read. Anyone who is not owner or admin gets an empty set (no error), so a viewer's schedule still loads.
   - `proposalFor` reads through the new RPC `get_result_proposal` and not the `match_result_proposals` table. The owner cannot read `profiles` through RLS, so the referee name needs a security definer function.
   - Added to `MatchLiveService`: `isAwaitingConfirmation(matchId)` for the public "awaiting confirmation" label (see item 3).
3. **Public signal (SQL).** Anonymous viewers cannot read `match_result_proposals`. New migration `supabase/migrations/20261222150000_result_proposal_reads.sql` with three functions and pgTAP `supabase/tests/result_proposal_reads.test.sql`:
   - `get_result_proposal(p_match_id)`: owner or admin, pending proposal with the referee's display name. Security definer, `search_path = public`, execute for authenticated only.
   - `has_pending_result_proposal(p_match_id)`: returns a boolean only. It applies the `leagues_select` rule (public league, member, or creator), so no score, referee or status is exposed. Granted to anon and authenticated on purpose.
   - `pending_result_proposal_match_ids(p_league_id)`: match ids of the league with a pending proposal; no rows for non owner or admin.
4. **Model.** `ResultProposal` (`lib/models/result_proposal.dart`) has `refereeName` as nullable, since the account may have no display name.
5. **Extra l10n keys** (both ARB files, not in the spec table): `resultProposalByUnnamed` (the referee line without a name), `resultReviewButton` (owner button on the match page), `resultApprovalTitle` (dialog title), `conflictResultNotPending` (the proposal was already decided).
6. **Error mapping.** `ConflictKind.resultNotPending` for `result_not_pending`; `invalid_reject_reason` maps to `businessRuleViolation`; `not_league_admin` (42501) stays `Forbidden` through the generic mapping. Rows added to `agent_docs/error-codes.md`.
7. **Reject flow.** After a reject, the dialog closes, shows `resultRejectedEnterManually` and opens the S36 result dialog for the same match (`reviewPendingResult` in `lib/pages/match/result_approval_dialog.dart`). It returns true when the S36 dialog saved.
8. **Revision.** The schedule tab has no `LeagueRevision`. `reviewPendingResult` creates a local one per call and disposes it. The league page refreshes through its existing `onResultSaved` hook (S41), and the match page through `MatchDetailController.refresh()`.
9. **Match page entry.** The spec lists `match_owner_section.dart` as changed but gives no entry point. The owner gets a "Review result" button (`onReviewResult`) while the public flag is true. The public label is `MatchCentre(awaitingConfirmation)`.
10. **Timing.** The awaiting flag is read on the same 10 s poll as the live row (`MatchLiveController.awaitingConfirmation`). After an approval on the match page, the owner button may stay for up to one poll interval.
11. **Badge test.** The badge is tested by its visible text. The semantics label lookup did not find the badge's node inside the row's button semantics, so the test checks the text only.
- Verifier minors (accepted, follow-up candidates): a failed `pending_result_proposal_match_ids` read fails the whole schedule load instead of only hiding the badges; the `_MatchBody` doc comment in `lib/pages/match/match_page.dart` now sits above `_reviewResult`; the local `LeagueRevision` in `reviewPendingResult` has no listeners (the league page refreshes through `onResultSaved`).
