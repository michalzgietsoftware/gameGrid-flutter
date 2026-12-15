import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:game_grid/components/error_view.dart';
import 'package:game_grid/controllers/invitations_controller.dart';
import 'package:game_grid/domain/app_error.dart';
import 'package:game_grid/domain/build_info.dart';
import 'package:game_grid/domain/feature_flags.dart';
import 'package:game_grid/l10n/generated/app_localizations.dart';
import 'package:game_grid/models/league_invitation.dart';
import 'package:game_grid/models/league_member.dart';
import 'package:game_grid/pages/league/pending_invitations_section.dart';
import 'package:intl/intl.dart';

import '../../fakes/fake_invitation_service.dart';
import '../../fakes/fake_preferences_service.dart';
import '../../helpers/bundled_fonts.dart';
import '../../helpers/pump_app.dart';
import '../../helpers/test_dependencies.dart';

final DateTime _now = DateTime.now();

LeagueInvitation _fresh(
  String id,
  String email, {
  LeagueRole role = LeagueRole.viewer,
}) => LeagueInvitation(
  id: id,
  email: email,
  role: role,
  createdAt: _now,
  expiresAt: _now.add(const Duration(days: 7)),
);

LeagueInvitation _expired(String id, String email) => LeagueInvitation(
  id: id,
  email: email,
  role: LeagueRole.admin,
  createdAt: _now.subtract(const Duration(days: 8)),
  expiresAt: _now.subtract(const Duration(days: 1)),
);

Future<InvitationsController> _pump(
  WidgetTester tester, {
  required FakeInvitationService service,
  Locale locale = const Locale('en'),
  double textScale = 1,
  double width = 800,
}) async {
  // The layout width comes from the test view, so the width is set on the view itself.
  tester.view.physicalSize = Size(width, 900);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
  final controller = InvitationsController(service, 'l1')..load();
  await pumpApp(
    tester,
    MediaQuery(
      data: MediaQueryData(
        size: Size(width, 900),
        textScaler: TextScaler.linear(textScale),
      ),
      // A Scaffold, as on every league page: the revoke snackbar needs a messenger with a scaffold.
      child: Scaffold(
        body: SingleChildScrollView(
          padding: const EdgeInsets.all(16),
          child: PendingInvitationsSection(controller: controller),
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
  await tester.pumpAndSettle();
  return controller;
}

void main() {
  setUpAll(loadBundledRoboto);

  final en = lookupAppLocalizations(const Locale('en'));

  testWidgets(
    'lists the address, the role and the expiry; an expired row says Expired',
    (tester) async {
      final service = FakeInvitationService(
        invitations: [
          _fresh('a', 'ann@example.test'),
          _expired('b', 'bob@example.test'),
        ],
      );
      await _pump(tester, service: service);

      expect(find.text(en.invitePendingTitle), findsOneWidget);
      expect(find.text('ann@example.test'), findsOneWidget);
      expect(find.text('bob@example.test'), findsOneWidget);
      expect(find.textContaining(en.roleAdmin), findsOneWidget);
      expect(
        find.text(
          '${en.roleViewer} · ${en.inviteValidUntil(DateFormat.yMMMd('en').format(_fresh('a', 'x').expiresAt.toLocal()))}',
        ),
        findsOneWidget,
      );
      expect(find.textContaining(en.inviteExpired), findsOneWidget);
    },
  );

  testWidgets('an empty list shows the empty line', (tester) async {
    await _pump(tester, service: FakeInvitationService());
    expect(find.text(en.invitePendingEmpty), findsOneWidget);
  });

  testWidgets('a failed load shows the error with Retry', (tester) async {
    final service = FakeInvitationService()..listError = const Network();
    await _pump(tester, service: service);
    expect(find.byType(ErrorView), findsOneWidget);
    expect(find.text(en.commonRetry), findsOneWidget);
  });

  testWidgets(
    'revoke asks first, removes the row and confirms with a snackbar',
    (tester) async {
      final service = FakeInvitationService(
        invitations: [
          _fresh('a', 'ann@example.test'),
          _fresh('b', 'bob@example.test'),
        ],
      );
      await _pump(tester, service: service);

      await tester.tap(find.byTooltip(en.inviteRevoke).first);
      await tester.pumpAndSettle();
      expect(find.text(en.inviteRevokeConfirm), findsOneWidget);
      expect(
        service.recorder.countOf('revoke'),
        0,
        reason: 'no call before the confirm',
      );

      await tester.tap(
        find.descendant(
          of: find.byType(AlertDialog),
          matching: find.byType(FilledButton),
        ),
      );
      await tester.pumpAndSettle();

      // The list is newest first, so the first revoke button belongs to bob (created last).
      expect(
        service.recorder.calls.singleWhere((c) => c.method == 'revoke').args,
        ['b'],
      );
      expect(find.text('bob@example.test'), findsNothing);
      expect(find.text('ann@example.test'), findsOneWidget);
      expect(find.text(en.inviteRevoked), findsOneWidget);
    },
  );

  testWidgets('cancel in the confirm dialog revokes nothing', (tester) async {
    final service = FakeInvitationService(
      invitations: [_fresh('a', 'ann@example.test')],
    );
    await _pump(tester, service: service);

    await tester.tap(find.byTooltip(en.inviteRevoke));
    await tester.pumpAndSettle();
    await tester.tap(find.text(en.commonCancel));
    await tester.pumpAndSettle();

    expect(service.recorder.countOf('revoke'), 0);
    expect(find.text('ann@example.test'), findsOneWidget);
  });

  testWidgets('each row has one label with address, role and expiry', (
    tester,
  ) async {
    final handle = tester.ensureSemantics();
    final service = FakeInvitationService(
      invitations: [_fresh('a', 'ann@example.test')],
    );
    await _pump(tester, service: service);

    final expiry = DateFormat.yMMMd('en')
        .format(_fresh('a', 'x').expiresAt.toLocal());
    expect(
      find.bySemanticsLabel(
        'ann@example.test, ${en.roleViewer}, ${en.inviteValidUntil(expiry)}',
      ),
      findsOneWidget,
    );
    handle.dispose();
  });

  for (final locale in const [Locale('en'), Locale('pl')]) {
    testWidgets(
      'no overflow at 320 dp and text scale 2 (${locale.languageCode})',
      (tester) async {
        final service = FakeInvitationService(
          invitations: [
            _fresh(
              'a',
              'a-very-long-invitee-address.that.keeps.going@example.test',
            ),
            _expired('b', 'bob@example.test'),
          ],
        );
        await _pump(
          tester,
          service: service,
          locale: locale,
          textScale: 2,
          width: 320,
        );
        expect(tester.takeException(), isNull);
        expect(
          find.byTooltip(lookupAppLocalizations(locale).inviteRevoke),
          findsWidgets,
        );
      },
    );
  }
}
