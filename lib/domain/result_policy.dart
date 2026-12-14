/// Whether a FINISHED match may receive a new result through `MatchService.submitResult` (decision
/// 0002, Q-05 option b).
///
/// `false` since S69 (v0.8.0): a result is entered once. A second entry is refused by the database
/// (trigger `guard_finished_result`, P0001 `result_already_submitted`), so this flag only chooses the
/// default of the call. Corrections go through `MatchService.correctResult` (league owner only).
/// This is the single place that decides the default.
const bool kAllowResultOverwrite = false;
