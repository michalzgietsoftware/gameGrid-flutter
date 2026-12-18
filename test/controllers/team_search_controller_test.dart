import 'package:flutter_test/flutter_test.dart';
import 'package:game_grid/controllers/team_search_controller.dart';
import 'package:game_grid/domain/app_error.dart';
import 'package:game_grid/models/team_profile_suggestion.dart';

import '../fakes/fake_team_link_service.dart';

const _short = Duration(milliseconds: 10);
const _settle = Duration(milliseconds: 60);

TeamProfileSuggestion _profile(String id, String name) =>
    TeamProfileSuggestion(id: id, name: name, hasManager: false);

FakeTeamLinkService _fake() => FakeTeamLinkService(
  suggestions: [_profile('p1', 'Tigers'), _profile('p2', 'Lions')],
);

List<String> _names(TeamSearchController c) =>
    c.suggestions.value.map((s) => s.name).toList();

void main() {
  group('TeamSearchController', () {
    test('0 to 2 trimmed characters make no call and no list', () async {
      final fake = _fake();
      final controller = TeamSearchController(fake, debounce: _short);
      addTearDown(controller.dispose);

      controller.onQueryChanged('');
      controller.onQueryChanged('   ');
      controller.onQueryChanged(' Li ');
      await Future<void>.delayed(_settle);

      expect(fake.recorder.countOf('search'), 0);
      expect(controller.suggestions.value, isEmpty);
      expect(controller.loading, isFalse);
    });

    test('a query of 3 characters is searched after the debounce', () async {
      final fake = _fake();
      final controller = TeamSearchController(fake, debounce: _short);
      addTearDown(controller.dispose);

      controller.onQueryChanged('Lio');
      expect(fake.recorder.countOf('search'), 0);
      await Future<void>.delayed(_settle);

      expect(fake.recorder.countOf('search'), 1);
      expect(_names(controller), ['Lions']);
      expect(controller.loading, isFalse);
    });

    test('the search sends the trimmed query and limit 10', () async {
      final fake = _fake();
      final controller = TeamSearchController(fake, debounce: _short);
      addTearDown(controller.dispose);

      controller.onQueryChanged('  Tig  ');
      await Future<void>.delayed(_settle);

      expect(fake.recorder.calls.single.args, ['Tig', 10]);
      expect(_names(controller), ['Tigers']);
    });

    test('the default debounce is 300 ms', () async {
      final fake = _fake();
      final controller = TeamSearchController(fake);
      addTearDown(controller.dispose);

      controller.onQueryChanged('Lio');
      await Future<void>.delayed(const Duration(milliseconds: 200));
      expect(fake.recorder.countOf('search'), 0);

      await Future<void>.delayed(const Duration(milliseconds: 200));
      expect(fake.recorder.countOf('search'), 1);
    });

    test('a pause sends one call; each keystroke restarts the timer', () async {
      final fake = _fake();
      final controller = TeamSearchController(
        fake,
        debounce: const Duration(milliseconds: 30),
      );
      addTearDown(controller.dispose);

      controller.onQueryChanged('Lio');
      await Future<void>.delayed(const Duration(milliseconds: 10));
      controller.onQueryChanged('Lion');
      await Future<void>.delayed(const Duration(milliseconds: 10));
      controller.onQueryChanged('Lions');
      await Future<void>.delayed(_settle);

      expect(fake.recorder.countOf('search'), 1);
      expect(fake.recorder.calls.single.args.first, 'Lions');
    });

    test('a slow older answer never replaces a newer one', () async {
      final fake = _fake()
        ..searchDelays['Lio'] = const Duration(milliseconds: 80);
      final controller = TeamSearchController(fake, debounce: _short);
      addTearDown(controller.dispose);

      controller.onQueryChanged('Lio');
      await Future<void>.delayed(const Duration(milliseconds: 20));
      controller.onQueryChanged('Tig');
      await Future<void>.delayed(const Duration(milliseconds: 30));
      expect(_names(controller), ['Tigers']);

      await Future<void>.delayed(const Duration(milliseconds: 120));
      expect(fake.recorder.countOf('search'), 2);
      expect(_names(controller), ['Tigers']);
      expect(controller.loading, isFalse);
    });

    test('an older answer arriving after a clear is dropped', () async {
      final fake = _fake()
        ..searchDelays['Lio'] = const Duration(milliseconds: 80);
      final controller = TeamSearchController(fake, debounce: _short);
      addTearDown(controller.dispose);

      controller.onQueryChanged('Lio');
      await Future<void>.delayed(const Duration(milliseconds: 20));
      controller.onQueryChanged('Li');
      expect(controller.loading, isFalse);

      await Future<void>.delayed(const Duration(milliseconds: 120));
      expect(controller.suggestions.value, isEmpty);
      expect(controller.loading, isFalse);
    });

    test('a query below 3 characters clears the shown suggestions', () async {
      final fake = _fake();
      final controller = TeamSearchController(fake, debounce: _short);
      addTearDown(controller.dispose);
      controller.onQueryChanged('Lio');
      await Future<void>.delayed(_settle);
      expect(_names(controller), ['Lions']);

      controller.onQueryChanged('Li');

      expect(controller.suggestions.value, isEmpty);
      expect(fake.recorder.countOf('search'), 1);
    });

    test('an error clears the list silently', () async {
      final fake = _fake();
      final controller = TeamSearchController(fake, debounce: _short);
      addTearDown(controller.dispose);
      controller.onQueryChanged('Lio');
      await Future<void>.delayed(_settle);
      expect(_names(controller), ['Lions']);

      fake.searchError = const Network();
      controller.onQueryChanged('Tig');
      await Future<void>.delayed(_settle);

      expect(controller.suggestions.value, isEmpty);
      expect(controller.loading, isFalse);
    });

    test('clear drops the suggestions and an answer still in flight', () async {
      final fake = _fake()
        ..searchDelays['Lio'] = const Duration(milliseconds: 40);
      final controller = TeamSearchController(fake, debounce: _short);
      addTearDown(controller.dispose);

      controller.onQueryChanged('Lio');
      await Future<void>.delayed(const Duration(milliseconds: 20));
      controller.clear();
      await Future<void>.delayed(const Duration(milliseconds: 60));

      expect(controller.suggestions.value, isEmpty);
      expect(controller.loading, isFalse);
    });

    test('dispose cancels the pending search', () async {
      final fake = _fake();
      final controller = TeamSearchController(fake, debounce: _short);

      controller.onQueryChanged('Lio');
      controller.dispose();
      await Future<void>.delayed(_settle);

      expect(fake.recorder.countOf('search'), 0);
    });

    test('dispose during a search does not throw or notify', () async {
      final fake = _fake()
        ..searchDelays['Lio'] = const Duration(milliseconds: 40);
      final controller = TeamSearchController(fake, debounce: _short);
      var notified = 0;
      controller.addListener(() => notified++);

      controller.onQueryChanged('Lio');
      await Future<void>.delayed(const Duration(milliseconds: 20));
      final before = notified;
      controller.dispose();
      await Future<void>.delayed(const Duration(milliseconds: 60));

      expect(notified, before);
      controller.onQueryChanged('Tig');
      await Future<void>.delayed(_settle);
      expect(fake.recorder.countOf('search'), 1);
    });
  });
}
