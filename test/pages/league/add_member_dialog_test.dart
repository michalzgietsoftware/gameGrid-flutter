import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:game_grid/controllers/members_controller.dart';
import 'package:game_grid/domain/app_error.dart';
import 'package:game_grid/domain/build_info.dart';
import 'package:game_grid/domain/feature_flags.dart';
import 'package:game_grid/domain/result.dart';
import 'package:game_grid/l10n/generated/app_localizations.dart';
import 'package:game_grid/models/league_member.dart';
import 'package:game_grid/pages/league/add_member_dialog.dart';

import '../../fakes/fake_league_member_service.dart';
import '../../fakes/fake_supabase_helpers.dart';
import '../../fakes/fake_preferences_service.dart';
import '../../helpers/bundled_fonts.dart';
import '../../helpers/pump_app.dart';
import '../../helpers/test_dependencies.dart';

const _league = 'l1';

/// Owner and viewer Ann; the confirmed accounts are the new person and Ann's address.
FakeLeagueMemberService _service() => FakeLeagueMemberService(
  membersByLeague: {
    _league: [
      LeagueMember(
        userId: 'owner',
        role: LeagueRole.owner,
        fullName: 'Olga Owner',
      ),
      LeagueMember(userId: 'ann', role: LeagueRole.viewer, fullName: 'Ann'),
    ],
  },
  userIdsByEmail: const {'new@example.com': 'new', 'ann@example.com': 'ann'},
);

/// The add call stays in flight until the test completes [gate] (the pending state).
class _GatedService extends FakeLeagueMemberService {
  _GatedService()
    : super(
        membersByLeague: {
          _league: const [
            LeagueMember(userId: 'owner', role: LeagueRole.owner),
          ],
        },
        userIdsByEmail: const {'new@example.com': 'new'},
      );

  final Completer<Result<void>> gate = Completer<Result<void>>();

  @override
  Future<Result<void>> addByEmail(
    String leagueId,
    String email,
    LeagueRole role,
  ) {
    recorder.record('addByEmail', [leagueId, email, role]);
    return gate.future;
  }
}

/// Mounts a button that opens the dialog the way the Members tab does, and opens it.
Future<MembersController> _open(
  WidgetTester tester, {
  required FakeLeagueMemberService service,
  Locale locale = const Locale('en'),
}) async {
  final members = MembersController(
    service,
    _league,
    callerRole: LeagueRole.owner,
  )..load();
  await pumpApp(
    tester,
    Builder(
      builder: (context) => Center(
        child: ElevatedButton(
          onPressed: () => showAddMemberDialog(context, members: members),
          child: const Text('open'),
        ),
      ),
    ),
    locale: locale,
    deps: fakeDependencies(
      preferences: FakePreferencesService(),
      flags: const FeatureFlags.allOn(),
      buildInfo: const BuildInfo(version: 'v0.1.2', envName: 'local'),
      leagueMembers: service,
    ),
  );
  await tester.pump();
  await tester.tap(find.text('open'));
  await tester.pumpAndSettle();
  return members;
}

/// The recorded add calls (the controller also lists the members after an add).
List<RecordedCall> _addCalls(FakeLeagueMemberService service) =>
    service.recorder.calls.where((c) => c.method == 'addByEmail').toList();

/// The Add member submit button inside the open dialog.
Finder _submitIn(AppLocalizations l10n) => find.descendant(
  of: find.byType(AlertDialog),
  matching: find.widgetWithText(FilledButton, l10n.membersAdd),
);

void main() {
  setUpAll(loadBundledRoboto);

  final l10n = lookupAppLocalizations(const Locale('en'));

  testWidgets('defaults to admin and adds through the controller', (
    tester,
  ) async {
    final service = _service();
    final members = await _open(tester, service: service);

    expect(find.byType(AlertDialog), findsOneWidget);
    await tester.enterText(find.byType(TextField), 'new@example.com');
    await tester.tap(_submitIn(l10n));
    await tester.pumpAndSettle();

    expect(service.recorder.countOf('addByEmail'), 1);
    expect(_addCalls(service).single.args, [
      _league,
      'new@example.com',
      LeagueRole.admin,
    ]);
    expect(members.members.map((m) => m.userId), contains('new'));
    expect(find.byType(AlertDialog), findsNothing);
  });

  testWidgets('viewer chosen in the role choice is sent', (tester) async {
    final service = _service();
    await _open(tester, service: service);

    await tester.tap(
      find.descendant(
        of: find.byType(AlertDialog),
        matching: find.text(l10n.roleViewer),
      ),
    );
    await tester.enterText(find.byType(TextField), 'new@example.com');
    await tester.tap(_submitIn(l10n));
    await tester.pumpAndSettle();

    expect(_addCalls(service).single.args.last, LeagueRole.viewer);
  });

  testWidgets('an invalid address is refused before any call', (tester) async {
    final service = _service();
    await _open(tester, service: service);

    await tester.enterText(find.byType(TextField), 'not-an-email');
    await tester.tap(_submitIn(l10n));
    await tester.pumpAndSettle();

    expect(find.text(l10n.validationEmailInvalid), findsOneWidget);
    expect(service.recorder.countOf('addByEmail'), 0);
  });

  testWidgets('an empty address is refused before any call', (tester) async {
    final service = _service();
    await _open(tester, service: service);

    await tester.tap(_submitIn(l10n));
    await tester.pumpAndSettle();

    expect(
      find.text(l10n.commonRequired(l10n.membersAddEmail)),
      findsOneWidget,
    );
    expect(service.recorder.countOf('addByEmail'), 0);
  });

  testWidgets(
    'an unknown address shows the mapped message and keeps the dialog open',
    (tester) async {
      await _open(tester, service: _service());

      await tester.enterText(find.byType(TextField), 'nobody@example.com');
      await tester.tap(_submitIn(l10n));
      await tester.pumpAndSettle();

      expect(find.byType(AlertDialog), findsOneWidget);
      expect(find.text(l10n.memberUserNotFound), findsOneWidget);
    },
  );

  testWidgets('an existing member shows the already-member message', (
    tester,
  ) async {
    final service = _service();
    await _open(tester, service: service);

    await tester.enterText(find.byType(TextField), 'ann@example.com');
    await tester.tap(_submitIn(l10n));
    await tester.pumpAndSettle();

    expect(find.byType(AlertDialog), findsOneWidget);
    expect(find.text(l10n.memberAlreadyMember), findsOneWidget);
    expect(service.recorder.countOf('addByEmail'), 1);
  });

  testWidgets('a rate-limited add shows the rate-limit message', (
    tester,
  ) async {
    final service = _service()
      ..addError = const Conflict(ConflictKind.rateLimited);
    await _open(tester, service: service);

    await tester.enterText(find.byType(TextField), 'new@example.com');
    await tester.tap(_submitIn(l10n));
    await tester.pumpAndSettle();

    expect(find.byType(AlertDialog), findsOneWidget);
    expect(find.text(l10n.memberRateLimited), findsOneWidget);
  });

  testWidgets('while the add is in flight the dialog is locked', (
    tester,
  ) async {
    final service = _GatedService();
    await _open(tester, service: service);

    await tester.enterText(find.byType(TextField), 'new@example.com');
    await tester.tap(_submitIn(l10n));
    await tester.pump();

    expect(tester.widget<TextField>(find.byType(TextField)).enabled, isFalse);
    expect(
      find.descendant(
        of: find.byType(AlertDialog),
        matching: find.byType(CircularProgressIndicator),
      ),
      findsOneWidget,
    );
    final cancel = tester.widget<TextButton>(
      find.widgetWithText(TextButton, l10n.commonCancel),
    );
    expect(cancel.onPressed, isNull);

    // A second submit while pending makes no second call (the button shows a spinner, not the label).
    await tester.tap(
      find.descendant(
        of: find.byType(AlertDialog),
        matching: find.byType(FilledButton),
      ),
    );
    await tester.pump();
    expect(service.recorder.countOf('addByEmail'), 1);

    service.gate.complete(const Ok<void>(null));
    await tester.pumpAndSettle();
    expect(find.byType(AlertDialog), findsNothing);
  });

  testWidgets('Cancel closes the dialog without a call', (tester) async {
    final service = _service();
    await _open(tester, service: service);

    await tester.tap(find.widgetWithText(TextButton, l10n.commonCancel));
    await tester.pumpAndSettle();

    expect(find.byType(AlertDialog), findsNothing);
    expect(service.recorder.countOf('addByEmail'), 0);
  });
}
