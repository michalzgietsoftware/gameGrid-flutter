import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:game_grid/controllers/match_detail_controller.dart';
import 'package:game_grid/controllers/match_live_controller.dart';
import 'package:game_grid/controllers/match_referee_controller.dart';
import 'package:game_grid/models/match.dart';
import 'package:game_grid/models/match_referee.dart';
import 'package:game_grid/pages/match/match_owner_section.dart';

import '../../fakes/fake_favourite_referee_service.dart';
import '../../fakes/fake_match_live_service.dart';
import '../../fakes/fake_match_referee_service.dart';
import '../../fakes/fake_match_service.dart';
import '../../helpers/bundled_fonts.dart';
import '../../helpers/pump_app.dart';
import '../../helpers/test_dependencies.dart';

const _league = 'league-1';

Match _match() => Match(
  id: 'm-1',
  scheduledAt: DateTime(2026, 12, 7, 10, 30).toUtc(),
  status: MatchStatus.scheduled,
  homeTeam: const MatchTeam(
    id: 't-1',
    name: 'Gdańskie Wiewiórki Volleyball Club Academy',
  ),
  awayTeam: const MatchTeam(
    id: 't-2',
    name: 'Blue Foxes Junior Team Academy Long',
  ),
);

void main() {
  setUpAll(loadBundledRoboto);

  testWidgets(
    'owner section shows the referee avatar and picker at 320 dp and text scale 2',
    (tester) async {
      tester.view.physicalSize = const Size(320, 640);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      final handle = tester.ensureSemantics();

      final refs = FakeMatchRefereeService(
        rows: [
          const MatchReferee(
            matchId: 'm-1',
            userId: 'r-1',
            status: RefereeStatus.confirmed,
            displayName: 'Ann',
          ),
        ],
      );
      final referees = MatchRefereeController(
        _league,
        refs,
        FakeFavouriteRefereeService(),
      );
      await referees.load();
      final detail = MatchDetailController(
        FakeMatchService(),
        'm-1',
        currentUserId: () => 'owner',
      );
      final live = MatchLiveController(
        FakeMatchLiveService(),
        detail,
        siteUrl: '',
      );

      await pumpApp(
        tester,
        MediaQuery(
          data: const MediaQueryData(textScaler: TextScaler.linear(2)),
          child: Scaffold(
            body: SingleChildScrollView(
              child: MatchOwnerSection(
                match: _match(),
                controller: live,
                siteUrl: '',
                leagueIsPublic: false,
                leagueIsArchived: false,
                referees: referees,
              ),
            ),
          ),
        ),
        deps: testAppDependencies(),
      );

      expect(find.bySemanticsLabel('Confirmed'), findsOneWidget);
      expect(find.text('Assign referee'), findsOneWidget);
      expect(tester.takeException(), isNull);
      handle.dispose();
      live.dispose();
      detail.dispose();
      referees.dispose();
    },
  );
}
