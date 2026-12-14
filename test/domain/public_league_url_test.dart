import 'package:flutter_test/flutter_test.dart';
import 'package:game_grid/domain/public_league_url.dart';

void main() {
  group('publicLeagueUrl (S115)', () {
    test('joins the site URL and the public league path', () {
      expect(
        publicLeagueUrl('https://gamegrid.example', 'l1'),
        'https://gamegrid.example/public/leagues/l1',
      );
    });

    test('a trailing slash on the site URL gives exactly one slash', () {
      expect(
        publicLeagueUrl('https://gamegrid.example/', 'l1'),
        'https://gamegrid.example/public/leagues/l1',
      );
      expect(
        publicLeagueUrl('https://gamegrid.example///', 'l1'),
        'https://gamegrid.example/public/leagues/l1',
      );
    });

    test('keeps a sub-path of the site URL', () {
      expect(
        publicLeagueUrl('https://example.org/app/', 'l1'),
        'https://example.org/app/public/leagues/l1',
      );
    });

    test('an empty site URL gives a relative path, like matchPublicUrl', () {
      expect(publicLeagueUrl('', 'l1'), '/public/leagues/l1');
      expect(publicLeagueUrl('/', 'l1'), '/public/leagues/l1');
    });

    test('encodes the league id like Routes.publicLeaguePath', () {
      expect(
        publicLeagueUrl('https://gamegrid.example', 'a b/c'),
        'https://gamegrid.example/public/leagues/a%20b%2Fc',
      );
    });
  });
}
