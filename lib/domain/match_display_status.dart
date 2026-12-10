import '../models/match.dart';

/// How a match is shown to everyone (S86): not started, running, or finished.
enum MatchDisplayStatus { scheduled, live, finished }

/// Display status of [match]. FINISHED wins, so a referee-submitted match that kept its `started_at`
/// reads as finished. A SCHEDULED match with `started_at` set is live; otherwise scheduled.
/// Pure: no I/O.
MatchDisplayStatus matchDisplayStatus(Match match) {
  if (match.status == MatchStatus.finished) return MatchDisplayStatus.finished;
  return match.startedAt == null
      ? MatchDisplayStatus.scheduled
      : MatchDisplayStatus.live;
}
