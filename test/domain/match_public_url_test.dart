import 'package:flutter_test/flutter_test.dart';
import 'package:game_grid/domain/match_public_url.dart';

void main() {
  group('matchPublicUrl (S88)', () {
    test('joins the site URL and the match path', () {
      expect(
        matchPublicUrl('https://gamegrid.example', 'm1'),
        'https://gamegrid.example/matches/m1',
      );
    });

    test('a trailing slash on the site URL gives exactly one slash', () {
      expect(
        matchPublicUrl('https://gamegrid.example/', 'm1'),
        'https://gamegrid.example/matches/m1',
      );
      expect(
        matchPublicUrl('https://gamegrid.example///', 'm1'),
        'https://gamegrid.example/matches/m1',
      );
    });

    test('keeps a sub-path of the site URL', () {
      expect(
        matchPublicUrl('https://example.org/app/', 'm1'),
        'https://example.org/app/matches/m1',
      );
    });

    test('encodes the match id like Routes.matchPath', () {
      expect(
        matchPublicUrl('https://gamegrid.example', 'a b/c'),
        'https://gamegrid.example/matches/a%20b%2Fc',
      );
    });
  });
}
