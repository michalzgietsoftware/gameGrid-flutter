import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:game_grid/controllers/my_statistics_grants_controller.dart';
import 'package:game_grid/domain/build_info.dart';
import 'package:game_grid/domain/feature_flags.dart';
import 'package:game_grid/l10n/generated/app_localizations_en.dart';
import 'package:game_grid/l10n/generated/app_localizations_pl.dart';
import 'package:game_grid/models/statistics_grant.dart';
import 'package:game_grid/pages/profile/statistics_grants_section.dart';

import '../../fakes/fake_preferences_service.dart';
import '../../fakes/fake_statistics_access_service.dart';
import '../../helpers/bundled_fonts.dart';
import '../../helpers/pump_app.dart';
import '../../helpers/test_dependencies.dart';

final _en = AppLocalizationsEn();
final _pl = AppLocalizationsPl();

MyStatisticsGrant _mine(String id, String team, {String? label}) =>
    MyStatisticsGrant(
      id: id,
      teamProfileId: 'tp-$id',
      teamName: team,
      matchId: label == null ? null : 'm-$id',
      matchLabel: label,
      grantedAt: DateTime.utc(2027, 1, 2),
    );

Future<FakeStatisticsAccessService> _load(
  WidgetTester tester,
  List<MyStatisticsGrant> grants, {
  Locale locale = const Locale('en'),
}) async {
  final service = FakeStatisticsAccessService(myGrants: grants);
  final controller = MyStatisticsGrantsController(service);
  addTearDown(controller.dispose);
  await controller.load();
  await pumpApp(
    tester,
    Scaffold(
      body: MediaQuery(
        data: const MediaQueryData(
          size: Size(320, 640),
          textScaler: TextScaler.linear(2),
        ),
        child: SingleChildScrollView(
          child: StatisticsGrantsSection(controller: controller),
        ),
      ),
    ),
    deps: fakeDependencies(
      preferences: FakePreferencesService(),
      flags: const FeatureFlags.allOn(),
      buildInfo: const BuildInfo(version: 'test', envName: 'local'),
      statisticsAccess: service,
    ),
    locale: locale,
  );
  await tester.pump();
  return service;
}

void main() {
  setUpAll(loadBundledRoboto);

  testWidgets('lists the team and the scope of each grant', (tester) async {
    await _load(tester, [
      _mine('1', 'Aces'),
      _mine('2', 'Wolves', label: 'Aces - Wolves'),
    ]);

    expect(find.text('Aces'), findsOneWidget);
    expect(find.text('Wolves'), findsOneWidget);
    expect(find.text(_en.statsAccessScopeAll), findsOneWidget);
    expect(find.text('Aces - Wolves'), findsOneWidget);
    expect(find.text(_en.statsAccessRemove), findsNWidgets(2));
  });

  testWidgets('the empty list shows the empty text', (tester) async {
    await _load(tester, const []);

    expect(find.text(_en.profileStatsICanReadEmpty), findsOneWidget);
    expect(find.text(_en.statsAccessRemove), findsNothing);
  });

  testWidgets('Remove revokes the grant and the row leaves the list', (
    tester,
  ) async {
    final service = await _load(tester, [_mine('1', 'Aces')]);

    await tester.tap(find.text(_en.statsAccessRemove));
    await tester.pumpAndSettle();

    expect(find.text('Aces'), findsNothing);
    expect(service.recorder.calls.last.args, ['1']);
  });

  for (final locale in [const Locale('en'), const Locale('pl')]) {
    testWidgets(
      'no overflow at 320 dp and text scale 2 (${locale.languageCode})',
      (tester) async {
        await _load(tester, [
          _mine('1', 'A very long team name for the profile list'),
        ], locale: locale);

        expect(tester.takeException(), isNull);
        expect(
          find.text(
            locale.languageCode == 'pl'
                ? _pl.profileStatsICanRead
                : _en.profileStatsICanRead,
          ),
          findsOneWidget,
        );
      },
    );
  }
}
