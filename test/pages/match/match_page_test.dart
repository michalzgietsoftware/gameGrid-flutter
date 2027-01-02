import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:game_grid/domain/app_error.dart';
import 'package:game_grid/domain/result.dart';
import 'package:game_grid/models/match.dart';
import 'package:game_grid/models/match_detail.dart';
import 'package:game_grid/models/set_scores.dart';
import 'package:game_grid/pages/match/match_page.dart';
import 'package:game_grid/pages/not_found_page.dart';
import 'package:game_grid/router/routes.dart';
import 'package:go_router/go_router.dart';

import 'package:game_grid/components/back_overlay_button.dart';
import 'package:game_grid/components/team_avatar.dart';
import 'package:game_grid/models/app_user.dart';

import '../../fakes/fake_auth_service.dart';
import '../../fakes/fake_match_service.dart';
import '../../helpers/bundled_fonts.dart';
import '../../helpers/pump_router.dart';
import '../../helpers/test_dependencies.dart';

const _matchId = 'm1';

/// A match at a local wall-clock time (Monday 7 December 2026, 10:30 local).
Match _match({
  MatchStatus status = MatchStatus.scheduled,
  int? homeScore,
  int? awayScore,
  SetScores? setScores,
  String? homeLogo,
  String home = 'Red Hawks',
  String away = 'Blue Foxes',
}) => Match(
  id: _matchId,
  scheduledAt: DateTime(2026, 12, 7, 10, 30).toUtc(),
  status: status,
  homeTeam: MatchTeam(id: 't1', name: home, logoUrl: homeLogo),
  awayTeam: MatchTeam(id: 't2', name: away),
  homeScore: homeScore,
  awayScore: awayScore,
  setScores: setScores,
);

MatchDetail _detail(Match match, {bool isPublic = true}) => MatchDetail(
  match: match,
  league: LeagueInfo(
    id: 'l1',
    name: 'Summer Cup',
    seasonName: 'Season 2027',
    ownerId: 'owner',
    isPublic: isPublic,
  ),
);

const _finishedSets = SetScores(
  sets: [
    SetScore(home: 25, away: 20),
    SetScore(home: 18, away: 25),
    SetScore(home: 25, away: 18),
  ],
);

const _owner = AppUser(id: 'owner', email: 'owner@example.com');
const _other = AppUser(id: 'other', email: 'other@example.com');

/// Mounts the match page at the match route, with the admin and public league routes as
/// destinations. [signedIn] is the session user (null = anonymous visitor).
Future<GoRouter> _pump(
  WidgetTester tester, {
  required FakeMatchService matches,
  Locale locale = const Locale('en'),
  AppUser? signedIn,
}) {
  final deps = testAppDependencies(matches: matches);
  (deps.auth as FakeAuthService).currentUser = signedIn;
  deps.session.start();
  return pumpTestRouter(
    tester,
    deps: deps,
    location: Routes.matchPath(_matchId),
    locale: locale,
    routes: [
      GoRoute(
        path: Routes.match,
        builder: (context, state) =>
            MatchPage(matchId: state.pathParameters['matchId']!),
      ),
      GoRoute(
        path: Routes.league,
        builder: (context, state) => const Scaffold(body: Text('LEAGUE PAGE')),
      ),
      GoRoute(
        path: Routes.publicLeague,
        builder: (context, state) =>
            const Scaffold(body: Text('PUBLIC LEAGUE PAGE')),
      ),
    ],
  );
}

/// Team logos (the app bar's brand image is an asset, not a network image).
Finder _networkImages() =>
    find.byWidgetPredicate((w) => w is Image && w.image is NetworkImage);

/// A phone-width view at [textScale]; the page must lay out without errors.
void _narrow(WidgetTester tester, {double textScale = 1}) {
  tester.view.physicalSize = const Size(320, 800);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  tester.platformDispatcher.textScaleFactorTestValue = textScale;
  addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
}

const _longHome = 'Ostrowiec Wielkopolski Volleyball Extraordinary Club';
const _longAway = 'Międzyrzec Podlaski Siatkarski Klub Akademicki';

const _fiveSets = SetScores(
  sets: [
    SetScore(home: 25, away: 23),
    SetScore(home: 21, away: 25),
    SetScore(home: 25, away: 27),
    SetScore(home: 26, away: 24),
    SetScore(home: 15, away: 12),
  ],
);

void main() {
  setUpAll(loadBundledRoboto);

  group('MatchPage', () {
    testWidgets('finished match shows H:A, set chips and FINISHED', (
      tester,
    ) async {
      final matches = FakeMatchService()
        ..detailResult = Ok(
          _detail(
            _match(
              status: MatchStatus.finished,
              homeScore: 2,
              awayScore: 1,
              setScores: _finishedSets,
            ),
          ),
        );
      await _pump(tester, matches: matches);
      await tester.pumpAndSettle();

      expect(find.text('2:1'), findsOneWidget);
      expect(find.text('25:20'), findsOneWidget);
      expect(find.text('18:25'), findsOneWidget);
      expect(find.text('25:18'), findsOneWidget);
      expect(find.text('FINISHED'), findsOneWidget);
      expect(find.text('SCHEDULED'), findsNothing);
    });

    testWidgets('at 1100 dp the score is bigger than the names and the chips '
        'sit in one row (S168)', (tester) async {
      tester.view.physicalSize = const Size(1100, 800);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      final matches = FakeMatchService()
        ..detailResult = Ok(
          _detail(
            _match(
              status: MatchStatus.finished,
              homeScore: 2,
              awayScore: 1,
              setScores: _finishedSets,
            ),
          ),
        );
      await _pump(tester, matches: matches);
      await tester.pumpAndSettle();

      final score = tester.widget<Text>(find.text('2:1'));
      final name = tester.widget<Text>(find.text('Red Hawks'));
      expect(score.style!.fontSize!, greaterThan(name.style?.fontSize ?? 14));
      final tops = {
        for (final text in ['25:20', '18:25', '25:18'])
          tester.getTopLeft(find.text(text)).dy,
      };
      expect(tops, hasLength(1));
      expect(tester.takeException(), isNull);
    });

    for (final width in [840.0, 1100.0]) {
      testWidgets('a finished 3:2 match keeps all five set chips in one row at '
          '${width.toInt()} dp (S168)', (tester) async {
        tester.view.physicalSize = Size(width, 800);
        tester.view.devicePixelRatio = 1;
        addTearDown(tester.view.reset);
        final matches = FakeMatchService()
          ..detailResult = Ok(
            _detail(
              _match(
                status: MatchStatus.finished,
                homeScore: 3,
                awayScore: 2,
                setScores: _fiveSets,
              ),
            ),
          );
        await _pump(tester, matches: matches);
        await tester.pumpAndSettle();

        final tops = {
          for (final text in ['25:23', '21:25', '25:27', '26:24', '15:12'])
            tester.getTopLeft(find.text(text)).dy,
        };
        expect(tops, hasLength(1));
        expect(tester.takeException(), isNull);
      });
    }

    testWidgets('scheduled match shows the local date, time and SCHEDULED', (
      tester,
    ) async {
      final matches = FakeMatchService()..detailResult = Ok(_detail(_match()));
      await _pump(tester, matches: matches);
      await tester.pumpAndSettle();

      expect(find.textContaining('December 7, 2026'), findsOneWidget);
      expect(find.textContaining('10:30'), findsOneWidget);
      expect(find.text('SCHEDULED'), findsOneWidget);
      expect(find.text('FINISHED'), findsNothing);
      expect(find.text(':'), findsNothing);
    });

    testWidgets('a team without a logo shows the brand TeamAvatar (S167)', (
      tester,
    ) async {
      final matches = FakeMatchService()..detailResult = Ok(_detail(_match()));
      await _pump(tester, matches: matches);
      await tester.pumpAndSettle();

      expect(find.byType(TeamAvatar), findsNWidgets(2));
      expect(find.text('R'), findsNothing);
      expect(find.text('B'), findsNothing);
      expect(_networkImages(), findsNothing);
    });

    testWidgets(
      'a team with a logo shows the image instead of the brand image',
      (tester) async {
        final matches = FakeMatchService()
          ..detailResult = Ok(
            _detail(_match(homeLogo: 'https://cdn.example/hawk.png')),
          );
        await _pump(tester, matches: matches);
        // The image request fails in tests; read the letter only after it settles.
        await tester.pump();

        expect(_networkImages(), findsOneWidget);
        expect(find.text('R'), findsNothing);
      },
    );

    testWidgets('anonymous league link pushes the public league page', (
      tester,
    ) async {
      final matches = FakeMatchService()..detailResult = Ok(_detail(_match()));
      final router = await _pump(tester, matches: matches);
      await tester.pumpAndSettle();

      expect(find.text('Summer Cup - Season 2027'), findsOneWidget);
      await tester.tap(find.text('Summer Cup - Season 2027'));
      await tester.pumpAndSettle();

      expect(find.text('PUBLIC LEAGUE PAGE'), findsOneWidget);
      expect(find.text('LEAGUE PAGE'), findsNothing);
      // Pushed, not replaced: the system back returns to the match page.
      router.pop();
      await tester.pumpAndSettle();
      expect(find.text('PUBLIC LEAGUE PAGE'), findsNothing);
      expect(find.text('SCHEDULED'), findsOneWidget);
    });

    testWidgets(
      'signed-in non-owner league link goes to the public league page',
      (tester) async {
        final matches = FakeMatchService()
          ..detailResult = Ok(_detail(_match()));
        await _pump(tester, matches: matches, signedIn: _other);
        await tester.pumpAndSettle();

        await tester.tap(find.text('Summer Cup - Season 2027'));
        await tester.pumpAndSettle();

        expect(find.text('PUBLIC LEAGUE PAGE'), findsOneWidget);
        expect(find.text('LEAGUE PAGE'), findsNothing);
      },
    );

    testWidgets('owner league link goes to the admin league page', (
      tester,
    ) async {
      final matches = FakeMatchService()..detailResult = Ok(_detail(_match()));
      await _pump(tester, matches: matches, signedIn: _owner);
      await tester.pumpAndSettle();

      await tester.tap(find.text('Summer Cup - Season 2027'));
      await tester.pumpAndSettle();

      expect(find.text('LEAGUE PAGE'), findsOneWidget);
      expect(find.text('PUBLIC LEAGUE PAGE'), findsNothing);
    });

    testWidgets('unknown match shows the 404 page', (tester) async {
      await _pump(tester, matches: FakeMatchService());
      await tester.pumpAndSettle();

      expect(find.byType(NotFoundPage), findsOneWidget);
    });

    testWidgets('a private league for a visitor is the 404 page', (
      tester,
    ) async {
      final matches = FakeMatchService()..detailResult = const Err(NotFound());
      await _pump(tester, matches: matches);
      await tester.pumpAndSettle();

      expect(find.byType(NotFoundPage), findsOneWidget);
      expect(find.text('Summer Cup - Season 2027'), findsNothing);
    });

    testWidgets('a network error shows the error view with Retry', (
      tester,
    ) async {
      final matches = FakeMatchService()..detailResult = const Err(Network());
      await _pump(tester, matches: matches);
      await tester.pumpAndSettle();

      expect(find.byType(NotFoundPage), findsNothing);
      expect(find.text('Red Hawks'), findsNothing);
      expect(find.text('Retry'), findsOneWidget);

      matches.detailResult = Ok(_detail(_match()));
      await tester.tap(find.text('Retry'));
      await tester.pumpAndSettle();

      expect(find.text('Red Hawks'), findsOneWidget);
    });

    testWidgets('Polish labels', (tester) async {
      final matches = FakeMatchService()
        ..detailResult = Ok(
          _detail(
            _match(status: MatchStatus.finished, homeScore: 3, awayScore: 0),
          ),
        );
      await _pump(tester, matches: matches, locale: const Locale('pl'));
      await tester.pumpAndSettle();

      expect(find.text('ZAKOŃCZONY'), findsOneWidget);
      expect(find.text('3:0'), findsOneWidget);
      expect(find.text('Summer Cup - Season 2027'), findsOneWidget);
    });

    for (final locale in const [Locale('en'), Locale('pl')]) {
      testWidgets(
        '320 dp, text scale 2, long names and five sets (${locale.languageCode})',
        (tester) async {
          _narrow(tester, textScale: 2);
          final matches = FakeMatchService()
            ..detailResult = Ok(
              _detail(
                _match(
                  status: MatchStatus.finished,
                  homeScore: 3,
                  awayScore: 2,
                  setScores: _fiveSets,
                  home: _longHome,
                  away: _longAway,
                ),
              ),
            );
          await _pump(tester, matches: matches, locale: locale);
          await tester.pumpAndSettle();

          expect(tester.takeException(), isNull);
          expect(find.text(_longHome), findsOneWidget);
          expect(find.text('25:23'), findsOneWidget);
        },
      );

      testWidgets(
        '320 dp, text scale 2, scheduled long date (${locale.languageCode})',
        (tester) async {
          _narrow(tester, textScale: 2);
          final matches = FakeMatchService()
            ..detailResult = Ok(
              _detail(_match(home: _longHome, away: _longAway)),
            );
          await _pump(tester, matches: matches, locale: locale);
          await tester.pumpAndSettle();

          expect(tester.takeException(), isNull);
        },
      );
    }

    testWidgets('scores and sets are read as "to" labels, not raw text', (
      tester,
    ) async {
      final matches = FakeMatchService()
        ..detailResult = Ok(
          _detail(
            _match(
              status: MatchStatus.finished,
              homeScore: 2,
              awayScore: 1,
              setScores: _finishedSets,
            ),
          ),
        );
      await _pump(tester, matches: matches);
      await tester.pumpAndSettle();

      expect(find.bySemanticsLabel('2 to 1'), findsOneWidget);
      expect(find.bySemanticsLabel('25 to 20'), findsOneWidget);
    });

    testWidgets('FINISHED without both scores shows no -:- score', (
      tester,
    ) async {
      final matches = FakeMatchService()
        ..detailResult = Ok(
          _detail(_match(status: MatchStatus.finished, homeScore: 2)),
        );
      await _pump(tester, matches: matches);
      await tester.pumpAndSettle();

      expect(find.textContaining(':-'), findsNothing);
      expect(find.textContaining('-:'), findsNothing);
      expect(find.textContaining('December 7, 2026'), findsOneWidget);
      expect(find.text('FINISHED'), findsOneWidget);
    });

    testWidgets(
      'the back overlay goes to the public league page for a visitor',
      (tester) async {
        final matches = FakeMatchService()
          ..detailResult = Ok(_detail(_match()));
        final router = await _pump(tester, matches: matches);
        await tester.pumpAndSettle();

        await tester.tap(find.byType(BackOverlayButton));
        await tester.pumpAndSettle();

        expect(currentLocation(router), Routes.publicLeaguePath('l1'));
      },
    );

    testWidgets(
      'the back overlay goes to the admin league page for the owner',
      (tester) async {
        final matches = FakeMatchService()
          ..detailResult = Ok(_detail(_match()));
        final router = await _pump(tester, matches: matches, signedIn: _owner);
        await tester.pumpAndSettle();

        await tester.tap(find.byType(BackOverlayButton));
        await tester.pumpAndSettle();

        expect(currentLocation(router), Routes.leaguePath('l1'));
      },
    );
  });
}
