import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

/// Structural checks for the static policy pages (S67, decision 0001): `web/policies/**` must be
/// plain HTML that works without JavaScript, and `netlify.toml` must serve the URLs before the SPA
/// fallback. The HTML is the source of truth for the text (decision 0017); `scripts/check_policy_pages.sh` checks structure and EN/PL parity.
class _PolicyPage {
  const _PolicyPage({
    required this.path,
    required this.lang,
    required this.title,
    required this.heading,
    required this.updated,
    required this.otherHref,
    required this.otherLabel,
    required this.sharingHeading,
  });

  final String path;
  final String lang;
  final String title;
  final String heading;
  final String updated;
  final String otherHref;
  final String otherLabel;
  final String sharingHeading;
}

const _pages = [
  _PolicyPage(
    path: 'web/policies/volleyref/index.html',
    lang: 'en',
    title: 'Privacy Policy - VolleyRef',
    heading: 'Privacy Policy',
    updated: 'Last updated: December 22, 2026',
    otherHref: '/policies/volleyref/pl',
    otherLabel: 'Polski',
    sharingHeading: 'Live Match Sharing',
  ),
  _PolicyPage(
    path: 'web/policies/volleyref/pl/index.html',
    lang: 'pl',
    title: 'Polityka Prywatności - VolleyRef',
    heading: 'Polityka Prywatności',
    updated: 'Ostatnia aktualizacja: 22 grudnia 2026',
    otherHref: '/policies/volleyref',
    otherLabel: 'English',
    sharingHeading: 'Udostępnianie meczów na żywo',
  ),
];

/// Section count of both pages (sections 1 to 17 in both languages; S134 added section 16, the league account).
const _sectionCount = 17;

const _falseClaims = [
  'Clear Local Data',
  'we do not operate our own servers',
  'No server-side storage',
  'Wyczyść dane lokalne',
  'nie prowadzimy własnych serwerów',
];

int _count(String html, RegExp re) => re.allMatches(html).length;

String _read(String path) => File(path).readAsStringSync();

String _visibleHeading(String html) {
  final match = RegExp(r'<h1>([^<]*)</h1>').firstMatch(html);
  return match?.group(1) ?? '';
}

void main() {
  group('policy pages', () {
    for (final page in _pages) {
      group(page.path, () {
        late String html;
        setUp(() => html = _read(page.path));

        test('exists', () {
          expect(File(page.path).existsSync(), isTrue);
        });

        test('declares its language and title', () {
          expect(html, contains('<html lang="${page.lang}">'));
          expect(html, contains('<title>${page.title}</title>'));
        });

        test('has charset and viewport meta tags', () {
          expect(
            html,
            matches(RegExp(r'<meta\s+charset="utf-8"', caseSensitive: false)),
          );
          expect(
            html,
            contains(
              '<meta name="viewport" content="width=device-width, initial-scale=1">',
            ),
          );
        });

        test('has one h1 with the policy title and the last updated line', () {
          expect(RegExp(r'<h1>').allMatches(html).length, 1);
          expect(_visibleHeading(html), page.heading);
          expect(html, contains(page.updated));
        });

        test('has the full set of sections', () {
          expect(RegExp(r'<section\b').allMatches(html).length, _sectionCount);
        });

        test('describes live sharing and has no known false claims', () {
          expect(html, contains(page.sharingHeading));
          expect(html, contains('europe-west1'));
          expect(html, isNot(contains('OWNER CHECK')));
          expect(
            html,
            isNot(contains(page.lang == 'en' ? '14 months' : '14 miesi')),
          );
          expect(
            html,
            contains(
              page.lang == 'en'
                  ? 'Event-level data: 2 months'
                  : 'Dane na poziomie zdarzeń: 2 miesiące',
            ),
          );
          expect(
            html,
            contains(
              page.lang == 'en'
                  ? 'Cloud Functions logs: 30 days'
                  : 'Logi Cloud Functions: 30 dni',
            ),
          );
          for (final claim in _falseClaims) {
            expect(html, isNot(contains(claim)));
          }
        });

        test('links to the other language', () {
          expect(
            html,
            contains('<a href="${page.otherHref}">${page.otherLabel}</a>'),
          );
        });

        test('works without JavaScript', () {
          expect(html.toLowerCase(), isNot(contains('<script')));
        });

        test('uses the shared stylesheet', () {
          expect(
            html,
            contains('<link rel="stylesheet" href="/policies/policy.css">'),
          );
        });
      });
    }
  });

  group('EN and PL parity', () {
    final en = _read(_pages[0].path);
    final pl = _read(_pages[1].path);

    test('same number of sections and of h2/h3 headings', () {
      expect(
        _count(en, RegExp(r'<section\b')),
        _count(pl, RegExp(r'<section\b')),
      );
      expect(_count(en, RegExp(r'<h2>')), _count(pl, RegExp(r'<h2>')));
      expect(_count(en, RegExp(r'<h3>')), _count(pl, RegExp(r'<h3>')));
    });

    test('same list of links', () {
      final re = RegExp(r'href="([^"]*)"');
      // Same rule as scripts/check_policy_pages.sh: links to other policy pages are
      // language toggles or cross-links that differ per language, so only links outside
      // /policies/ are compared. Every external and in-app link must still match.
      List<String> hrefs(String h) => re
          .allMatches(h)
          .map((m) => m.group(1)!)
          .where((u) => !u.startsWith('/policies/'))
          .toList();
      expect(hrefs(pl), hrefs(en));
    });
  });

  group('web/policies/policy.css', () {
    test('exists and has a dark mode rule', () {
      final css = File('web/policies/policy.css');
      expect(css.existsSync(), isTrue);
      expect(css.readAsStringSync(), contains('prefers-color-scheme: dark'));
    });
  });

  group('GameGrid policy pages (S101)', () {
    const enPath = 'web/policies/gamegrid/index.html';
    const plPath = 'web/policies/gamegrid/pl/index.html';

    for (final entry in const [
      (
        path: enPath,
        lang: 'en',
        cross: '/policies/volleyref',
        toggle: '/policies/gamegrid/pl',
      ),
      (
        path: plPath,
        lang: 'pl',
        cross: '/policies/volleyref/pl',
        toggle: '/policies/gamegrid',
      ),
    ]) {
      test('${entry.path} has lang, title, draft banner and cross-links', () {
        final html = _read(entry.path);
        expect(html, contains('<html lang="${entry.lang}">'));
        expect(RegExp(r'<h1>').allMatches(html).length, 1);
        expect(html.toLowerCase(), isNot(contains('<script')));
        expect(
          html,
          contains('<div class="notice warn draft-banner">'),
          reason: 'draft banner marker',
        );
        expect(html, contains('<a href="${entry.cross}"'));
        expect(html, contains('<a href="${entry.toggle}"'));
        expect(
          html,
          contains('<link rel="stylesheet" href="/policies/policy.css">'),
        );
        expect(RegExp(r'<section\b').allMatches(html).length, greaterThan(0));
      });
    }

    test('EN and PL have the same number of sections and headings', () {
      final en = _read(enPath);
      final pl = _read(plPath);
      for (final re in [
        RegExp(r'<section\b'),
        RegExp(r'<h2>'),
        RegExp(r'<h3>'),
      ]) {
        expect(_count(en, re), _count(pl, re));
      }
    });
  });

  group('netlify.toml policy redirects', () {
    final toml = _read('netlify.toml');
    final spaFallback = toml.indexOf('from = "/*"');

    test('the SPA fallback exists', () {
      expect(spaFallback, greaterThan(-1));
    });

    for (final path in [
      for (final page in _pages) page.path,
      'web/policies/gamegrid/index.html',
      'web/policies/gamegrid/pl/index.html',
    ]) {
      final from = path.replaceFirst('web', '').replaceFirst('/index.html', '');
      test('$from is rewritten with status 200 before the SPA fallback', () {
        final rule = RegExp(
          'from = "$from/?"\\s+to = "${path.replaceFirst('web', '')}"\\s+status = 200',
        );
        expect(rule.hasMatch(toml), isTrue, reason: '$from rule missing');
        expect(toml.indexOf('from = "$from"'), lessThan(spaFallback));
      });
    }
  });
}
