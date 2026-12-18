import 'package:flutter_test/flutter_test.dart';
import 'package:game_grid/models/team_profile_suggestion.dart';

void main() {
  group('TeamProfileSuggestion.fromJson', () {
    test('maps the search columns', () {
      final suggestion = TeamProfileSuggestion.fromJson({
        'id': 'p1',
        'name': 'Blue Foxes',
        'city': 'Kraków',
        'logo_url': 'https://cdn.example/foxes.png',
        'has_manager': true,
      });

      expect(suggestion.id, 'p1');
      expect(suggestion.name, 'Blue Foxes');
      expect(suggestion.city, 'Kraków');
      expect(suggestion.logoUrl, 'https://cdn.example/foxes.png');
      expect(suggestion.hasManager, isTrue);
    });

    test('null city and logo are null', () {
      final suggestion = TeamProfileSuggestion.fromJson({
        'id': 'p1',
        'name': 'Aces',
        'city': null,
        'logo_url': null,
        'has_manager': false,
      });

      expect(suggestion.city, isNull);
      expect(suggestion.logoUrl, isNull);
      expect(suggestion.hasManager, isFalse);
    });

    test('a missing has_manager reads as no manager', () {
      final suggestion = TeamProfileSuggestion.fromJson({
        'id': 'p1',
        'name': 'Aces',
      });

      expect(suggestion.hasManager, isFalse);
      expect(suggestion.city, isNull);
    });
  });

  group('TeamProfileSuggestion', () {
    test('toJson round-trips through fromJson', () {
      const suggestion = TeamProfileSuggestion(
        id: 'p1',
        name: 'Blue Foxes',
        city: 'Kraków',
        logoUrl: 'https://cdn.example/foxes.png',
        hasManager: true,
      );

      expect(TeamProfileSuggestion.fromJson(suggestion.toJson()), suggestion);
    });

    test('equal fields are equal, a different manager flag is not', () {
      const a = TeamProfileSuggestion(id: 'p1', name: 'Aces', hasManager: true);
      const b = TeamProfileSuggestion(id: 'p1', name: 'Aces', hasManager: true);
      const c = TeamProfileSuggestion(
        id: 'p1',
        name: 'Aces',
        hasManager: false,
      );

      expect(a, b);
      expect(a.hashCode, b.hashCode);
      expect(a == c, isFalse);
    });

    test('toString has the id and the manager flag, not the name', () {
      const suggestion = TeamProfileSuggestion(
        id: 'p1',
        name: 'Aces',
        hasManager: false,
      );

      expect(
        suggestion.toString(),
        'TeamProfileSuggestion(p1, manager: false)',
      );
    });
  });
}
