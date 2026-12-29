/// One row of the admin audit log (S143, `admin_audit_entries`), newest first.
class AdminAuditEntry {
  const AdminAuditEntry({
    required this.id,
    required this.createdAt,
    required this.actorEmail,
    required this.action,
    required this.targetEmail,
    required this.details,
  });

  factory AdminAuditEntry.fromJson(Map<String, dynamic> json) {
    return AdminAuditEntry(
      id: json['id'] as String,
      createdAt: DateTime.parse(json['created_at'] as String).toUtc(),
      actorEmail: json['actor_email'] as String?,
      action: json['action'] as String,
      targetEmail: json['target_email'] as String?,
      details: json['details'] is Map
          ? Map<String, dynamic>.from(json['details'] as Map)
          : const {},
    );
  }

  final String id;
  final DateTime createdAt;

  /// Null after the acting account was deleted.
  final String? actorEmail;

  /// `role_granted`, `role_revoked`, `password_reset_sent`, `email_changed` or `full_name_changed`; the page shows
  /// other values as they are.
  final String action;

  /// Null after the target account was deleted.
  final String? targetEmail;
  final Map<String, dynamic> details;

  /// The wire name of the role in [details], or null.
  String? get role => details['role'] as String?;
}
