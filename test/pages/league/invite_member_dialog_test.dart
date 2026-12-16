import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:game_grid/controllers/invitations_controller.dart';
import 'package:game_grid/domain/app_error.dart';
import 'package:game_grid/domain/build_info.dart';
import 'package:game_grid/domain/feature_flags.dart';
import 'package:game_grid/l10n/generated/app_localizations.dart';
import 'package:game_grid/models/league_member.dart';
import 'package:game_grid/pages/league/invite_member_dialog.dart';

import '../../fakes/fake_invitation_service.dart';
import '../../fakes/fake_preferences_service.dart';
import '../../helpers/bundled_fonts.dart';
import '../../helpers/pump_app.dart';
import '../../helpers/test_dependencies.dart';

/// Mounts a button that opens the invite dialog the way the Members tab does, and opens it. Returns the
/// controller so a test can read the recorded calls.
Future<InvitationsController> _open(
  WidgetTester tester, {
  required FakeInvitationService service,
  Locale locale = const Locale('en'),
  double textScale = 1,
}) async {
  final invitations = InvitationsController(service, 'l1');
  await pumpApp(
    tester,
    Builder(
      builder: (context) => MediaQuery(
        data: MediaQuery.of(context)
            .copyWith(textScaler: TextScaler.linear(textScale)),
        child: Center(
          child: ElevatedButton(
            onPressed: () =>
                showInviteMemberDialog(context, invitations: invitations),
            child: const Text('open'),
          ),
        ),
      ),
    ),
    locale: locale,
    deps: fakeDependencies(
      preferences: FakePreferencesService(),
      flags: const FeatureFlags.allOn(),
      buildInfo: const BuildInfo(version: 'v0.1.2', envName: 'local'),
    ),
  );
  await tester.pump();
  await tester.tap(find.text('open'));
  await tester.pumpAndSettle();
  return invitations;
}

Finder _submitIn(AppLocalizations l10n) => find.descendant(
  of: find.byType(AlertDialog),
  matching: find.widgetWithText(FilledButton, l10n.inviteSend),
);

void main() {
  setUpAll(loadBundledRoboto);

  final en = lookupAppLocalizations(const Locale('en'));

  testWidgets('defaults to admin and sends the trimmed address with the role', (
    tester,
  ) async {
    final service = FakeInvitationService();
    await _open(tester, service: service);

    await tester.enterText(find.byType(TextField), '  ann@example.test ');
    await tester.tap(_submitIn(en));
    await tester.pumpAndSettle();

    final call = service.recorder.calls.singleWhere(
      (c) => c.method == 'invite',
    );
    expect(call.args, ['l1', 'ann@example.test', LeagueRole.admin]);
    expect(find.byType(AlertDialog), findsNothing, reason: 'closes on success');
  });

  testWidgets('viewer can be chosen; the owner is never offered', (
    tester,
  ) async {
    final service = FakeInvitationService();
    await _open(tester, service: service);

    expect(find.text(en.roleOwner), findsNothing);
    await tester.tap(find.text(en.roleViewer));
    await tester.pump();
    await tester.enterText(find.byType(TextField), 'ann@example.test');
    await tester.tap(_submitIn(en));
    await tester.pumpAndSettle();

    final call = service.recorder.calls.singleWhere(
      (c) => c.method == 'invite',
    );
    expect(call.args.last, LeagueRole.viewer);
  });

  testWidgets('an empty or invalid address is refused with no call', (
    tester,
  ) async {
    final service = FakeInvitationService();
    await _open(tester, service: service);

    await tester.tap(_submitIn(en));
    await tester.pump();
    expect(find.text(en.commonRequired(en.membersInviteEmail)), findsOneWidget);

    await tester.enterText(find.byType(TextField), 'not-an-address');
    await tester.tap(_submitIn(en));
    await tester.pump();
    expect(find.text(en.validationEmailInvalid), findsOneWidget);

    expect(service.recorder.countOf('invite'), 0);
    expect(find.byType(AlertDialog), findsOneWidget);
  });

  testWidgets('a pending duplicate keeps the dialog open with its message', (
    tester,
  ) async {
    final service = FakeInvitationService();
    await _open(tester, service: service);
    service.inviteError = const Conflict(
      ConflictKind.invitationDuplicatePending,
    );

    await tester.enterText(find.byType(TextField), 'ann@example.test');
    await tester.tap(_submitIn(en));
    await tester.pumpAndSettle();

    expect(find.byType(AlertDialog), findsOneWidget);
    expect(find.text(en.inviteDuplicatePending), findsOneWidget);
  });

  testWidgets(
    'a member already in the league and a rate limit show their texts',
    (tester) async {
      final service = FakeInvitationService(
        membersEmails: {'ann@example.test'},
      );
      await _open(tester, service: service);

      await tester.enterText(find.byType(TextField), 'ann@example.test');
      await tester.tap(_submitIn(en));
      await tester.pumpAndSettle();
      expect(find.text(en.memberAlreadyMember), findsOneWidget);

      service.membersEmails.clear();
      service.inviteError = const Conflict(ConflictKind.rateLimited);
      await tester.tap(_submitIn(en));
      await tester.pumpAndSettle();
      expect(find.text(en.memberRateLimited), findsOneWidget);
      expect(find.byType(AlertDialog), findsOneWidget);
    },
  );

  testWidgets('Cancel closes without a call', (tester) async {
    final service = FakeInvitationService();
    await _open(tester, service: service);

    await tester.tap(find.text(en.commonCancel));
    await tester.pumpAndSettle();

    expect(find.byType(AlertDialog), findsNothing);
    expect(service.recorder.countOf('invite'), 0);
  });

  testWidgets('no overflow at 320 dp with text scale 2 in Polish', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(320 * 3, 640 * 3);
    tester.view.devicePixelRatio = 3;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final service = FakeInvitationService();
    final pl = lookupAppLocalizations(const Locale('pl'));
    await _open(
      tester,
      service: service,
      locale: const Locale('pl'),
      textScale: 2,
    );
    expect(find.text(pl.membersInviteHint), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}
