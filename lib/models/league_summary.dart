import 'league.dart';

/// The list projection of a league (dashboard): the columns `listMine` selects, nothing more.
class LeagueSummary {
  const LeagueSummary({
    required this.id,
    required this.name,
    required this.seasonName,
    required this.createdAt,
    required this.status,
    required this.startDate,
    required this.isPublic,
    required this.version,
  });

  factory LeagueSummary.fromJson(Map<String, dynamic> json) => LeagueSummary(
    id: json['id'] as String,
    name: json['name'] as String,
    seasonName: json['season_name'] as String,
    createdAt: DateTime.parse(json['created_at'] as String),
    status: LeagueStatus.fromJson(json['status'] as String),
    startDate: DateTime.parse(json['start_date'] as String),
    isPublic: json['is_public'] as bool,
    version: json['version'] as int,
  );

  final String id;
  final String name;
  final String seasonName;
  final DateTime createdAt;
  final LeagueStatus status;
  final DateTime startDate;
  final bool isPublic;

  /// Optimistic-locking counter of the league (S24). Passed back to `archive` so a stale list is refused.
  final int version;

  Map<String, dynamic> toJson() => {
    'id': id,
    'name': name,
    'season_name': seasonName,
    'created_at': createdAt.toUtc().toIso8601String(),
    'status': status.toJson(),
    'start_date': startDate.toUtc().toIso8601String(),
    'is_public': isPublic,
    'version': version,
  };

  @override
  bool operator ==(Object other) =>
      other is LeagueSummary &&
      other.id == id &&
      other.name == name &&
      other.seasonName == seasonName &&
      other.createdAt == createdAt &&
      other.status == status &&
      other.startDate == startDate &&
      other.isPublic == isPublic &&
      other.version == version;

  @override
  int get hashCode => Object.hash(
    id,
    name,
    seasonName,
    createdAt,
    status,
    startDate,
    isPublic,
    version,
  );

  @override
  String toString() => 'LeagueSummary($id, $name, ${status.value})';
}

/// The signed-in user's non-archived leagues grouped by status, each list in the order received.
class GroupedLeagues {
  const GroupedLeagues({
    required this.planned,
    required this.started,
    required this.finished,
  });

  /// Groups [leagues] by status, keeping their order inside each group.
  factory GroupedLeagues.fromList(Iterable<LeagueSummary> leagues) {
    final planned = <LeagueSummary>[];
    final started = <LeagueSummary>[];
    final finished = <LeagueSummary>[];
    for (final league in leagues) {
      switch (league.status) {
        case LeagueStatus.planned:
          planned.add(league);
        case LeagueStatus.started:
          started.add(league);
        case LeagueStatus.finished:
          finished.add(league);
      }
    }
    return GroupedLeagues(
      planned: planned,
      started: started,
      finished: finished,
    );
  }

  final List<LeagueSummary> planned;
  final List<LeagueSummary> started;
  final List<LeagueSummary> finished;

  @override
  bool operator ==(Object other) =>
      other is GroupedLeagues &&
      _listEquals(other.planned, planned) &&
      _listEquals(other.started, started) &&
      _listEquals(other.finished, finished);

  @override
  int get hashCode => Object.hash(
    Object.hashAll(planned),
    Object.hashAll(started),
    Object.hashAll(finished),
  );

  @override
  String toString() =>
      'GroupedLeagues(planned: ${planned.length}, started: ${started.length}, finished: ${finished.length})';
}

bool _listEquals(List<LeagueSummary> a, List<LeagueSummary> b) {
  if (a.length != b.length) return false;
  for (var i = 0; i < a.length; i++) {
    if (a[i] != b[i]) return false;
  }
  return true;
}
