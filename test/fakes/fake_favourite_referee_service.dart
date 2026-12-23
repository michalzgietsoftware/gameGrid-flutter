import 'package:game_grid/domain/app_error.dart';
import 'package:game_grid/domain/result.dart';
import 'package:game_grid/models/referee_candidate.dart';
import 'package:game_grid/services/favourite_referee_service.dart';

import 'fake_supabase_helpers.dart';

/// Scriptable [FavouriteRefereeService] for controller and page tests (S105).
///
/// [candidates] is what [search] returns, whatever the query (the server's query rules are tested in the
/// database and the Supabase service tests). The favourite flag of each row follows [favourites] of the
/// league searched, so [add] and [remove] change later results as the server does. [add] refuses a user
/// who is not in [candidates] (the referee role check, `Conflict(businessRuleViolation)`). Set an `*Error`
/// field to make that method fail with the error. Every call is recorded in [recorder].
class FakeFavouriteRefereeService implements FavouriteRefereeService {
  FakeFavouriteRefereeService({
    List<RefereeCandidate>? candidates,
    Map<String, Set<String>>? favourites,
    CallRecorder? recorder,
  }) : candidates = candidates ?? <RefereeCandidate>[],
       favourites = favourites ?? <String, Set<String>>{},
       recorder = recorder ?? CallRecorder();

  final CallRecorder recorder;

  /// The referees [search] returns.
  final List<RefereeCandidate> candidates;

  /// Favourite referee ids per league id.
  final Map<String, Set<String>> favourites;

  AppError? searchError;
  AppError? addError;
  AppError? removeError;

  @override
  Future<Result<List<RefereeCandidate>>> search(
    String leagueId, {
    String query = '',
  }) async {
    recorder.record('search', [leagueId, query]);
    if (searchError != null) return Err(searchError!);
    final leagueFavourites = favourites[leagueId] ?? const <String>{};
    return Ok([
      for (final candidate in candidates)
        RefereeCandidate(
          userId: candidate.userId,
          displayName: candidate.displayName,
          avatarUrl: candidate.avatarUrl,
          isFavourite: leagueFavourites.contains(candidate.userId),
        ),
    ]);
  }

  @override
  Future<Result<void>> add(String leagueId, String refereeUserId) async {
    recorder.record('add', [leagueId, refereeUserId]);
    if (addError != null) return Err(addError!);
    final known = candidates.any((c) => c.userId == refereeUserId);
    if (!known) return const Err(Conflict(ConflictKind.businessRuleViolation));
    favourites.putIfAbsent(leagueId, () => <String>{}).add(refereeUserId);
    return okVoid();
  }

  @override
  Future<Result<void>> remove(String leagueId, String refereeUserId) async {
    recorder.record('remove', [leagueId, refereeUserId]);
    if (removeError != null) return Err(removeError!);
    favourites[leagueId]?.remove(refereeUserId);
    return okVoid();
  }
}
