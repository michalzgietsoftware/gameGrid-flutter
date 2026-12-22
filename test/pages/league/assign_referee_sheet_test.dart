import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:game_grid/controllers/match_referee_controller.dart';
import 'package:game_grid/models/match_referee.dart';
import 'package:game_grid/models/referee_candidate.dart';
import 'package:game_grid/pages/league/assign_referee_sheet.dart';

import '../../fakes/fake_favourite_referee_service.dart';
import '../../fakes/fake_match_referee_service.dart';
import '../../helpers/bundled_fonts.dart';
import '../../helpers/pump_app.dart';
import '../../helpers/test_dependencies.dart';

const _league = 'league-1';
const _match = 'match-1';

class _Host extends StatelessWidget {
  const _Host({required this.controller});

  final MatchRefereeController controller;

  @override
  Widget build(BuildContext context) => Scaffold(
    body: Builder(
      builder: (context) => Center(
        child: ElevatedButton(
          onPressed: () => showAssignRefereeSheet(
            context,
            referees: controller,
            matchId: _match,
          ),
          child: const Text('open'),
        ),
      ),
    ),
  );
}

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

Future<void> _open(
  WidgetTester tester,
  MatchRefereeController c, {
  Locale locale = const Locale('en'),
}) async {
  await pumpApp(
    tester,
    _Host(controller: c),
    deps: testAppDependencies(),
    locale: locale,
  );
  await tester.tap(find.text('open'));
  await tester.pumpAndSettle();
}

void main() {
  setUpAll(loadBundledRoboto);

  testWidgets('favourites are listed first, then the search results', (
    tester,
  ) async {
    final t = _make(
      candidates: [
        const RefereeCandidate(userId: 'r2', displayName: 'Zed Second'),
        const RefereeCandidate(userId: 'f1', displayName: 'Anna Fav'),
      ],
      favourites: {
        _league: {'f1'},
      },
    );
    await t.c.load();
    await _open(tester, t.c);
    await tester.enterText(find.byType(TextField), 'Zed');
    await tester.pumpAndSettle();

    final favPos = tester.getTopLeft(find.text('Anna Fav')).dy;
    final resultPos = tester.getTopLeft(find.text('Zed Second')).dy;
    expect(favPos, lessThan(resultPos));
    expect(find.text('Favourite referees'), findsOneWidget);
  });

  testWidgets('typing under 3 characters makes no search call', (tester) async {
    final t = _make(
      candidates: [
        const RefereeCandidate(userId: 'r2', displayName: 'Kowalski'),
      ],
    );
    await t.c.load();
    await _open(tester, t.c);
    final before = t.favs.recorder.calls.length;

    await tester.enterText(find.byType(TextField), 'Ko');
    await tester.pumpAndSettle();

    expect(t.favs.recorder.calls.length, before);
    expect(find.text('Kowalski'), findsNothing);
  });

  testWidgets('3 characters search and show the results', (tester) async {
    final t = _make(
      candidates: [
        const RefereeCandidate(userId: 'r2', displayName: 'Kowalski'),
      ],
    );
    await t.c.load();
    await _open(tester, t.c);

    await tester.enterText(find.byType(TextField), 'Kow');
    await tester.pumpAndSettle();

    expect(t.favs.recorder.calls.last.args, [_league, 'Kow']);
    expect(find.text('Kowalski'), findsOneWidget);
  });

  testWidgets('a search with no result says so', (tester) async {
    final t = _make();
    await t.c.load();
    await _open(tester, t.c);

    await tester.enterText(find.byType(TextField), 'Nobody');
    await tester.pumpAndSettle();

    expect(find.text('No referees found'), findsOneWidget);
  });

  testWidgets('tapping a candidate assigns them and closes the sheet', (
    tester,
  ) async {
    final t = _make(
      candidates: [
        const RefereeCandidate(userId: 'r2', displayName: 'Kowalski'),
      ],
    );
    await t.c.load();
    await _open(tester, t.c);
    await tester.enterText(find.byType(TextField), 'Kow');
    await tester.pumpAndSettle();

    await tester.tap(find.text('Kowalski'));
    await tester.pumpAndSettle();

    expect(t.refs.recorder.countOf('assign'), 1);
    expect(find.text('Assign referee'), findsNothing);
    expect(t.c.refereeFor(_match)?.userId, 'r2');
  });

  testWidgets('the star adds a favourite', (tester) async {
    final t = _make(
      candidates: [
        const RefereeCandidate(userId: 'r2', displayName: 'Kowalski'),
      ],
    );
    await t.c.load();
    await _open(tester, t.c);
    await tester.enterText(find.byType(TextField), 'Kow');
    await tester.pumpAndSettle();

    await tester.tap(find.byTooltip('Add to favourites'));
    await tester.pumpAndSettle();

    expect(t.favs.recorder.countOf('add'), 1);
    expect(find.byTooltip('Remove from favourites'), findsOneWidget);
  });

  testWidgets('the active referee can be removed', (tester) async {
    final t = _make(
      rows: [
        const MatchReferee(
          matchId: _match,
          userId: 'r1',
          status: RefereeStatus.pending,
          displayName: 'Ann Ref',
        ),
      ],
    );
    await t.c.load();
    await _open(tester, t.c);

    await tester.tap(find.text('Remove referee'));
    await tester.pumpAndSettle();

    expect(t.refs.recorder.countOf('unassign'), 1);
    expect(find.text('Assign referee'), findsNothing);
  });

  for (final locale in [const Locale('en'), const Locale('pl')]) {
    testWidgets(
      'no overflow at 320 dp and text scale 2 (${locale.languageCode})',
      (tester) async {
        tester.view.physicalSize = const Size(320, 640);
        tester.view.devicePixelRatio = 1;
        addTearDown(tester.view.reset);
        final t = _make(
          rows: [
            const MatchReferee(
              matchId: _match,
              userId: 'r1',
              status: RefereeStatus.pending,
              displayName: 'Bartłomiej Wiśniewski-Longname',
            ),
          ],
          candidates: [
            const RefereeCandidate(
              userId: 'f1',
              displayName: 'Katarzyna Kowalczyk-Nowakowska Extra Long',
              isFavourite: true,
            ),
            const RefereeCandidate(
              userId: 'r2',
              displayName: 'Mikołaj Dąbrowski-Zieliński Very Long Name',
            ),
          ],
          favourites: {
            _league: {'f1'},
          },
        );
        await t.c.load();
        await tester.pumpWidget(const SizedBox.shrink());
        await pumpApp(
          tester,
          MediaQuery(
            data: const MediaQueryData(textScaler: TextScaler.linear(2)),
            child: _Host(controller: t.c),
          ),
          deps: testAppDependencies(),
          locale: locale,
        );
        await tester.tap(find.text('open'));
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);
      },
    );
  }
}
