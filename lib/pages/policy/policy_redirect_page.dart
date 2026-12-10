import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';

import '../../components/app_scaffold.dart';
import '../../components/loading_view.dart';
import '../not_found_page.dart';
import 'replace_location.dart';

/// Dev-only redirect of the static policy pages (S67 item, owner feedback).
///
/// On Netlify the rewrites in `netlify.toml` answer `/policies/volleyref*` before the SPA fallback,
/// so this route is never hit in production. The Flutter dev web server has no such rewrite: it
/// serves `web/policies/volleyref/index.html` only at its file path, so the route replaces the
/// document with [target] (a full page load). Elsewhere (tests, mobile, desktop) it shows the
/// 404 page, since the static pages are not part of the app.
class PolicyRedirectPage extends StatefulWidget {
  const PolicyRedirectPage({super.key, required this.target});

  /// The static file, for example `/policies/volleyref/index.html`.
  final String target;

  @override
  State<PolicyRedirectPage> createState() => _PolicyRedirectPageState();
}

class _PolicyRedirectPageState extends State<PolicyRedirectPage> {
  @override
  void initState() {
    super.initState();
    if (kIsWeb) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) replaceLocation(widget.target);
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    if (!kIsWeb) return const NotFoundPage();
    return const AppScaffold(showTopBar: false, body: LoadingView());
  }
}
