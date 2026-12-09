import 'package:flutter/widgets.dart';

/// Stable identifier for the end-to-end tests (S48).
///
/// On the web the identifier becomes the `flt-semantics-identifier` attribute of the element that
/// holds [child]. The names reuse the legacy `data-testid` values (see e2e/README.md). It adds no
/// layout and no visible text; screen readers ignore it.
class TestId extends StatelessWidget {
  const TestId(this.id, {super.key, required this.child});

  /// The identifier, for example `add-team-button`. Keep it unique on a screen.
  final String id;

  final Widget child;

  @override
  Widget build(BuildContext context) => Semantics(identifier: id, child: child);
}
