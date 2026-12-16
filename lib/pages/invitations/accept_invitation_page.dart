import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../../app_dependencies.dart';
import '../../components/app_scaffold.dart';
import '../../components/error_view.dart';
import '../../components/page_heading.dart';
import '../../controllers/accept_invitation_controller.dart';
import '../../design/tokens.dart';
import '../../l10n/generated/app_localizations.dart';
import '../../router/routes.dart';

/// Accepts a league invitation from its link (S62, `/invitations/<token>`).
///
/// [token] is the path parameter of the link; it is null on the result route ([Routes.invitations]),
/// which shows the [initialOutcome] handed over by the attempt that replaced the link. The call runs
/// once after the first frame. A success opens the league; a refusal replaces the link with the result
/// route, so the token leaves the address bar. The signed-out redirect to sign-in is the router's job.
class AcceptInvitationPage extends StatefulWidget {
  const AcceptInvitationPage({super.key, this.token, this.initialOutcome});

  /// The raw token of the link, or null on the result route.
  final String? token;

  /// The refusal of an earlier attempt, shown without a new call.
  final InvitationOutcome? initialOutcome;

  @override
  State<AcceptInvitationPage> createState() => _AcceptInvitationPageState();
}

class _AcceptInvitationPageState extends State<AcceptInvitationPage> {
  bool _initialised = false;
  bool _navigated = false;
  late AcceptInvitationController _controller;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_initialised) return;
    _initialised = true;
    _controller = AcceptInvitationController(
      Dependencies.of(context).invitations,
      token: widget.token,
      initialOutcome: widget.initialOutcome,
    );
    _controller.addListener(_onChanged);
    // After the first frame: a decided result navigates, and that must not happen during build.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _controller.accept();
    });
  }

  @override
  void dispose() {
    _controller.removeListener(_onChanged);
    _controller.dispose();
    super.dispose();
  }

  /// Navigates once: a joined league opens its page; a refusal replaces the link with the result route.
  void _onChanged() {
    if (_navigated || !mounted) return;
    final leagueId = _controller.acceptedLeagueId;
    if (leagueId != null) {
      _navigated = true;
      context.replace(Routes.leaguePath(leagueId));
      return;
    }
    final outcome = _controller.outcome;
    // The result route has no token; it must not replace itself again.
    if (outcome != null && widget.token != null) {
      _navigated = true;
      context.replace(Routes.invitations, extra: outcome);
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    return AppScaffold(
      body: SingleChildScrollView(
        padding: const EdgeInsets.symmetric(vertical: AppSpacing.lg),
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: _contentMaxWidth),
            child: ListenableBuilder(
              listenable: _controller,
              builder: (context, _) => Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  PageHeading(l10n.invitationTitle),
                  Padding(
                    padding: const EdgeInsets.all(AppSpacing.md),
                    child: _buildBody(context, l10n),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildBody(BuildContext context, AppLocalizations l10n) {
    final error = _controller.error;
    if (error != null) {
      return ErrorView(error: error, onRetry: _controller.accept);
    }
    final outcome = _controller.outcome;
    if (outcome != null) {
      return _Result(
        message: _outcomeText(l10n, outcome),
        buttonLabel: l10n.invitationGoToDashboard,
        onPressed: () => context.go(Routes.dashboard),
      );
    }
    // Waiting for the first call, or in flight, or handed over to the success navigation.
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        const CircularProgressIndicator(),
        const SizedBox(height: AppSpacing.md),
        Text(
          l10n.invitationAccepting,
          textAlign: TextAlign.center,
          style: Theme.of(context).textTheme.bodyLarge,
        ),
      ],
    );
  }

  String _outcomeText(AppLocalizations l10n, InvitationOutcome outcome) =>
      switch (outcome) {
        InvitationOutcome.invalid => l10n.invitationInvalid,
        InvitationOutcome.revoked => l10n.invitationRevoked,
        InvitationOutcome.alreadyAccepted => l10n.invitationAlreadyAccepted,
        InvitationOutcome.expired => l10n.invitationExpired,
        InvitationOutcome.emailMismatch => l10n.invitationEmailMismatch,
      };
}

/// Widest the invitation result gets on wide screens.
const double _contentMaxWidth = 480;

/// A result screen: the explanation and one button to the dashboard.
class _Result extends StatelessWidget {
  const _Result({
    required this.message,
    required this.buttonLabel,
    required this.onPressed,
  });

  final String message;
  final String buttonLabel;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(
          message,
          textAlign: TextAlign.center,
          style: Theme.of(context).textTheme.bodyLarge,
        ),
        const SizedBox(height: AppSpacing.lg),
        FilledButton(onPressed: onPressed, child: Text(buttonLabel)),
      ],
    );
  }
}
