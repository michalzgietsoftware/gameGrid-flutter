import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:game_grid/controllers/base_controller.dart';
import 'package:game_grid/controllers/match_referee_controller.dart';
import 'package:game_grid/domain/app_error.dart';
import 'package:game_grid/domain/result.dart';
import 'package:game_grid/models/match_referee.dart';
import 'package:game_grid/models/referee_candidate.dart';

import '../fakes/fake_favourite_referee_service.dart';
import '../fakes/fake_match_referee_service.dart';

const _league = 'league-1';
const _m1 = 'match-1';
const _m2 = 'match-2';

MatchReferee _row(
  String match,
  String user,
  RefereeStatus status, {
  String? name,
}) => MatchReferee(
  matchId: match,
  userId: user,
  status: status,
  displayName: name,
);

RefereeCandidate _cand(String id, {String? name, bool fav = false}) =>
    RefereeCandidate(userId: id, displayName: name, isFavourite: fav);

({
  MatchRefereeController c,
  FakeMatchRefereeService refs,
  FakeFavouriteRefereeService favs,
})
_make({
  List<MatchReferee>? rows,
  List<RefereeCandidate>? candidates,
  Map<String, Set<String>>? favourites,
}) {
  final refs = FakeMatchRefereeService(rows: rows);
  final favs = FakeFavouriteRefereeService(
    candidates: candidates,
    favourites: favourites,
  );
  return (
    c: MatchRefereeController(_league, refs, favs),
    refs: refs,
    favs: favs,
  );
}

/// Favourites fake whose search waits for [gate], so a test can finish an older search late.
class _GatedFavourites extends FakeFavouriteRefereeService {
  _GatedFavourites(this.gate, {super.candidates});

  final Future<void> gate;

  @override
  Future<Result<List<RefereeCandidate>>> search(
    String leagueId, {
    String query = '',
  }) async {
    await gate;
    return super.search(leagueId, query: query);
  }
}

void main() {
  group('assignments', () {
    test('load fills refereeFor from the league rows', () async {
      final t = _make(
        rows: [_row(_m1, 'r1', RefereeStatus.pending, name: 'Ann')],
      );
      expect(t.c.state, ViewState.idle);
      await t.c.load();
      expect(t.c.state, ViewState.ready);
      expect(t.c.refereeFor(_m1)?.userId, 'r1');
      expect(t.c.refereeFor(_m2), isNull);
      expect(t.refs.recorder.countOf('listForLeague'), 1);
    });

    test('a load error keeps the error state for the retry', () async {
      final t = _make();
      t.refs.listError = const Forbidden();
      await t.c.load();
      expect(t.c.state, ViewState.error);
      expect(t.c.error, const Forbidden());
    });

    test('assign calls the service, then reloads the rows', () async {
      final t = _make(candidates: [_cand('r1')]);
      await t.c.load();
      final result = await t.c.assign(_m1, 'r1');
      expect(result, isA<Ok<void>>());
      expect(t.refs.recorder.countOf('assign'), 1);
      expect(t.c.refereeFor(_m1)?.status, RefereeStatus.pending);
      expect(t.refs.recorder.countOf('listForLeague'), 2);
    });

    test('a refused assign returns its error and keeps the rows', () async {
      final t = _make(rows: [_row(_m1, 'r1', RefereeStatus.confirmed)]);
      await t.c.load();
      final result = await t.c.assign(_m1, 'r2');
      expect(
        (result as Err<void>).error,
        const Conflict(ConflictKind.matchAlreadyHasReferee),
      );
      expect(t.c.refereeFor(_m1)?.userId, 'r1');
    });

    test('unassign revokes the active row and reloads', () async {
      final t = _make(rows: [_row(_m1, 'r1', RefereeStatus.pending)]);
      await t.c.load();
      final result = await t.c.unassign(_m1);
      expect(result, isA<Ok<void>>());
      expect(t.c.refereeFor(_m1)?.status, RefereeStatus.revoked);
    });

    test('a second change for the same match while one is in flight is refused without a call', () async {
      final t = _make(candidates: [_cand('r1')]);
      await t.c.load();
      final first = t.c.assign(_m1, 'r1');
      final second = await t.c.assign(_m1, 'r1');
      expect(
        (second as Err<void>).error,
        const Conflict(ConflictKind.businessRuleViolation),
      );
      await first;
      expect(t.refs.recorder.countOf('assign'), 1);
      expect(t.c.isBusy(_m1), isFalse);
    });

    test(
      'a failed reload after a change keeps the list and sets refreshError',
      () async {
        final t = _make(rows: [_row(_m1, 'r1', RefereeStatus.pending)]);
        await t.c.load();
        t.refs.listError = const Network();
        await t.c.unassign(_m1);
        expect(t.c.refereeFor(_m1)?.status, RefereeStatus.pending);
        expect(t.c.refreshError, const Network());
      },
    );
  });

  group('picker', () {
    test('an empty query reads the favourites only', () async {
      final t = _make(
        candidates: [
          _cand('f1', name: 'Fav', fav: true),
          _cand('r2', name: 'Other'),
        ],
        favourites: {
          _league: {'f1'},
        },
      );
      await t.c.searchReferees('');
      expect(t.c.favourites.map((c) => c.userId), ['f1']);
      expect(t.c.candidates, isEmpty);
    });

    test(
      'a query of 3 or more characters searches; favourites are kept apart',
      () async {
        final t = _make(
          candidates: [
            _cand('f1', name: 'Kowal', fav: true),
            _cand('r2', name: 'Kowalski'),
          ],
          favourites: {
            _league: {'f1'},
          },
        );
        await t.c.searchReferees(' Kow ');
        expect(t.c.query, 'Kow');
        expect(t.favs.recorder.calls.last.args, [_league, 'Kow']);
        expect(t.c.favourites.map((c) => c.userId), ['f1']);
        expect(t.c.candidates.map((c) => c.userId), ['r2']);
      },
    );

    test('1 or 2 characters make no call', () async {
      final t = _make(candidates: [_cand('r2', name: 'Kowalski')]);
      await t.c.searchReferees('Ko');
      expect(t.favs.recorder.calls, isEmpty);
      expect(t.c.candidates, isEmpty);
    });

    test('a search error sets pickerError and keeps the lists', () async {
      final t = _make(candidates: [_cand('r2', name: 'Kowalski')]);
      await t.c.searchReferees('Kow');
      t.favs.searchError = const Forbidden();
      await t.c.searchReferees('Kowa');
      expect(t.c.pickerError, const Forbidden());
      expect(t.c.candidates.map((c) => c.userId), ['r2']);
    });

    test('an answer still in flight is dropped when the query shrinks under 3 characters', () async {
      final gate = Completer<void>();
      final favs = _GatedFavourites(
        gate.future,
        candidates: [_cand('r2', name: 'Kowalski')],
      );
      final c = MatchRefereeController(
        _league,
        FakeMatchRefereeService(),
        favs,
      );

      final older = c.searchReferees('abc');
      await c.searchReferees('ab');
      gate.complete();
      await older;

      expect(c.query, 'ab');
      expect(c.candidates, isEmpty);
      expect(c.favourites, isEmpty);
      expect(c.searching, isFalse);
    });

    test('starring adds a favourite and removes it from the results', () async {
      final t = _make(candidates: [_cand('r2', name: 'Kowalski')]);
      await t.c.searchReferees('Kow');
      final result = await t.c.toggleFavourite(_cand('r2', name: 'Kowalski'));
      expect(result, isA<Ok<void>>());
      expect(t.c.favourites.map((c) => c.userId), ['r2']);
      expect(t.c.favourites.single.isFavourite, isTrue);
      expect(t.c.candidates, isEmpty);
    });

    test('unstarring removes the favourite and searches again when the query is long enough', () async {
      final t = _make(
        candidates: [_cand('f1', name: 'Kowal', fav: true)],
        favourites: {
          _league: {'f1'},
        },
      );
      await t.c.searchReferees('Kow');
      final before = t.favs.recorder.calls.length;
      await t.c.toggleFavourite(_cand('f1', name: 'Kowal', fav: true));
      expect(t.c.favourites, isEmpty);
      expect(t.favs.recorder.calls.length, before + 2);
      expect(t.favs.recorder.calls.last.method, 'search');
    });

    test('a failed star keeps the lists and sets pickerError', () async {
      final t = _make(candidates: [_cand('r2', name: 'Kowalski')]);
      t.favs.addError = const Forbidden();
      await t.c.searchReferees('Kow');
      final result = await t.c.toggleFavourite(_cand('r2', name: 'Kowalski'));
      expect((result as Err<void>).error, const Forbidden());
      expect(t.c.pickerError, const Forbidden());
      expect(t.c.favourites, isEmpty);
    });
  });
}
