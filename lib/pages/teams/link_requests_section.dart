import 'package:flutter/material.dart';

import '../../app_dependencies.dart';
import '../../components/app_error_message.dart';
import '../../components/request_card.dart';
import '../../components/snackbar_service.dart';
import '../../controllers/base_controller.dart';
import '../../controllers/link_requests_controller.dart';
import '../../design/tokens.dart';
import '../../domain/app_error.dart';
import '../../domain/result.dart';
import '../../l10n/generated/app_localizations.dart';
import '../../models/team_link_request.dart';
import 'link_accept_dialog.dart';
import 'team_messages.dart';

/// Manager inbox on `/teams` (S98): the league requests for the teams the signed-in user manages.
///
/// The section owns a [LinkRequestsController] created from [Dependencies] (teamLinks) and loaded on
/// mount. It is hidden while loading and when there are no requests; a load error shows a short text
/// with Retry, and never hides the teams list below it. Accept asks first (the dialog shows the
/// request text, and the public-league note when the league is public); decline acts at once. The
/// result of each answer is a snackbar; a failed answer keeps the request in the list.
///
/// With no teamLinks dependency the section builds nothing.
class LinkRequestsSection extends StatefulWidget {
  const LinkRequestsSection({super.key});

  @override
  State<LinkRequestsSection> createState() => _LinkRequestsSectionState();
}

class _LinkRequestsSectionState extends State<LinkRequestsSection> {
  bool _initialised = false;
  LinkRequestsController? _controller;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_initialised) return;
    _initialised = true;
    final links = Dependencies.of(context).teamLinks;
    if (links == null) return;
    _controller = LinkRequestsController(links)..load();
  }

  @override
  void dispose() {
    _controller?.dispose();
    super.dispose();
  }

  /// Asks, then accepts. Declining does not ask.
  Future<void> _accept(
    LinkRequestsController controller,
    TeamLinkRequest request,
  ) async {
    final l10n = AppLocalizations.of(context);
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (_) => LinkAcceptDialog(
        text: requestSentence(l10n, request),
        showNote: request.leagueIsPublic == true,
      ),
    );
    if (confirmed != true || !mounted) return;
    await _answer(controller, request, accept: true);
  }

  Future<void> _answer(
    LinkRequestsController controller,
    TeamLinkRequest request, {
    required bool accept,
  }) async {
    final result = await controller.respond(request, accept: accept);
    if (!mounted) return;
    final l10n = AppLocalizations.of(context);
    final snackbar = const SnackbarService();
    switch (result) {
      case Ok<void>():
        snackbar.showSuccess(
          context,
          accept ? l10n.linkRequestAccepted : l10n.linkRequestDeclined,
        );
      case Err<void>(:final error):
        snackbar.showError(context, teamErrorMessage(context, error));
    }
  }

  @override
  Widget build(BuildContext context) {
    final controller = _controller;
    if (controller == null) return const SizedBox.shrink();
    return ListenableBuilder(
      listenable: controller,
      builder: (context, _) {
        if (controller.state == ViewState.error) {
          return _LoadError(error: controller.error!, onRetry: controller.load);
        }
        if (controller.state != ViewState.ready ||
            controller.requests.isEmpty) {
          return const SizedBox.shrink();
        }
        return _Requests(
          controller: controller,
          onAccept: (request) => _accept(controller, request),
          onDecline: (request) => _answer(controller, request, accept: false),
        );
      },
    );
  }
}

class _Requests extends StatelessWidget {
  const _Requests({
    required this.controller,
    required this.onAccept,
    required this.onDecline,
  });

  final LinkRequestsController controller;
  final ValueChanged<TeamLinkRequest> onAccept;
  final ValueChanged<TeamLinkRequest> onDecline;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    // Stretch: each request card takes the full width, as the cards of the dashboard do (S141).
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Align(
          alignment: AlignmentDirectional.centerStart,
          child: Text(
            l10n.linkRequestsTitle,
            style: Theme.of(context).textTheme.titleMedium,
          ),
        ),
        const SizedBox(height: AppSpacing.sm),
        for (final request in controller.requests)
          Padding(
            padding: const EdgeInsets.only(bottom: AppSpacing.sm),
            child: RequestCard(
              text: Text(requestSentence(l10n, request)),
              actions: [
                FilledButton(
                  onPressed: controller.isResponding(request.id)
                      ? null
                      : () => onAccept(request),
                  child: Text(l10n.linkRequestAccept),
                ),
                OutlinedButton(
                  onPressed: controller.isResponding(request.id)
                      ? null
                      : () => onDecline(request),
                  child: Text(l10n.linkRequestDecline),
                ),
              ],
            ),
          ),
        const SizedBox(height: AppSpacing.md),
      ],
    );
  }
}

class _LoadError extends StatelessWidget {
  const _LoadError({required this.error, required this.onRetry});

  final AppError error;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    return Padding(
      padding: const EdgeInsets.only(bottom: AppSpacing.md),
      child: Wrap(
        crossAxisAlignment: WrapCrossAlignment.center,
        spacing: AppSpacing.sm,
        children: [
          Text(
            appErrorMessage(context, error),
            style: TextStyle(color: Theme.of(context).colorScheme.error),
          ),
          TextButton(onPressed: onRetry, child: Text(l10n.commonRetry)),
        ],
      ),
    );
  }
}
