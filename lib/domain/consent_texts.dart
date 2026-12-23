/// Version of the manager declaration ("I represent this team and may publish its data") that the
/// creator accepts when a team profile is created (S92, S97). Sent as `declaration_version`; the
/// database keeps it fixed after creation.
///
/// Format `team-declaration-YYYY-MM`. A version bump is required when the ARB text of the
/// declaration (`teamDeclarationCheckbox` in `lib/l10n/app_*.arb`) changes, so a stored version
/// always points at the text that was actually shown.
abstract final class TeamDeclaration {
  static const version = 'team-declaration-2027-01';
}

/// Version of the statistician declaration ("I am the statistician of this team") that the account
/// accepts when it links a statistician entry (S109, sent as `declaration_version` to `link_staff_self`
/// and `claim_staff_link`). The manager's "This is me" and the invitee's accept page show the same
/// statement, so one version covers both. Format `statistician-declaration-YYYY-MM`; bump it when the
/// ARB text of `staffLinkDeclaration` changes.
abstract final class StatisticianDeclaration {
  static const version = 'statistician-declaration-2027-01';
}

/// Version of the public display consent text the manager shows for a person (S93, S97). Sent as
/// `consent_text_version` with a granted consent; the database requires it together with the time.
///
/// Format `public-consent-YYYY-MM`. A version bump is required when the ARB text of the consent
/// (`personPublicConsent` in `lib/l10n/app_*.arb`) changes, for the same reason as
/// [TeamDeclaration.version].
abstract final class PublicConsentText {
  static const version = 'public-consent-2027-01';
}
