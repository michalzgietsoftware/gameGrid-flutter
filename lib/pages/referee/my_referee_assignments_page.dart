import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../../app_dependencies.dart';
import '../../components/app_error_message.dart';
import '../../components/app_scaffold.dart';
import '../../components/confirm_dialog.dart';
import '../../components/error_view.dart';
import '../../components/loading_view.dart';
import '../../components/snackbar_service.dart';
import '../../controllers/base_controller.dart';
import '../../controllers/my_referee_assignments_controller.dart';
import '../../design/tokens.dart';
import '../../domain/result.dart';
import '../../l10n/generated/app_localizations.dart';
import '../../models/my_referee_assignment.dart';
import '../../router/routes.dart';

/// "My refereeing" (S106, `/referee-assignments`): the matches the signed-in user is assigned to as a
/// referee. Pending matches get Confirm and Decline; a confirmed match gets Decline, which withdraws and
/// asks first. The controller holds the state; this page only shows it and forwards the taps.
class MyRefereeAssignmentsPage extends StatefulWidget {
  const MyRefereeAssignmentsPage({super.key});

  @override
  State<MyRefereeAssignmentsPage> createState() =>
      _MyRefereeAssignmentsPageState();
}

class _MyRefereeAssignmentsPageState extends State<MyRefereeAssignmentsPage> {
  bool _initialised = false;
  late MyRefereeAssignmentsController _controller;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_initialised) return;
    _initialised = true;
    // bootstrapApp and the test helper always wire the referee service.
    _controller = MyRefereeAssignmentsController(
      Dependencies.of(context).matchReferees!,
    )..load();
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  Future<void> _confirm(MyRefereeAssignment match) async {
    final result = await _controller.confirm(match.matchId);
    if (!mounted) return;
    _reportIfFailed(result);
  }

  Future<void> _decline(MyRefereeAssignment match) async {
    final result = await _controller.decline(match.matchId);
    if (!mounted) return;
    _reportIfFailed(result);
  }

  /// Asks before a withdrawal from a confirmed match. The dialog stays open on a failed call and
  /// shows the error itself.
  Future<void> _withdraw(MyRefereeAssignment match) async {
    final l10n = AppLocalizations.of(context);
    await showConfirmDialog(
      context,
      title: _teams(l10n, match),
      message: l10n.myRefereeingWithdrawConfirm,
      confirmLabel: l10n.myRefereeingDecline,
      destructive: true,
      onConfirm: () => _controller.decline(match.matchId),
    );
  }

  void _reportIfFailed(Result<void> result) {
    if (result case Err<void>(:final error)) {
      const SnackbarService().showError(
        context,
        appErrorMessage(context, error),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    return AppScaffold(
      title: l10n.myRefereeingTitle,
      backPath: Routes.dashboard,
      body: ListenableBuilder(
        listenable: _controller,
        builder: (context, _) {
          switch (_controller.state) {
            case ViewState.idle:
            case ViewState.loading:
              return const LoadingView();
            case ViewState.error:
              return ErrorView(
                error: _controller.error!,
                onRetry: _controller.load,
              );
            case ViewState.ready:
              return _content(context, l10n);
          }
        },
      ),
    );
  }

  Widget _content(BuildContext context, AppLocalizations l10n) {
    final pending = _controller.pending;
    final confirmed = _controller.confirmed;
    if (pending.isEmpty && confirmed.isEmpty) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(AppSpacing.md),
          child: Text(
            l10n.myRefereeingEmpty,
            textAlign: TextAlign.center,
            style: Theme.of(context).textTheme.bodyLarge,
          ),
        ),
      );
    }
    return ListView(
      padding: const EdgeInsets.symmetric(vertical: AppSpacing.md),
      children: [
        if (pending.isNotEmpty) ...[
          _SectionTitle(l10n.myRefereeingPending),
          for (final match in pending)
            _MatchTile(
              match: match,
              actions: [
                FilledButton(
                  onPressed: _controller.isBusy(match.matchId)
                      ? null
                      : () => _confirm(match),
                  child: Text(l10n.myRefereeingConfirm),
                ),
                OutlinedButton(
                  onPressed: _controller.isBusy(match.matchId)
                      ? null
                      : () => _decline(match),
                  child: Text(l10n.myRefereeingDecline),
                ),
              ],
            ),
        ],
        if (confirmed.isNotEmpty) ...[
          _SectionTitle(l10n.myRefereeingConfirmed),
          for (final match in confirmed)
            _MatchTile(
              match: match,
              actions: [
                OutlinedButton(
                  onPressed: _controller.isBusy(match.matchId)
                      ? null
                      : () => _withdraw(match),
                  child: Text(l10n.myRefereeingDecline),
                ),
              ],
            ),
        ],
      ],
    );
  }
}

/// The "A vs B" line of a match, in the current language.
String _teams(AppLocalizations l10n, MyRefereeAssignment match) =>
    '${match.homeTeamName} ${l10n.matchVs} ${match.awayTeamName}';

class _SectionTitle extends StatelessWidget {
  const _SectionTitle(this.text);

  final String text;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(
        AppSpacing.md,
        AppSpacing.md,
        AppSpacing.md,
        AppSpacing.sm,
      ),
      child: Semantics(
        header: true,
        child: Text(text, style: Theme.of(context).textTheme.titleMedium),
      ),
    );
  }
}

class _MatchTile extends StatelessWidget {
  const _MatchTile({required this.match, required this.actions});

  final MyRefereeAssignment match;
  final List<Widget> actions;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final theme = Theme.of(context);
    final when = DateFormat.yMMMEd(l10n.localeName)
        .add_Hm()
        .format(match.scheduledAt.toLocal());
    return Card(
      margin: const EdgeInsets.symmetric(
        horizontal: AppSpacing.md,
        vertical: AppSpacing.sm,
      ),
      child: Padding(
        padding: const EdgeInsets.all(AppSpacing.md),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              '${match.leagueName} (${match.seasonName})',
              style: theme.textTheme.labelLarge,
            ),
            const SizedBox(height: AppSpacing.xs),
            Text(_teams(l10n, match), style: theme.textTheme.titleMedium),
            const SizedBox(height: AppSpacing.xs),
            Text(when, style: theme.textTheme.bodyMedium),
            const SizedBox(height: AppSpacing.sm),
            Wrap(
              spacing: AppSpacing.sm,
              runSpacing: AppSpacing.sm,
              children: actions,
            ),
          ],
        ),
      ),
    );
  }
}
