import 'package:flutter_test/flutter_test.dart';
import 'package:game_grid/controllers/league_revision.dart';

void main() {
  group('LeagueRevision', () {
    test('starts at 0 and each bump increments the value', () {
      final revision = LeagueRevision();
      addTearDown(revision.dispose);

      expect(revision.value, 0);
      revision.bump();
      revision.bump();
      expect(revision.value, 2);
    });

    test('bump notifies every listener once', () {
      final revision = LeagueRevision();
      addTearDown(revision.dispose);
      var first = 0;
      var second = 0;
      revision
        ..addListener(() => first++)
        ..addListener(() => second++);

      revision.bump();

      expect(first, 1);
      expect(second, 1);
    });

    test('a removed listener is not notified', () {
      final revision = LeagueRevision();
      addTearDown(revision.dispose);
      var calls = 0;
      void listener() => calls++;
      revision
        ..addListener(listener)
        ..removeListener(listener);

      revision.bump();

      expect(calls, 0);
    });

    test('a bump after dispose is a bug: the owner must not bump it', () {
      final revision = LeagueRevision();
      revision.addListener(() {});

      revision.dispose();

      expect(() => revision.bump(), throwsFlutterError);
    });
  });
}
