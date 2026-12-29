import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:game_grid/app_dependencies.dart';
import 'package:game_grid/components/app_scaffold.dart';
import 'package:game_grid/controllers/account_roles_controller.dart';
import 'package:game_grid/controllers/session_controller.dart';
import 'package:game_grid/domain/build_info.dart';
import 'package:game_grid/domain/feature_flags.dart';
import 'package:go_router/go_router.dart';

import '../fakes/fake_account_role_service.dart';
import '../fakes/fake_auth_service.dart';
import '../fakes/fake_file_download_service.dart';
import '../fakes/fake_invitation_accept_service.dart';
import '../fakes/fake_league_service.dart';
import '../fakes/fake_match_live_service.dart';
import '../fakes/fake_match_service.dart';
import '../fakes/fake_preferences_service.dart';
import '../fakes/fake_schedule_service.dart';
import '../fakes/fake_team_service.dart';
import '../helpers/bundled_fonts.dart';
import '../helpers/pump_router.dart';
import '../fakes/fake_team_profile_service.dart';
import '../fakes/fake_team_roster_service.dart';
import '../fakes/fake_match_referee_service.dart';

const _brandText = 'SMYLE-volley';

/// Signed-out dependencies for the brand tests (the brand does not depend on the session).
AppDependencies _deps() {
  final auth = FakeAuthService();
  final session = SessionController(auth)..start();
  return AppDependencies(
    teamProfiles: FakeTeamProfileService(),
    teamRoster: FakeTeamRosterService(),
    matchReferees: FakeMatchRefereeService(),
    preferences: FakePreferencesService(),
    flags: FeatureFlags(
      registerAccount: true,
      deleteLeague: true,
      lifecycle: true,
      detailPages: true,
    ),
    buildInfo: const BuildInfo(version: 'v0.1.2', envName: 'local'),
    auth: auth,
    session: session,
    accountRoles: AccountRolesController(FakeAccountRoleService(), session),
    leagues: FakeLeagueService(),
    teams: FakeTeamService(),
    schedule: FakeScheduleService(),
    matchLive: FakeMatchLiveService(),
    matches: FakeMatchService(),
    fileDownload: FakeFileDownloadService(),
    invitations: FakeInvitationAcceptService(),
  );
}

/// A scaffold page at `/page` with the top bar, plus a landing route to tap the brand to.
Future<GoRouter> _pumpBar(
  WidgetTester tester, {
  ThemeMode themeMode = ThemeMode.light,
}) {
  return pumpTestRouter(
    tester,
    deps: _deps(),
    location: '/page',
    themeMode: themeMode,
    routes: [
      GoRoute(
        path: '/page',
        builder: (context, state) => const AppScaffold(body: SizedBox()),
      ),
      labelledRoute('/', 'landing page'),
    ],
  );
}

/// The brand link's InkWell (the ancestor of the brand text).
Finder get _brandInkFinder =>
    find.ancestor(of: find.text(_brandText), matching: find.byType(InkWell));

InkWell _brandInk(WidgetTester tester) =>
    tester.widget<InkWell>(_brandInkFinder);

/// The focus ring: the foreground border of the brand's DecoratedBox, or null when no ring is
/// drawn.
Border? _ring(WidgetTester tester) {
  final boxes = tester.widgetList<DecoratedBox>(
    find.descendant(of: _brandInkFinder, matching: find.byType(DecoratedBox)),
  );
  for (final box in boxes) {
    final decoration = box.decoration;
    if (box.position == DecorationPosition.foreground &&
        decoration is BoxDecoration &&
        decoration.border is Border) {
      return decoration.border! as Border;
    }
  }
  return null;
}

/// WCAG 2.x contrast ratio between two opaque colours.
double _contrast(Color a, Color b) {
  final la = a.computeLuminance();
  final lb = b.computeLuminance();
  final hi = la > lb ? la : lb;
  final lo = la > lb ? lb : la;
  return (hi + 0.05) / (lo + 0.05);
}

/// The app bar surface and the primary colour of the theme the bar is built with.
({Color surface, Color primary}) _barColors(WidgetTester tester) {
  final theme = Theme.of(tester.element(find.byType(AppBar)));
  return (
    surface: theme.appBarTheme.backgroundColor!,
    primary: theme.colorScheme.primary,
  );
}

/// Tab (keyboard) until the brand has focus; it is the first focusable in the bar.
Future<void> _tabToBrand(WidgetTester tester) async {
  bool brandFocused() =>
      Focus.of(tester.element(find.text(_brandText))).hasFocus;
  for (var i = 0; i < 10 && !brandFocused(); i++) {
    await tester.sendKeyEvent(LogicalKeyboardKey.tab);
    await tester.pumpAndSettle();
  }
  expect(brandFocused(), isTrue);
}

/// The focus tint: the primary colour at 24 % or more.
void _expectFocusTint(Color? overlay, Color primary) {
  expect(overlay, isNotNull);
  expect(overlay!.a, greaterThanOrEqualTo(0.24));
  expect(overlay.withValues(alpha: 1), primary.withValues(alpha: 1));
}

void _ringCase(String name, ThemeMode mode) {
  testWidgets(
    'keyboard focus draws a 2 dp primary ring at 3:1 or more against the bar ($name)',
    (tester) async {
      FocusManager.instance.highlightStrategy =
          FocusHighlightStrategy.alwaysTraditional;
      addTearDown(
        () => FocusManager.instance.highlightStrategy =
            FocusHighlightStrategy.automatic,
      );
      await _pumpBar(tester, themeMode: mode);
      expect(_ring(tester), isNull);

      await _tabToBrand(tester);

      final ring = _ring(tester);
      expect(ring, isNotNull);
      final colors = _barColors(tester);
      expect(ring!.top.width, 2);
      expect(ring.top.color, colors.primary);
      final ratio = _contrast(ring.top.color, colors.surface);
      expect(
        ratio,
        greaterThanOrEqualTo(3),
        reason: 'ring $ratio:1 against the bar surface',
      );
    },
  );
}

void main() {
  setUpAll(loadBundledRoboto);

  group('brand without hover, press or splash effect (S119)', () {
    testWidgets('the InkWell has no splash and transparent colours', (
      tester,
    ) async {
      await _pumpBar(tester);

      final ink = _brandInk(tester);
      expect(ink.splashFactory, NoSplash.splashFactory);
      expect(ink.hoverColor, Colors.transparent);
      expect(ink.highlightColor, Colors.transparent);
      expect(ink.splashColor, Colors.transparent);
      expect(ink.mouseCursor, SystemMouseCursors.click);
    });

    testWidgets('hover and press resolve to no overlay', (tester) async {
      await _pumpBar(tester);

      final overlay = _brandInk(tester).overlayColor!;
      expect(overlay.resolve({WidgetState.hovered}), Colors.transparent);
      expect(overlay.resolve({WidgetState.pressed}), Colors.transparent);
      expect(
        overlay.resolve({WidgetState.hovered, WidgetState.pressed}),
        Colors.transparent,
      );
    });

    testWidgets('a mouse hover over the brand paints no overlay and no ring', (
      tester,
    ) async {
      await _pumpBar(tester);

      final mouse = await tester.createGesture(kind: PointerDeviceKind.mouse);
      addTearDown(mouse.removePointer);
      await mouse.addPointer(location: Offset.zero);
      await mouse.moveTo(tester.getCenter(find.text(_brandText)));
      await tester.pumpAndSettle();

      final overlay = _brandInk(tester).overlayColor!;
      expect(overlay.resolve({WidgetState.hovered}), Colors.transparent);
      expect(_ring(tester), isNull);
      expect(find.text(_brandText), findsOneWidget);
    });

    testWidgets('tapping the brand still goes to the landing page', (
      tester,
    ) async {
      final router = await _pumpBar(tester);

      await tester.tap(find.text(_brandText));
      await tester.pumpAndSettle();

      expect(currentLocation(router), '/');
    });

    testWidgets('the tap target is at least 48 dp tall', (tester) async {
      await _pumpBar(tester);

      final size = tester.getSize(_brandInkFinder);
      expect(size.height, greaterThanOrEqualTo(48));
    });

    testWidgets('keyboard focus tint is the primary colour at 24 % or more', (
      tester,
    ) async {
      FocusManager.instance.highlightStrategy =
          FocusHighlightStrategy.alwaysTraditional;
      addTearDown(
        () => FocusManager.instance.highlightStrategy =
            FocusHighlightStrategy.automatic,
      );
      await _pumpBar(tester);
      await _tabToBrand(tester);

      final overlay = _brandInk(tester).overlayColor!;
      final primary = _barColors(tester).primary;
      _expectFocusTint(overlay.resolve({WidgetState.focused}), primary);
      // Focus wins over hover: a focused link under the pointer keeps its tint.
      _expectFocusTint(
        overlay.resolve({WidgetState.focused, WidgetState.hovered}),
        primary,
      );
      expect(overlay.resolve({WidgetState.hovered}), Colors.transparent);
      expect(overlay.resolve({WidgetState.pressed}), Colors.transparent);
    });

    _ringCase('light', ThemeMode.light);
    _ringCase('dark', ThemeMode.dark);

    testWidgets('focused and hovered still shows the ring', (tester) async {
      FocusManager.instance.highlightStrategy =
          FocusHighlightStrategy.alwaysTraditional;
      addTearDown(
        () => FocusManager.instance.highlightStrategy =
            FocusHighlightStrategy.automatic,
      );
      await _pumpBar(tester);
      await _tabToBrand(tester);

      final mouse = await tester.createGesture(kind: PointerDeviceKind.mouse);
      addTearDown(mouse.removePointer);
      await mouse.addPointer(location: Offset.zero);
      await mouse.moveTo(tester.getCenter(find.text(_brandText)));
      await tester.pumpAndSettle();

      expect(_ring(tester), isNotNull);
      _expectFocusTint(
        _brandInk(tester).overlayColor!
            .resolve({WidgetState.focused, WidgetState.hovered}),
        _barColors(tester).primary,
      );
    });

    testWidgets('hover alone and press alone show no ring', (tester) async {
      FocusManager.instance.highlightStrategy =
          FocusHighlightStrategy.alwaysTraditional;
      addTearDown(
        () => FocusManager.instance.highlightStrategy =
            FocusHighlightStrategy.automatic,
      );
      await _pumpBar(tester);

      final mouse = await tester.createGesture(kind: PointerDeviceKind.mouse);
      addTearDown(mouse.removePointer);
      await mouse.addPointer(location: Offset.zero);
      await mouse.moveTo(tester.getCenter(find.text(_brandText)));
      await tester.pumpAndSettle();
      expect(_ring(tester), isNull);

      final overlay = _brandInk(tester).overlayColor!;
      expect(overlay.resolve({WidgetState.pressed}), Colors.transparent);
      expect(
        overlay.resolve({WidgetState.hovered, WidgetState.pressed}),
        Colors.transparent,
      );
      expect(_ring(tester), isNull);
    });

    testWidgets('a mouse click on the brand leaves no ring', (tester) async {
      // A pointer does not take keyboard focus from the InkWell, so the press shows no ring.
      FocusManager.instance.highlightStrategy =
          FocusHighlightStrategy.automatic;
      final router = await _pumpBar(tester);

      final mouse = await tester.createGesture(kind: PointerDeviceKind.mouse);
      addTearDown(mouse.removePointer);
      await mouse.addPointer(location: Offset.zero);
      await mouse.down(tester.getCenter(find.text(_brandText)));
      await tester.pump();

      expect(Focus.of(tester.element(find.text(_brandText))).hasFocus, isFalse);
      expect(_ring(tester), isNull);

      await mouse.up();
      await tester.pumpAndSettle();
      expect(currentLocation(router), '/');
    });
  });
}
