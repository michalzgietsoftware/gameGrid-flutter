import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:game_grid/components/copy_link_button.dart';

import '../../helpers/bundled_fonts.dart';
import 'match_page_harness.dart';

/// S115 on the match page: the copy link button beside the spectator QR for the owner of a public
/// league, the private hint for a private league, nothing for visitors and non-owners, nothing without
/// SITE_URL.
const _matchUrl = 'https://gamegrid.example/matches/m1';
const _hint = 'The league is private, so the match page cannot be shared.';
const _copyLabel = 'Copy link';

/// Routes Clipboard.setData through the test messenger and records the copied text.
void _mockClipboard(void Function(String text) onSet) {
  TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
      .setMockMethodCallHandler(SystemChannels.platform, (call) async {
        if (call.method == 'Clipboard.setData') {
          onSet((call.arguments as Map)['text'] as String);
        }
        return null;
      });
}

void main() {
  setUpAll(loadBundledRoboto);

  tearDown(() {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(SystemChannels.platform, null);
  });

  group('MatchPage share link (S115)', () {
    testWidgets('owner + public: the copy button copies the exact match URL', (
      tester,
    ) async {
      String? copied;
      _mockClipboard((text) => copied = text);
      await pumpMatchPage(tester, signedIn: matchOwner, siteUrl: matchSiteUrl);

      expect(find.byType(CopyLinkButton), findsOneWidget);
      expect(find.text(_hint), findsNothing);

      await tester.ensureVisible(find.text(_copyLabel));
      await tester.tap(find.text(_copyLabel));
      await tester.pump();

      // matchSiteUrl ends with a slash: the copied URL has exactly one before the path.
      expect(copied, _matchUrl);
      expect(find.text('Link copied'), findsOneWidget);
    });

    testWidgets('owner + private: the hint shows and no copy button', (
      tester,
    ) async {
      await pumpMatchPage(
        tester,
        signedIn: matchOwner,
        siteUrl: matchSiteUrl,
        detail: matchDetailFixture(isPublic: false),
      );

      expect(find.text(_hint), findsOneWidget);
      expect(find.byType(CopyLinkButton), findsNothing);
    });

    testWidgets('owner + public + archived: neither the button nor the hint', (
      tester,
    ) async {
      await pumpMatchPage(
        tester,
        signedIn: matchOwner,
        siteUrl: matchSiteUrl,
        detail: matchDetailFixture(isArchived: true),
      );

      expect(find.byType(CopyLinkButton), findsNothing);
      expect(find.text(_copyLabel), findsNothing);
      expect(find.text(_hint), findsNothing);
    });

    testWidgets('owner + private + archived: neither the button nor the hint', (
      tester,
    ) async {
      await pumpMatchPage(
        tester,
        signedIn: matchOwner,
        siteUrl: matchSiteUrl,
        detail: matchDetailFixture(isPublic: false, isArchived: true),
      );

      expect(find.byType(CopyLinkButton), findsNothing);
      expect(find.text(_hint), findsNothing);
    });

    testWidgets('a signed-in non-owner gets neither the button nor the hint', (
      tester,
    ) async {
      await pumpMatchPage(tester, signedIn: matchOther, siteUrl: matchSiteUrl);

      expect(find.byType(CopyLinkButton), findsNothing);
      expect(find.text(_hint), findsNothing);
    });

    testWidgets('an anonymous visitor gets neither the button nor the hint', (
      tester,
    ) async {
      await pumpMatchPage(tester, siteUrl: matchSiteUrl);

      expect(find.byType(CopyLinkButton), findsNothing);
      expect(find.text(_hint), findsNothing);
    });

    testWidgets('an empty SITE_URL builds no button and no hint', (
      tester,
    ) async {
      await pumpMatchPage(tester, signedIn: matchOwner);

      expect(find.byType(CopyLinkButton), findsNothing);
      expect(find.text(_hint), findsNothing);
    });

    testWidgets('owner + public has no overflow at 320 dp, text scale 2', (
      tester,
    ) async {
      tester.view.physicalSize = const Size(320, 640);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      tester.platformDispatcher.textScaleFactorTestValue = 2;
      addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);

      await pumpMatchPage(
        tester,
        signedIn: matchOwner,
        siteUrl: matchSiteUrl,
        locale: const Locale('pl'),
      );

      expect(tester.takeException(), isNull);
      expect(find.byType(CopyLinkButton), findsOneWidget);
    });

    testWidgets('owner + private has no overflow at 320 dp, text scale 2', (
      tester,
    ) async {
      tester.view.physicalSize = const Size(320, 640);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      tester.platformDispatcher.textScaleFactorTestValue = 2;
      addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);

      await pumpMatchPage(
        tester,
        signedIn: matchOwner,
        siteUrl: matchSiteUrl,
        detail: matchDetailFixture(isPublic: false),
        locale: const Locale('pl'),
      );

      expect(tester.takeException(), isNull);
      expect(find.byType(CopyLinkButton), findsNothing);
      expect(find.textContaining('prywatna'), findsOneWidget);
    });
  });
}
