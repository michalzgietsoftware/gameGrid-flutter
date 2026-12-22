import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../../app_dependencies.dart';
import '../../components/loading_view.dart';
import '../../controllers/auth_callback_controller.dart';
import '../../design/tokens.dart';
import '../../l10n/generated/app_localizations.dart';
import '../../router/routes.dart';
import 'return_to_client_view.dart';

/// Landing page of the verification and recovery links on web (S15, SCR-AUTH-CALLBACK).
///
/// Shows a spinner while [AuthCallbackController] waits for the session that supabase_flutter
/// builds from the link, then replaces itself with the destination. It never shows a form. A link
/// with a client origin (S134) shows the return message instead of a destination.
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

  /// Navigates once, when the outcome is decided. A client-origin return stays on this page.
  void _onOutcome() {
    final outcome = _controller.outcome;
    if (outcome == null || _navigated || !mounted) return;
    final destination = _destination(outcome);
    if (destination == null) return;
    _navigated = true;
    context.go(destination);
  }

  /// The location of [outcome], or null when the page stays (the return message).
  String? _destination(AuthCallbackOutcome outcome) => switch (outcome) {
    AuthCallbackOutcome.recovery => Routes.withClient(
      Routes.updatePassword,
      _controller.client,
    ),
    AuthCallbackOutcome.dashboard => Routes.dashboard,
    AuthCallbackOutcome.returnToClient => null,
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
  Widget build(BuildContext context) => Scaffold(
    body: ListenableBuilder(
      listenable: _controller,
      builder: (context, _) {
        final client = _controller.client;
        if (_controller.outcome != AuthCallbackOutcome.returnToClient ||
            client == null) {
          return const LoadingView();
        }
        return SingleChildScrollView(
          padding: const EdgeInsets.all(AppSpacing.lg),
          child: ReturnToClientView(client: client),
        );
      },
    ),
  );
}
