# S106 Referee assignment notifications and "My refereeing" page

**Status:** Draft | **Release:** v0.9.0 Referee integration | **ID:** S106

**Depends on:** `2026-12-06_1410-match-referee-assignment-schema.md`, `2026-12-06_1350a-email-outbox-queue.md`, `2026-12-06_1415-referee-assignment-ui.md`

## TLDR

Owner requirement E (2026-12-09). Every assignment change notifies the other side through the S104 outbox: the referee gets an email when assigned (with a link to confirm) or unassigned; the owner/admin who assigned gets an email when the referee declines or the request expires. In GameGrid a signed-in referee has a "My refereeing" page (`/referee-assignments`) listing pending and confirmed matches with Confirm / Decline buttons; VolleyRef shows the same list through S75.

## Goal

A referee never misses an assignment, and the owner learns about refusals without polling.

## Non-goals

- No push notifications (Backlog). No reminders before the match (Backlog).

## Legacy behaviour reference

NEW.

## Design notes

- The S63 RPCs gain `enqueue_email` calls (new migration replacing the functions; same signatures): `assign` to `referee_assignment_requested` (to the referee), `unassign` to `referee_assignment_cancelled` (to the referee), `respond(false)` and the expiry cron to `referee_assignment_declined` (to `assigned_by`, falling back to the league owner). Idempotency key `referee_assignment:<match_id>:<referee_user_id>:<status>:<status_changed_at epoch>`.
- Payload: league name, season, home and away names, `scheduled_at` (rendered in `Europe/Warsaw` unless the recipient locale says otherwise), link `<SITE_URL>/referee-assignments`.
- No email for QR claims (the referee acted on the spot).

## Files to create / change

| Path | Action | Purpose |
|---|---|---|
| `supabase/migrations/<ts>_referee_assignment_notifications.sql` | create | replace the S63 RPC bodies with the enqueue calls |
| `supabase/functions/email-worker/templates/referee_assignment_requested.ts`, `referee_assignment_cancelled.ts`, `referee_assignment_declined.ts` | create | EN/PL |
| `supabase/tests/referee_assignment_notifications.test.sql` | create | pgTAP: one outbox row per event, none on rollback, none for QR claims |
| `lib/services/match_referee_service.dart` (+ implementation, fake) | change | `myAssignments()`, `respond(matchId, accept)` |
| `lib/controllers/my_referee_assignments_controller.dart` | create | list, confirm, decline |
| `lib/pages/referee/my_referee_assignments_page.dart` | create | view |
| `lib/router/routes.dart`, `lib/router/app_router.dart`, `lib/components/user_menu.dart` | change | route (signed in) and menu entry for users with the referee role |
| `lib/l10n/app_en.arb`, `lib/l10n/app_pl.arb` | change | keys below |

## Service API

```dart
Future<Result<List<MyRefereeAssignment>>> myAssignments(); // pending and confirmed, not finished
Future<Result<void>> respond(String matchId, {required bool accept});
```

## Controller API

```dart
class MyRefereeAssignmentsController extends BaseController {
  MyRefereeAssignmentsController(MatchRefereeService referees);
  List<MyRefereeAssignment> get pending; List<MyRefereeAssignment> get confirmed;
  Future<void> load();
  Future<Result<void>> confirm(String matchId);
  Future<Result<void>> decline(String matchId); // confirm dialog for a confirmed match (withdraw)
}
```

## l10n keys

| Key | EN | PL |
|---|---|---|
| `myRefereeingTitle` | My refereeing | Moje sędziowanie |
| `myRefereeingPending` | Waiting for your answer | Czekają na Twoją odpowiedź |
| `myRefereeingConfirmed` | Confirmed matches | Potwierdzone mecze |
| `myRefereeingConfirm` | Confirm | Potwierdź |
| `myRefereeingDecline` | Decline | Odmów |
| `myRefereeingWithdrawConfirm` | Withdraw from this match? The league admin will be told. | Zrezygnować z tego meczu? Administrator ligi zostanie powiadomiony. |
| `myRefereeingEmpty` | No assignments. | Brak przypisań. |

## Acceptance criteria

- [ ] Assign, unassign, decline and expiry each enqueue exactly one email to the right recipient, in the recipient's locale; a rolled-back RPC enqueues nothing; a QR claim enqueues nothing.
- [ ] The page lists only the caller's pending and confirmed, not finished matches; confirm and decline update the list and the owner's avatar state.
- [ ] Templates render in EN and PL (S104 Deno test pattern).

## Tests to write

- `supabase/tests/referee_assignment_notifications.test.sql`
- `supabase/functions/email-worker/index.test.ts` (extend: three templates)
- `test/controllers/my_referee_assignments_controller_test.dart`
- `test/pages/referee/my_referee_assignments_page_test.dart`

## Open questions

None.

## Done when

- [ ] Acceptance criteria above all checked
- [ ] `supabase test db`, Deno tests and `flutter test` green
- [ ] New strings present in both ARB files, `flutter gen-l10n` run, no hardcoded user-facing strings
- [ ] Relevant `CLAUDE.md` maps updated
- [ ] Roadmap row status updated in `specification/roadmap.md`
- [ ] One PR for this spec only
