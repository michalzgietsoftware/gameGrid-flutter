import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:game_grid/components/app_logo.dart';
import 'package:game_grid/components/team_avatar.dart';
import 'package:game_grid/domain/build_info.dart';
import 'package:game_grid/domain/feature_flags.dart';
import 'package:game_grid/models/match.dart';
import 'package:game_grid/pages/match/match_team_block.dart';

import '../../fakes/fake_preferences_service.dart';
import '../../helpers/pump_app.dart';
import '../../helpers/test_dependencies.dart';

void main() {
  testWidgets('a team without a logo shows the brand TeamAvatar at 72 dp', (
    tester,
  ) async {
    await pumpApp(
      tester,
      const Scaffold(
        body: Center(
          child: MatchTeamBlock(
            team: MatchTeam(id: 't1', name: 'Red Hawks'),
          ),
        ),
      ),
      deps: fakeDependencies(
        preferences: FakePreferencesService(),
        flags: const FeatureFlags.allOn(),
        buildInfo: const BuildInfo(version: 'v0.6.0', envName: 'local'),
      ),
    );

    final avatar = find.byType(TeamAvatar);
    expect(avatar, findsOneWidget);
    expect(tester.widget<TeamAvatar>(avatar).logoUrl, isNull);
    expect(
      tester.getSize(
        find.descendant(of: avatar, matching: find.byType(ClipOval)),
      ),
      const Size(72, 72),
    );
    expect(find.text('Red Hawks'), findsOneWidget);
    expect(find.text('R'), findsNothing);
    final image = tester.widget<Image>(
      find.descendant(of: avatar, matching: find.byType(Image)),
    );
    expect((image.image as AssetImage).assetName, brandLogoAsset);
  });

  testWidgets(
    'the avatar adds no semantics: the block reads as the team name only',
    (tester) async {
      final handle = tester.ensureSemantics();
      await pumpApp(
        tester,
        Scaffold(
          body: Center(
            child: Semantics(
              identifier: 'match-home-team',
              child: const MatchTeamBlock(
                team: MatchTeam(id: 't1', name: 'Red Hawks'),
              ),
            ),
          ),
        ),
        deps: fakeDependencies(
          preferences: FakePreferencesService(),
          flags: const FeatureFlags.allOn(),
          buildInfo: const BuildInfo(version: 'v0.6.0', envName: 'local'),
        ),
      );

      final data = tester
          .getSemantics(find.bySemanticsIdentifier('match-home-team'))
          .getSemanticsData();
      expect(data.label, 'Red Hawks');
      expect(data.flagsCollection.isImage, isFalse);
      handle.dispose();
    },
  );
}
