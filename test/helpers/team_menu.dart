import 'package:flutter_test/flutter_test.dart';

/// Opens the overflow menu of the [index]-th team row (S166) and taps the entry [label].
///
/// [tooltip] is the menu button's tooltip (`teamActions` in the active language).
Future<void> tapTeamAction(
  WidgetTester tester,
  String label, {
  int index = 0,
  String tooltip = 'Team actions',
}) async {
  await openTeamMenu(tester, index: index, tooltip: tooltip);
  await tester.tap(find.text(label).hitTestable());
  await tester.pumpAndSettle();
}

/// Opens the overflow menu of the [index]-th team row without choosing an entry.
Future<void> openTeamMenu(
  WidgetTester tester, {
  int index = 0,
  String tooltip = 'Team actions',
}) async {
  await tester.tap(find.byTooltip(tooltip).at(index));
  await tester.pumpAndSettle();
}
