import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../../app_dependencies.dart';
import '../../components/loading_view.dart';
import '../../controllers/auth_callback_controller.dart';
import '../../l10n/generated/app_localizations.dart';
import '../../router/routes.dart';

/// Landing page of the verification and recovery links on web (S15, SCR-AUTH-CALLBACK).
///
/// Shows a spinner while [AuthCallbackController] waits for the session that supabase_flutter
/// builds from the link, then replaces itself with the destination. It never shows a form.
class AuthCallbackPage extends StatefulWidget {
  const AuthCallbackPage({super.key, required this.uri});

  /// The location the router matched, including the query and fragment of the link.
  final Uri uri;

  @override
  State<AuthCallbackPage> createState() => _AuthCallbackPageState();
}

class _AuthCallbackPageState extends State<AuthCallbackPage> {
  bool _initialised = false;
  bool _navigated = false;
  late AuthCallbackController _controller;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_initialised) return;
    _initialised = true;
    _controller = AuthCallbackController(
      Dependencies.of(context).session,
      uri: widget.uri,
    );
    _controller.addListener(_onOutcome);
    // After the first frame: a decided outcome navigates, and that must not happen during build.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _controller.start();
    });
  }

  @override
  void dispose() {
    _controller.removeListener(_onOutcome);
    _controller.dispose();
    super.dispose();
  }

  /// Navigates once, when the outcome is decided.
  void _onOutcome() {
    final outcome = _controller.outcome;
    if (outcome == null || _navigated || !mounted) return;
    _navigated = true;
    context.go(_destination(outcome));
  }

  String _destination(AuthCallbackOutcome outcome) => switch (outcome) {
    AuthCallbackOutcome.recovery => Routes.updatePassword,
    AuthCallbackOutcome.dashboard => Routes.dashboard,
    AuthCallbackOutcome.failed => Uri(
      path: Routes.login,
      queryParameters: {
        Routes.errorQuery:
            _controller.errorDescription ??
            AppLocalizations.of(context).authCallbackFailed,
      },
    ).toString(),
  };

  @override
  Widget build(BuildContext context) => const Scaffold(body: LoadingView());
}
