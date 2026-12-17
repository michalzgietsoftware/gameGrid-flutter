import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:game_grid/components/error_view.dart';
import 'package:game_grid/domain/app_error.dart';
import 'package:game_grid/domain/build_info.dart';
import 'package:game_grid/domain/feature_flags.dart';
import 'package:game_grid/l10n/generated/app_localizations_en.dart';
import 'package:game_grid/l10n/generated/app_localizations_pl.dart';
import 'package:game_grid/services/preferences_service.dart';

import '../helpers/pump_app.dart';
import '../helpers/test_dependencies.dart';

class _NoopPreferences implements PreferencesService {
  @override
  Future<String?> getString(String key) async => null;

  @override
  Future<void> setString(String key, String value) async {}

  @override
  Future<void> remove(String key) async {}
}

final _deps = fakeDependencies(
  preferences: _NoopPreferences(),
  flags: const FeatureFlags.allOn(),
  buildInfo: const BuildInfo(version: 'v0.1.2', envName: 'local'),
);

final _en = AppLocalizationsEn();
final _pl = AppLocalizationsPl();

void main() {
  // Lifecycle (S22), schedule (S31, S84), result (S35), member (S122) and team link (S98) conflicts have their own text; every other kind shows the generic one.
  final lifecycleCases =
      <
        ConflictKind,
        (
          String Function(AppLocalizationsEn),
          String Function(AppLocalizationsPl),
        )
      >{
        ConflictKind.leagueStateForbidsArchive: (
          (l) => l.conflictArchivePlanned,
          (l) => l.conflictArchivePlanned,
        ),
        ConflictKind.leagueStateForbidsDelete: (
          (l) => l.conflictDeleteStarted,
          (l) => l.conflictDeleteStarted,
        ),
        ConflictKind.versionMismatch: (
          (l) => l.conflictVersionMismatch,
          (l) => l.conflictVersionMismatch,
        ),
        ConflictKind.invalidStatusTransition: (
          (l) => l.conflictInvalidStatusTransition,
          (l) => l.conflictInvalidStatusTransition,
        ),
        ConflictKind.leagueStateForbidsTeamChange: (
          (l) => l.conflictTeamsFrozen,
          (l) => l.conflictTeamsFrozen,
        ),
        ConflictKind.leagueStateForbidsStartDateChange: (
          (l) => l.conflictStartDateLocked,
          (l) => l.conflictStartDateLocked,
        ),
        ConflictKind.notEnoughTeams: (
          (l) => l.conflictNotEnoughTeams,
          (l) => l.conflictNotEnoughTeams,
        ),
        ConflictKind.tooManyTeams: (
          (l) => l.conflictTooManyTeams,
          (l) => l.conflictTooManyTeams,
        ),
        ConflictKind.scheduleAlreadyStarted: (
          (l) => l.conflictScheduleStarted,
          (l) => l.conflictScheduleStarted,
        ),
        ConflictKind.scheduleWindowInvalid: (
          (l) => l.conflictScheduleWindowInvalid,
          (l) => l.conflictScheduleWindowInvalid,
        ),
        ConflictKind.resultAlreadySubmitted: (
          (l) => l.conflictResultAlreadySubmitted,
          (l) => l.conflictResultAlreadySubmitted,
        ),
        ConflictKind.userNotFound: (
          (l) => l.memberUserNotFound,
          (l) => l.memberUserNotFound,
        ),
        ConflictKind.alreadyMember: (
          (l) => l.memberAlreadyMember,
          (l) => l.memberAlreadyMember,
        ),
        ConflictKind.rateLimited: (
          (l) => l.memberRateLimited,
          (l) => l.memberRateLimited,
        ),
        ConflictKind.teamAlreadyLinked: (
          (l) => l.appErrorTeamAlreadyLinked,
          (l) => l.appErrorTeamAlreadyLinked,
        ),
        ConflictKind.linkRequestPending: (
          (l) => l.appErrorLinkRequestPending,
          (l) => l.appErrorLinkRequestPending,
        ),
        ConflictKind.linkRequestNotPending: (
          (l) => l.appErrorLinkRequestNotPending,
          (l) => l.appErrorLinkRequestNotPending,
        ),
        ConflictKind.teamNotLinked: (
          (l) => l.appErrorTeamNotLinked,
          (l) => l.appErrorTeamNotLinked,
        ),
        ConflictKind.teamProfileNotFound: (
          (l) => l.appErrorTeamProfileNotFound,
          (l) => l.appErrorTeamProfileNotFound,
        ),
      };

  for (final entry in lifecycleCases.entries) {
    testWidgets('${entry.key.name} shows its EN text', (tester) async {
      await pumpApp(tester, ErrorView(error: Conflict(entry.key)), deps: _deps);

      expect(find.text(entry.value.$1(_en)), findsOneWidget);
      expect(find.text(_en.errorConflict), findsNothing);
    });

    testWidgets('${entry.key.name} shows its PL text', (tester) async {
      await pumpApp(
        tester,
        ErrorView(error: Conflict(entry.key)),
        deps: _deps,
        locale: const Locale('pl'),
      );

      expect(find.text(entry.value.$2(_pl)), findsOneWidget);
      expect(find.text(_pl.errorConflict), findsNothing);
    });
  }

  testWidgets('a non-lifecycle kind falls back to the generic text (EN)', (
    tester,
  ) async {
    await pumpApp(
      tester,
      const ErrorView(error: Conflict(ConflictKind.emailAlreadyRegistered)),
      deps: _deps,
    );

    expect(find.text(_en.errorConflict), findsOneWidget);
  });

  testWidgets('a non-lifecycle kind falls back to the generic text (PL)', (
    tester,
  ) async {
    await pumpApp(
      tester,
      const ErrorView(error: Conflict(ConflictKind.duplicateTeamName)),
      deps: _deps,
      locale: const Locale('pl'),
    );

    expect(find.text(_pl.errorConflict), findsOneWidget);
  });
}
