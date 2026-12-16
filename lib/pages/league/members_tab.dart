import 'package:flutter/material.dart';

import '../../components/app_error_message.dart';
import '../../components/confirm_dialog.dart';
import '../../components/error_view.dart';
import '../../components/loading_view.dart';
import '../../components/snackbar_service.dart';
import '../../controllers/base_controller.dart';
import '../../controllers/invitations_controller.dart';
import '../../controllers/members_controller.dart';
import '../../design/tokens.dart';
import '../../domain/league_rules.dart';
import '../../domain/result.dart';
import '../../design/component_tokens.dart';
import '../../l10n/generated/app_localizations.dart';
import '../../models/league_member.dart';
import 'add_member_dialog.dart';
import 'invite_member_dialog.dart';
import 'pending_invitations_section.dart';
import 'tab_scroll_view.dart';

/// Touch target of the row menu and its busy spinner (48 dp, the app's minimum).
const double _rowTapTarget = 48;

/// Members tab of the league page (S123): the member list with each role, the owner's controls.
///
/// The Add button and the row menus (admin, viewer, remove) show only when
/// `LeagueRules.canManageMembersAsRole` is true for the controller's caller role (the owner). The owner row never has a menu. The e-mail shows under the
/// name only where the service filled it (the owner's view). Errors of a change are shown in a snackbar
/// with the mapped text; a failed background reload keeps the list and shows its message under the list.
class MembersTab extends StatelessWidget {
  const MembersTab({
    super.key,
    required this.controller,
    required this.rules,
    this.invitations,
  });

  final MembersController controller;
  final LeagueRules rules;

  /// The pending invitations (S61). Null when the page does not build them; the Invite button and the
  /// pending list show only when this is set and the caller may manage members.
  final InvitationsController? invitations;

  @override
  Widget build(BuildContext context) {
    final canManage = rules.canManageMembersAsRole(controller.callerRole);
    final invites = canManage ? invitations : null;
    return ListenableBuilder(
      listenable: controller,
      builder: (context, _) => TabScrollView(
        slivers: [
          SliverToBoxAdapter(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                if (canManage)
                  Wrap(
                    alignment: WrapAlignment.end,
                    spacing: AppSpacing.sm,
                    runSpacing: AppSpacing.sm,
                    children: [
                      if (invites != null)
                        OutlinedButton.icon(
                          onPressed: () => _invite(context, invites),
                          icon: const Icon(Icons.mail_outline),
                          label: Text(
                            AppLocalizations.of(context).membersInvite,
                          ),
                        ),
                      FilledButton.icon(
                        onPressed: () =>
                            showAddMemberDialog(context, members: controller),
                        icon: const Icon(Icons.person_add_alt_1),
                        label: Text(AppLocalizations.of(context).membersAdd),
                      ),
                    ],
                  ),
                if (controller.refreshError case final refreshError?) ...[
                  // The gap below the action row; without one the tab gap alone is above the text.
                  if (canManage) const SizedBox(height: AppSpacing.xs),
                  Text(
                    appErrorMessage(context, refreshError),
                    style: Theme.of(context).textTheme.bodySmall
                        ?.copyWith(color: Theme.of(context).colorScheme.error),
                  ),
                ],
                // The gap above the list; only when a row above it is shown (no leading gap otherwise).
                if (canManage || controller.refreshError != null)
                  const SizedBox(height: AppSpacing.sm),
              ],
            ),
          ),
          ..._body(context, canManage),
          if (invites != null)
            SliverToBoxAdapter(
              child: Padding(
                padding: const EdgeInsets.only(top: AppSpacing.lg),
                child: PendingInvitationsSection(controller: invites),
              ),
            ),
        ],
      ),
    );
  }

  /// Opens the invite dialog; a created invitation is confirmed by a snackbar (the pending list reloads).
  Future<void> _invite(
    BuildContext context,
    InvitationsController invites,
  ) async {
    final sent = await showInviteMemberDialog(context, invitations: invites);
    if (sent && context.mounted) {
      const SnackbarService().showSuccess(
        context,
        AppLocalizations.of(context).inviteSent,
      );
    }
  }

  List<Widget> _body(BuildContext context, bool canManage) {
    final error = controller.error;
    if (controller.state == ViewState.error && error != null) {
      return [
        SliverFillRemaining(
          hasScrollBody: false,
          child: ErrorView(error: error, onRetry: controller.load),
        ),
      ];
    }
    if (controller.state == ViewState.idle || controller.loading) {
      return const [
        SliverFillRemaining(hasScrollBody: false, child: LoadingView()),
      ];
    }
    final members = controller.members;
    final l10n = AppLocalizations.of(context);
    final others = members.where((m) => m.role != LeagueRole.owner).isEmpty;
    return [
      SliverList.builder(
        itemCount: members.length,
        itemBuilder: (context, index) => Padding(
          padding: const EdgeInsets.only(bottom: AppSpacing.sm),
          child: _MemberRow(
            member: members[index],
            controller: controller,
            canManage: canManage,
          ),
        ),
      ),
      if (others)
        SliverToBoxAdapter(
          child: Padding(
            padding: const EdgeInsets.only(top: AppSpacing.sm),
            child: Text(
              l10n.membersEmpty,
              style: Theme.of(context).textTheme.bodyMedium,
            ),
          ),
        ),
    ];
  }
}

/// The actions of a row menu. Role items are the two grantable roles; the owner row has no menu.
enum _MemberAction { makeAdmin, makeViewer, remove }

class _MemberRow extends StatelessWidget {
  const _MemberRow({
    required this.member,
    required this.controller,
    required this.canManage,
  });

  final LeagueMember member;
  final MembersController controller;
  final bool canManage;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final theme = Theme.of(context);
    final name = member.fullName?.trim().isNotEmpty == true
        ? member.fullName!.trim()
        : l10n.membersUnnamed;
    final email = member.email;
    final isOwner = member.role == LeagueRole.owner;
    final showMenu = canManage && !isOwner;
    final busy = controller.isBusy(member.userId);
    return Semantics(
      container: true,
      // The children (name, e-mail, the menu button) keep their own nodes; the row node carries only
      // the name and the role, not the merged text of its children.
      explicitChildNodes: true,
      label: '$name, ${_roleLabel(l10n, member.role)}',
      child: Container(
        padding: const EdgeInsets.symmetric(
          horizontal: AppSpacing.md,
          vertical: AppSpacing.sm,
        ),
        decoration: BoxDecoration(
          border: Border.all(color: theme.dividerColor),
          borderRadius: BorderRadius.circular(AppComponentTokens.surfaceRadius),
        ),
        child: Row(
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    name,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: theme.textTheme.titleMedium,
                  ),
                  if (email != null)
                    Text(
                      email,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.bodySmall,
                    ),
                ],
              ),
            ),
            const SizedBox(width: AppSpacing.sm),
            _RoleBadge(label: _roleLabel(l10n, member.role)),
            if (showMenu)
              busy
                  ? const SizedBox(
                      width: _rowTapTarget,
                      height: _rowTapTarget,
                      child: Center(
                        child: SizedBox(
                          width: AppSpacing.md,
                          height: AppSpacing.md,
                          child: CircularProgressIndicator(strokeWidth: 2),
                        ),
                      ),
                    )
                  : PopupMenuButton<_MemberAction>(
                      tooltip: l10n.membersRowActions,
                      onSelected: (action) => _onAction(context, l10n, action),
                      itemBuilder: (_) => [
                        PopupMenuItem(
                          value: _MemberAction.makeAdmin,
                          enabled: member.role != LeagueRole.admin,
                          child: Text(l10n.roleAdmin),
                        ),
                        PopupMenuItem(
                          value: _MemberAction.makeViewer,
                          enabled: member.role != LeagueRole.viewer,
                          child: Text(l10n.roleViewer),
                        ),
                        const PopupMenuDivider(),
                        PopupMenuItem(
                          value: _MemberAction.remove,
                          child: Text(l10n.membersRemove),
                        ),
                      ],
                    ),
          ],
        ),
      ),
    );
  }

  Future<void> _onAction(
    BuildContext context,
    AppLocalizations l10n,
    _MemberAction action,
  ) async {
    final userId = member.userId;
    switch (action) {
      case _MemberAction.makeAdmin:
        await _report(context, controller.changeRole(userId, LeagueRole.admin));
      case _MemberAction.makeViewer:
        await _report(
          context,
          controller.changeRole(userId, LeagueRole.viewer),
        );
      case _MemberAction.remove:
        await showConfirmDialog(
          context,
          title: l10n.membersRemove,
          message: l10n.membersRemoveConfirm,
          confirmLabel: l10n.membersRemove,
          destructive: true,
          onConfirm: () => controller.remove(userId),
        );
    }
  }

  /// Shows the mapped error of a change in a snackbar. A success needs no message: the list reloads.
  Future<void> _report(BuildContext context, Future<Result<void>> call) async {
    final result = await call;
    if (!context.mounted) return;
    if (result case Err(:final error)) {
      const SnackbarService().showError(
        context,
        appErrorMessage(context, error),
      );
    }
  }
}

String _roleLabel(AppLocalizations l10n, LeagueRole role) => switch (role) {
  LeagueRole.owner => l10n.roleOwner,
  LeagueRole.admin => l10n.roleAdmin,
  LeagueRole.viewer => l10n.roleViewer,
};

class _RoleBadge extends StatelessWidget {
  const _RoleBadge({required this.label});

  final String label;

  @override
  Widget build(BuildContext context) {
    return ExcludeSemantics(
      child: DecoratedBox(
        decoration: BoxDecoration(
          color: AppColors.surfaceVariant(context),
          border: Border.all(color: AppColors.border(context)),
          borderRadius: BorderRadius.circular(AppComponentTokens.chipRadius),
        ),
        child: Padding(
          padding: const EdgeInsets.symmetric(
            horizontal: AppSpacing.sm,
            vertical: AppSpacing.xs,
          ),
          child: Text(
            label,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: Theme.of(context).textTheme.labelSmall?.copyWith(
              color: AppColors.textPrimary(context),
              fontWeight: FontWeight.w600,
            ),
          ),
        ),
      ),
    );
  }
}
