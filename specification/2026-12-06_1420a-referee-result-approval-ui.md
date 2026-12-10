# S107 Result approval UI for referee proposals

**Status:** Draft | **Release:** v0.9.0 Referee integration | **ID:** S107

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

- [ ] The badge appears only for pending proposals; only owner/admin can approve or reject.
- [ ] Approve refreshes standings through the revision (S41); reject opens the S36 dialog.
- [ ] Public page shows the label and the final live score; standings unchanged until approval.
- [ ] Both languages; no overflow at 320 dp and text scale 2.

## Tests to write

- `test/controllers/result_approval_controller_test.dart`
- `test/pages/match/result_approval_dialog_test.dart`
- `test/pages/league/match_row_test.dart` (extend)

## Open questions

None beyond S65.

## Done when

- [ ] Acceptance criteria above all checked
- [ ] `flutter analyze` clean and `flutter test` green
- [ ] New strings present in both ARB files, `flutter gen-l10n` run, no hardcoded user-facing strings
- [ ] Relevant `CLAUDE.md` maps updated
- [ ] Roadmap row status updated in `specification/roadmap.md`
- [ ] One PR for this spec only
