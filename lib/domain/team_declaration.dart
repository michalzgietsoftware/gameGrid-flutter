/// Version of the manager declaration ("I represent this team and may publish its data") that the
/// creator accepts when a team profile is created (S92, S97). Sent as `declaration_version`; the
/// database keeps it fixed after creation. Bump it when the declaration text changes.
abstract final class TeamDeclaration {
  static const version = 'team-declaration-2027-01';
}

/// Version of the public display consent text the manager shows for a person (S93, S97). Sent as
/// `consent_text_version` with a granted consent; the database requires it together with the time.
abstract final class PublicConsentText {
  static const version = 'public-consent-2027-01';
}
