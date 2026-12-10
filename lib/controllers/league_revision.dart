import 'package:flutter/foundation.dart';

/// Counts the changes made to one league that other parts of its page must reflect (S41).
///
/// A change (a saved result, a generated schedule, a team added, edited or deleted) calls [bump].
/// The value only ever grows; listeners read nothing from it, they refresh their own data when it
/// changes. A listener must not bump in response, so one change causes one refresh per listener.
///
/// The league page owns the instance: it creates one per league id and disposes it with the page.
/// Nothing else disposes it, and nothing bumps it after that.
class LeagueRevision extends ValueNotifier<int> {
  LeagueRevision() : super(0);

  /// Announces one change to every listener.
  void bump() {
    value++;
  }
}
