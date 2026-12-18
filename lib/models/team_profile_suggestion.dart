/// One row of the type-ahead search of team profiles (`search_team_profiles`, S94).
///
/// Carries only what the league add-team dialog shows: name, city, logo and whether the team has a
/// manager (a manager's acceptance is then needed, S90 D2). The JSON keys are the RPC's column names.
class TeamProfileSuggestion {
  const TeamProfileSuggestion({
    required this.id,
    required this.name,
    this.city,
    this.logoUrl,
    required this.hasManager,
  });

  factory TeamProfileSuggestion.fromJson(Map<String, dynamic> json) =>
      TeamProfileSuggestion(
        id: json['id'] as String,
        name: json['name'] as String,
        city: json['city'] as String?,
        logoUrl: json['logo_url'] as String?,
        // A missing flag is read as no manager: the link is then made at once by the server.
        hasManager: json['has_manager'] as bool? ?? false,
      );

  final String id;
  final String name;
  final String? city;

  /// Public URL of the logo, or null when the team has none.
  final String? logoUrl;

  /// True when the team profile has at least one manager.
  final bool hasManager;

  Map<String, dynamic> toJson() => {
    'id': id,
    'name': name,
    'city': city,
    'logo_url': logoUrl,
    'has_manager': hasManager,
  };

  @override
  bool operator ==(Object other) =>
      other is TeamProfileSuggestion &&
      other.id == id &&
      other.name == name &&
      other.city == city &&
      other.logoUrl == logoUrl &&
      other.hasManager == hasManager;

  @override
  int get hashCode => Object.hash(id, name, city, logoUrl, hasManager);

  /// Only the id and the manager flag: the name is not logged.
  @override
  String toString() => 'TeamProfileSuggestion($id, manager: $hasManager)';
}
