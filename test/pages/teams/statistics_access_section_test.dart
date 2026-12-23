import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:game_grid/controllers/statistics_access_controller.dart';
import 'package:game_grid/domain/build_info.dart';
import 'package:game_grid/domain/feature_flags.dart';
import 'package:game_grid/l10n/generated/app_localizations_en.dart';
import 'package:game_grid/l10n/generated/app_localizations_pl.dart';
import 'package:game_grid/models/statistics_grant.dart';
import 'package:game_grid/pages/teams/statistics_access_section.dart';

import '../../fakes/fake_preferences_service.dart';
import '../../fakes/fake_statistics_access_service.dart';
import '../../helpers/bundled_fonts.dart';
import '../../helpers/pump_app.dart';
import '../../helpers/test_dependencies.dart';

final _en = AppLocalizationsEn();
final _pl = AppLocalizationsPl();

const _me = 'u-me';

FakeStatisticsAccessService _service({bool owner = true}) =>
    FakeStatisticsAccessService(
      grants: [
        StatisticsGrant(
          id: 'g1',
          userDisplayName: 'Ann Grant',
          grantedAt: DateTime.utc(2027, 1, 2),
        ),
        StatisticsGrant(
          id: 'g2',
          userDisplayName: 'Ben Match',
          matchId: 'm1',
          matchLabel: 'Aces - Wolves',
          grantedAt: DateTime.utc(2027, 1, 2),
        ),
      ],
      implicitReaders: [
        const ImplicitStatisticsReader(
          userId: 'u-owner',
          userDisplayName: 'Olga Owner',
          viaRole: 'owner',
        ),
        const ImplicitStatisticsReader(
          userId: 'u-coach',
          userDisplayName: 'Max Manager',
          viaRole: 'manager',
        ),
        if (owner)
          const ImplicitStatisticsReader(
            userId: _me,
            userDisplayName: 'Me',
            viaRole: 'owner',
          ),
      ],
      matches: const [
        StatisticsMatch(
          id: 'm1',
          leagueName: 'Summer',
          label: 'Aces - Wolves',
          status: 'SCHEDULED',
        ),
      ],
      registered: {
        'new@test.io': (userId: 'u-new', name: 'New Person'),
        'max@test.io': (userId: 'u-coach', name: 'Max Manager'),
      },
    );

Future<(StatisticsAccessController, FakeStatisticsAccessService)> _load(
  WidgetTester tester, {
  bool owner = true,
  Locale locale = const Locale('en'),
  Size size = const Size(320, 640),
}) async {
  final service = _service(owner: owner);
  final controller = StatisticsAccessController(
    'tp-1',
    service,
    currentUserId: owner ? _me : 'u-coach',
  );
  addTearDown(controller.dispose);
  await controller.load();
  await pumpApp(
    tester,
    Scaffold(
      body: MediaQuery(
        data: MediaQueryData(
          size: size,
          textScaler: const TextScaler.linear(2),
        ),
        child: SingleChildScrollView(
          child: StatisticsAccessSection(controller: controller),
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
  return (controller, service);
}

/// The Save button of the open add dialog (the section has its own button with the same text).
Finder _dialogSubmit() => find.descendant(
  of: find.byType(AlertDialog),
  matching: find.byType(FilledButton),
);

/// Scrolls the finder into the view first: the section sits under other content in the test surface.
Future<void> _tap(WidgetTester tester, Finder finder) async {
  await tester.ensureVisible(finder.first);
  await tester.pumpAndSettle();
  await tester.tap(finder.first);
}

void main() {
  setUpAll(loadBundledRoboto);

  testWidgets(
    'the owner sees via-role rows, grants with scope and the add and remove controls',
    (tester) async {
      await _load(tester);

      expect(find.text('Olga Owner'), findsOneWidget);
      expect(find.text('Max Manager'), findsOneWidget);
      expect(find.text(_en.statsAccessViaRole), findsWidgets);
      expect(find.text('Ann Grant'), findsOneWidget);
      expect(find.text(_en.statsAccessScopeAll), findsOneWidget);
      expect(find.text('Aces - Wolves'), findsOneWidget);
      expect(find.text(_en.statsAccessRemove), findsNWidgets(2));
      expect(find.text(_en.statsAccessAdd), findsOneWidget);
    },
  );

  testWidgets('a plain manager reads the list only: no add and no remove', (
    tester,
  ) async {
    await _load(tester, owner: false);

    expect(find.text('Ann Grant'), findsOneWidget);
    expect(find.text(_en.statsAccessRemove), findsNothing);
    expect(find.text(_en.statsAccessAdd), findsNothing);
  });

  testWidgets(
    'a grant to a registered user adds the row, showing the name only',
    (tester) async {
      await _load(tester);

      await _tap(tester, find.text(_en.statsAccessAdd));
      await tester.pumpAndSettle();
      await tester.enterText(find.byType(TextField), 'new@test.io');
      await _tap(tester, _dialogSubmit());
      await tester.pumpAndSettle();

      expect(find.text('New Person'), findsOneWidget);
      expect(find.text('new@test.io'), findsNothing);
    },
  );

  testWidgets(
    'an address that is not registered shows its text in the dialog',
    (tester) async {
      await _load(tester);

      await _tap(tester, find.text(_en.statsAccessAdd));
      await tester.pumpAndSettle();
      await tester.enterText(find.byType(TextField), 'nobody@test.io');
      await _tap(tester, _dialogSubmit());
      await tester.pumpAndSettle();

      expect(find.text(_en.statsAccessUserNotFound), findsOneWidget);
      expect(find.byType(AlertDialog), findsOneWidget);
    },
  );

  testWidgets(
    'a person with a role is refused with the already-has-access text',
    (tester) async {
      await _load(tester);

      await _tap(tester, find.text(_en.statsAccessAdd));
      await tester.pumpAndSettle();
      await tester.enterText(find.byType(TextField), 'max@test.io');
      await _tap(tester, _dialogSubmit());
      await tester.pumpAndSettle();

      expect(find.text(_en.statsAccessAlreadyHasAccess), findsOneWidget);
    },
  );

  testWidgets('one match needs a match before the add is possible', (
    tester,
  ) async {
    await _load(tester);

    await _tap(tester, find.text(_en.statsAccessAdd));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField), 'new@test.io');
    await _tap(tester, find.text(_en.statsAccessScopeMatch));
    await tester.pumpAndSettle();

    final submit = tester.widget<FilledButton>(_dialogSubmit());
    expect(submit.onPressed, isNull);

    await _tap(tester, find.byType(DropdownButtonFormField<String>));
    await tester.pumpAndSettle();
    await _tap(tester, find.text('Aces - Wolves (Summer)').last);
    await tester.pumpAndSettle();
    final enabled = tester.widget<FilledButton>(_dialogSubmit());
    expect(enabled.onPressed, isNotNull);
  });

  testWidgets('removing a grant takes its row away', (tester) async {
    final (_, service) = await _load(tester);

    await _tap(tester, find.text(_en.statsAccessRemove).first);
    await tester.pumpAndSettle();

    expect(find.text('Ann Grant'), findsNothing);
    expect(service.grants.map((g) => g.id), ['g2']);
  });

  testWidgets('the add dialog at 320 dp and text scale 2 has no overflow', (
    tester,
  ) async {
    await _load(tester);

    await _tap(tester, find.text(_en.statsAccessAdd));
    await tester.pumpAndSettle();
    await tester.tap(find.text(_en.statsAccessScopeMatch));
    await tester.pumpAndSettle();

    expect(find.byType(AlertDialog), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  for (final locale in [const Locale('en'), const Locale('pl')]) {
    testWidgets(
      'no overflow at 320 dp and text scale 2 (${locale.languageCode})',
      (tester) async {
        await _load(tester, locale: locale);
        expect(tester.takeException(), isNull);

        await _tap(
          tester,
          find.text(
            locale.languageCode == 'pl'
                ? _pl.statsAccessAdd
                : _en.statsAccessAdd,
          ),
        );
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);
      },
    );
  }
}
