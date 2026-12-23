import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:game_grid/domain/build_info.dart';
import 'package:game_grid/domain/feature_flags.dart';
import 'package:game_grid/l10n/generated/app_localizations_en.dart';
import 'package:game_grid/l10n/generated/app_localizations_pl.dart';
import 'package:game_grid/models/app_user.dart';
import 'package:game_grid/models/statistics_grant.dart';
import 'package:game_grid/pages/teams/statistics_access_page.dart';

import '../../fakes/fake_auth_service.dart';
import '../../fakes/fake_preferences_service.dart';
import '../../fakes/fake_statistics_access_service.dart';
import '../../helpers/bundled_fonts.dart';
import '../../helpers/pump_app.dart';
import '../../helpers/test_dependencies.dart';

final _en = AppLocalizationsEn();
final _pl = AppLocalizationsPl();

FakeStatisticsAccessService _service() => FakeStatisticsAccessService(
  grants: [
    StatisticsGrant(
      id: 'g1',
      userDisplayName: 'Ann Grant',
      grantedAt: DateTime.utc(2027, 1, 2),
    ),
  ],
  implicitReaders: const [
    ImplicitStatisticsReader(
      userId: 'u-owner',
      userDisplayName: 'Olga Owner',
      viaRole: 'owner',
    ),
    ImplicitStatisticsReader(
      userId: 'u-stat',
      userDisplayName: 'Sam Stat',
      viaRole: 'statistician',
    ),
    ImplicitStatisticsReader(
      userId: 'u-coach',
      userDisplayName: 'Max Manager',
      viaRole: 'manager',
    ),
  ],
);

/// Pumps the page for the signed-in user [me] (the session is started with that user).
Future<FakeStatisticsAccessService> _pump(
  WidgetTester tester, {
  required String me,
  Locale locale = const Locale('en'),
}) async {
  final service = _service();
  final deps = fakeDependencies(
    preferences: FakePreferencesService(),
    flags: const FeatureFlags.allOn(),
    buildInfo: const BuildInfo(version: 'test', envName: 'local'),
    statisticsAccess: service,
  );
  (deps.auth as FakeAuthService).currentUser = AppUser(
    id: me,
    email: 'me@test.io',
  );
  deps.session.start();
  await pumpApp(
    tester,
    MediaQuery(
      data: const MediaQueryData(
        size: Size(320, 640),
        textScaler: TextScaler.linear(2),
      ),
      child: const StatisticsAccessPage(teamProfileId: 'tp-1'),
    ),
    deps: deps,
    locale: locale,
  );
  await tester.pumpAndSettle();
  return service;
}

void main() {
  setUpAll(loadBundledRoboto);

  testWidgets(
    'a statistician who is not a manager gets the add and remove controls',
    (tester) async {
      await _pump(tester, me: 'u-stat');

      expect(find.text('Sam Stat'), findsOneWidget);
      expect(find.text(_en.statsAccessAdd), findsWidgets);
      expect(find.text(_en.statsAccessRemove), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets('a plain manager reads the page without the controls', (
    tester,
  ) async {
    await _pump(tester, me: 'u-coach');

    expect(find.text('Ann Grant'), findsOneWidget);
    expect(find.text(_en.statsAccessAdd), findsNothing);
    expect(find.text(_en.statsAccessRemove), findsNothing);
  });

  for (final locale in [const Locale('en'), const Locale('pl')]) {
    testWidgets(
      'no overflow at 320 dp and text scale 2 for a statistician (${locale.languageCode})',
      (tester) async {
        await _pump(tester, me: 'u-stat', locale: locale);

        expect(tester.takeException(), isNull);
        expect(
          find.text(
            locale.languageCode == 'pl'
                ? _pl.statsAccessRemove
                : _en.statsAccessRemove,
          ),
          findsOneWidget,
        );
      },
    );
  }
}
