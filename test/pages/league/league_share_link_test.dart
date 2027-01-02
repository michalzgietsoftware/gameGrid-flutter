import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:game_grid/components/copy_link_button.dart';
import 'package:game_grid/models/league.dart';
import 'package:game_grid/pages/league/league_detail_page.dart';
import 'package:game_grid/router/routes.dart';
import 'package:go_router/go_router.dart';

import '../../fakes/fake_league_service.dart';
import '../../helpers/bundled_fonts.dart';
import '../../helpers/pump_router.dart';
import '../../helpers/test_dependencies.dart';

/// S115 and S166 on the owner's league page: one Share button (the dialog holds Copy link) for a public league, the private hint for a
/// private one, nothing for an archived league, nothing without SITE_URL, nothing for another user.
const _siteUrl = 'https://gamegrid.example/';
const _leagueId = 'l1';
const _publicUrl = 'https://gamegrid.example/public/leagues/l1';
const _hint = 'This league is private. Make it public to share a link.';
const _copyLabel = 'Copy link';
const _shareLabel = 'Share';

League _league({
  bool isPublic = true,
  bool archived = false,
  String userId = 'user-1',
}) {
  final created = DateTime.utc(2026, 1, 1, 12);
  return League(
    id: _leagueId,
    userId: userId,
    name: 'Summer Cup',
    seasonName: 'Season 2027',
    status: LeagueStatus.planned,
    startDate: DateTime.utc(2027, 3, 1, 12),
    isPublic: isPublic,
    createdAt: created,
    updatedAt: created,
    version: 1,
    archivedAt: archived ? DateTime.utc(2026, 6, 1, 12) : null,
  );
}

/// Mounts the league page for [_leagueId] as the route table does, with [league] owned by the
/// signed-in user (or by someone else when the test says so). Returns nothing: tests read the tree.
Future<void> _pumpLeaguePage(
  WidgetTester tester, {
  required League league,
  String siteUrl = _siteUrl,
  Locale locale = const Locale('en'),
}) async {
  final deps = testAppDependencies(
    leagues: FakeLeagueService(leagues: [league]),
    siteUrl: siteUrl,
  );
  await pumpTestRouter(
    tester,
    deps: deps,
    location: Routes.leaguePath(_leagueId),
    locale: locale,
    routes: [
      GoRoute(
        path: Routes.league,
        builder: (context, state) => LeagueDetailPage(
          leagueId: state.pathParameters['leagueId']!,
          tab: LeagueTab.fromQuery(
            state.uri.queryParameters[Routes.leagueTabQuery],
          ),
        ),
      ),
    ],
  );
  await tester.pumpAndSettle();
}

/// Routes Clipboard.setData through the test messenger and records the copied text.
void _mockClipboard(void Function(String text) onSet) {
  TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
      .setMockMethodCallHandler(SystemChannels.platform, (call) async {
        if (call.method == 'Clipboard.setData') {
          onSet((call.arguments as Map)['text'] as String);
        }
        return null;
      });
}

void main() {
  setUpAll(loadBundledRoboto);

  tearDown(() {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(SystemChannels.platform, null);
  });

  group('league page share link (S115)', () {
    testWidgets(
      'owner + public: one Share button; its dialog copies the exact public URL',
      (tester) async {
        String? copied;
        _mockClipboard((text) => copied = text);
        await _pumpLeaguePage(tester, league: _league());

        expect(find.text(_shareLabel), findsOneWidget);
        expect(find.byType(CopyLinkButton), findsNothing);
        expect(find.text(_hint), findsNothing);

        await tester.tap(find.text(_shareLabel));
        await tester.pumpAndSettle();
        expect(find.byType(CopyLinkButton), findsOneWidget);

        await tester.tap(find.text(_copyLabel));
        await tester.pump();

        expect(copied, _publicUrl);
        expect(find.text('Link copied'), findsOneWidget);
      },
    );

    testWidgets('owner + private: the hint shows and no copy button', (
      tester,
    ) async {
      await _pumpLeaguePage(tester, league: _league(isPublic: false));

      expect(find.text(_hint), findsOneWidget);
      expect(find.byType(CopyLinkButton), findsNothing);
      expect(find.text(_shareLabel), findsNothing);
    });

    testWidgets('archived league: neither the button nor the hint', (
      tester,
    ) async {
      await _pumpLeaguePage(tester, league: _league(archived: true));

      expect(find.byType(CopyLinkButton), findsNothing);
      expect(find.text(_hint), findsNothing);
    });

    testWidgets('an empty SITE_URL builds no button for a public league', (
      tester,
    ) async {
      await _pumpLeaguePage(tester, league: _league(), siteUrl: '');

      expect(find.byType(CopyLinkButton), findsNothing);
      expect(find.text(_hint), findsNothing);
    });

    testWidgets('another user\'s league is not found: no share control', (
      tester,
    ) async {
      await _pumpLeaguePage(tester, league: _league(userId: 'someone-else'));

      expect(find.byType(CopyLinkButton), findsNothing);
      expect(find.text(_hint), findsNothing);
    });

    testWidgets('owner + public has no overflow at 320 dp, text scale 2', (
      tester,
    ) async {
      tester.view.physicalSize = const Size(320, 640);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      tester.platformDispatcher.textScaleFactorTestValue = 2;
      addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);

      await _pumpLeaguePage(
        tester,
        league: _league(),
        locale: const Locale('pl'),
      );

      expect(tester.takeException(), isNull);
      await tester.drag(find.byType(NestedScrollView), const Offset(0, -300));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Udostępnij'));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      expect(find.byType(CopyLinkButton), findsOneWidget);
    });

    testWidgets('owner + private has no overflow at 320 dp, text scale 2', (
      tester,
    ) async {
      tester.view.physicalSize = const Size(320, 640);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      tester.platformDispatcher.textScaleFactorTestValue = 2;
      addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);

      await _pumpLeaguePage(
        tester,
        league: _league(isPublic: false),
        locale: const Locale('pl'),
      );

      expect(tester.takeException(), isNull);
      // The Polish hint: the English one is not on the page.
      expect(find.textContaining('prywatna'), findsOneWidget);
      expect(find.byType(CopyLinkButton), findsNothing);
    });
  });
}
