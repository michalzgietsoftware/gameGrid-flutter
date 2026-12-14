import 'dart:async';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:game_grid/components/app_logo.dart';
import 'package:game_grid/components/team_avatar.dart';
import 'package:game_grid/domain/feature_flags.dart';
import 'package:game_grid/l10n/generated/app_localizations_en.dart';
import 'package:game_grid/services/preferences_service.dart';
import 'package:game_grid/domain/build_info.dart';
import 'package:mocktail/mocktail.dart';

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

class _MockHttpClient extends Mock implements HttpClient {}

class _MockRequest extends Mock implements HttpClientRequest {}

class _MockResponse extends Mock implements HttpClientResponse {}

final _deps = fakeDependencies(
  preferences: _NoopPreferences(),
  flags: const FeatureFlags.allOn(),
  buildInfo: const BuildInfo(version: 'v0.1.2', envName: 'local'),
);

final _en = AppLocalizationsEn();

/// An HTTP client whose every request is answered with [status] and an empty body.
/// Installed through `debugNetworkImageHttpClientProvider`, so no real network is used.
HttpClient Function() _answering(int status) {
  return () {
    final client = _MockHttpClient();
    final request = _MockRequest();
    final response = _MockResponse();
    when(() => client.getUrl(any())).thenAnswer((_) async => request);
    when(() => request.close()).thenAnswer((_) async => response);
    when(() => response.statusCode).thenReturn(status);
    when(() => response.drain<List<int>>(any()))
        .thenAnswer((_) async => <int>[]);
    return client;
  };
}

/// A client whose request never completes: the avatar stays in its network loading state.
HttpClient Function() _neverAnswering() {
  return () {
    final client = _MockHttpClient();
    when(() => client.getUrl(any()))
        .thenAnswer((_) => Completer<HttpClientRequest>().future);
    return client;
  };
}

/// Runs [body] with [provider] installed. The hook is restored inside the test body because
/// flutter_test checks the painting debug variables before `tearDown` runs.
Future<void> _withHttpClient(
  HttpClient Function() provider,
  Future<void> Function() body,
) async {
  debugNetworkImageHttpClientProvider = provider;
  try {
    await body();
  } finally {
    debugNetworkImageHttpClientProvider = null;
  }
}

/// The single [Image] under test; asserts there is exactly one.
Image _onlyImage(WidgetTester tester) {
  expect(find.byType(Image), findsOneWidget);
  return tester.widget<Image>(find.byType(Image));
}

void main() {
  setUpAll(() => registerFallbackValue(Uri()));

  testWidgets('null logoUrl renders the default asset', (tester) async {
    await pumpApp(tester, const TeamAvatar(size: 40), deps: _deps);

    final image = _onlyImage(tester);
    expect(image.image, isA<AssetImage>());
    expect((image.image as AssetImage).assetName, brandLogoAsset);
    expect(find.byType(ClipOval), findsOneWidget);
    expect(find.bySemanticsLabel(_en.teamAvatarSemantics), findsOneWidget);
  });

  testWidgets('empty logoUrl renders the default asset', (tester) async {
    await pumpApp(tester, const TeamAvatar(logoUrl: '', size: 40), deps: _deps);

    expect(_onlyImage(tester).image, isA<AssetImage>());
  });

  testWidgets('blank logoUrl renders the default asset', (tester) async {
    await pumpApp(
      tester,
      const TeamAvatar(logoUrl: '   ', size: 40),
      deps: _deps,
    );

    expect(_onlyImage(tester).image, isA<AssetImage>());
  });

  testWidgets('non-empty URL renders a network image of the given size', (
    tester,
  ) async {
    await _withHttpClient(_neverAnswering(), () async {
      await pumpApp(
        tester,
        const TeamAvatar(logoUrl: 'https://example.com/logo.png', size: 40),
        deps: _deps,
      );

      final image = _onlyImage(tester);
      expect(image.image, isA<NetworkImage>());
      expect((image.image as NetworkImage).url, 'https://example.com/logo.png');
      expect(image.width, 40);
      expect(image.height, 40);
      expect(
        (image.image as NetworkImage).webHtmlElementStrategy,
        WebHtmlElementStrategy.fallback,
      );
    });
  });

  testWidgets('URL answered with HTTP 404 shows the default asset', (
    tester,
  ) async {
    await _withHttpClient(_answering(404), () async {
      await pumpApp(
        tester,
        const TeamAvatar(logoUrl: 'https://example.com/missing.png', size: 40),
        deps: _deps,
      );
      await tester.pumpAndSettle();

      // The failed network Image stays in the tree and renders the fallback inside it.
      expect(
        find.byWidgetPredicate((w) => w is Image && w.image is AssetImage),
        findsOneWidget,
      );
    });
  });

  group('semantics: exactly one label node in every state', () {
    testWidgets('default asset', (tester) async {
      final handle = tester.ensureSemantics();
      await pumpApp(tester, const TeamAvatar(size: 40), deps: _deps);

      expect(find.bySemanticsLabel(_en.teamAvatarSemantics), findsOneWidget);
      handle.dispose();
    });

    testWidgets('network image still loading', (tester) async {
      await _withHttpClient(_neverAnswering(), () async {
        final handle = tester.ensureSemantics();
        await pumpApp(
          tester,
          const TeamAvatar(logoUrl: 'https://example.com/logo.png', size: 40),
          deps: _deps,
        );

        expect(find.bySemanticsLabel(_en.teamAvatarSemantics), findsOneWidget);
        handle.dispose();
      });
    });

    testWidgets('network image failed and fell back to the default asset', (
      tester,
    ) async {
      await _withHttpClient(_answering(404), () async {
        final handle = tester.ensureSemantics();
        await pumpApp(
          tester,
          const TeamAvatar(
            logoUrl: 'https://example.com/missing.png',
            size: 40,
          ),
          deps: _deps,
        );
        await tester.pumpAndSettle();

        expect(find.bySemanticsLabel(_en.teamAvatarSemantics), findsOneWidget);
        handle.dispose();
      });
    });
  });
}
