/// Whether a FINISHED match may receive a new result (decision 0002, Q-05 option b).
///
/// `true` keeps the legacy behaviour: an overwrite is allowed and recorded by the audit trigger
/// (S70). S69 (v0.8.0, roles) flips it to `false`. This is the single place that decides it; the
/// default of `MatchService.submitResult` reads it.
const bool kAllowResultOverwrite = true;
