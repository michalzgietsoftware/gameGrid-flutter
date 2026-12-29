import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../../components/app_error_message.dart';
import '../../components/empty_view.dart';
import '../../components/error_view.dart';
import '../../components/loading_view.dart';
import '../../controllers/admin_audit_controller.dart';
import '../../controllers/base_controller.dart';
import '../../design/tokens.dart';
import '../../l10n/generated/app_localizations.dart';
import '../../models/account_role.dart';
import '../../models/admin_audit_entry.dart';
import 'admin_users_tab.dart' show roleLabel;

/// The Activity tab (S143): the admin audit log, newest first, with "Load more".
class AdminActivityTab extends StatefulWidget {
  const AdminActivityTab({super.key, required this.controller});

  final AdminAuditController controller;

  @override
  State<AdminActivityTab> createState() => _AdminActivityTabState();
}

class _AdminActivityTabState extends State<AdminActivityTab>
    with AutomaticKeepAliveClientMixin {
  @override
  bool get wantKeepAlive => true;

  AdminAuditController get _controller => widget.controller;

  @override
  Widget build(BuildContext context) {
    super.build(context);
    final l10n = AppLocalizations.of(context);
    return ListenableBuilder(
      listenable: _controller,
      builder: (context, _) {
        switch (_controller.state) {
          case ViewState.idle:
          case ViewState.loading:
            return const LoadingView(skeleton: true);
          case ViewState.error:
            return ErrorView(
              error: _controller.error!,
              onRetry: _controller.load,
            );
          case ViewState.ready:
            return _list(context, l10n);
        }
      },
    );
  }

  Widget _list(BuildContext context, AppLocalizations l10n) {
    final entries = _controller.entries;
    if (entries.isEmpty) {
      return EmptyView(
        icon: Icons.history,
        title: l10n.adminNoActivity,
        body: '',
      );
    }
    final format = DateFormat.yMMMd(l10n.localeName).add_Hm();
    final loadMoreError = _controller.loadMoreError;
    return ListView(
      padding: const EdgeInsets.symmetric(vertical: AppSpacing.md),
      children: [
        for (final entry in entries)
          ListTile(
            title: Text(_text(l10n, entry)),
            subtitle: Text(format.format(entry.createdAt.toLocal())),
          ),
        if (loadMoreError != null)
          Padding(
            padding: const EdgeInsets.all(AppSpacing.md),
            child: Text(
              appErrorMessage(context, loadMoreError),
              style: TextStyle(color: Theme.of(context).colorScheme.error),
            ),
          ),
        if (_controller.hasMore)
          Padding(
            padding: const EdgeInsets.all(AppSpacing.md),
            child: Center(
              child: OutlinedButton(
                onPressed: _controller.loadingMore
                    ? null
                    : _controller.loadMore,
                child: Text(l10n.adminLoadMore),
              ),
            ),
          ),
      ],
    );
  }

  /// The line of an entry. A deleted account (null e-mail) shows a dash; an action this app version does
  /// not know shows its raw value.
  String _text(AppLocalizations l10n, AdminAuditEntry entry) {
    final actor = entry.actorEmail ?? '-';
    final target = entry.targetEmail ?? '-';
    final wire = entry.role;
    final known = wire == null ? null : AccountRole.fromWire(wire);
    final role = known == null ? (wire ?? '-') : roleLabel(l10n, known);
    return switch (entry.action) {
      'role_granted' => l10n.adminActionRoleGranted(actor, role, target),
      'role_revoked' => l10n.adminActionRoleRevoked(actor, role, target),
      'password_reset_sent' => l10n.adminActionPasswordResetSent(actor, target),
      'email_changed' => l10n.adminActionEmailChanged(actor, target),
      'full_name_changed' => l10n.adminActionFullNameChanged(actor, target),
      _ => '${entry.action}: $actor, $target',
    };
  }
}
