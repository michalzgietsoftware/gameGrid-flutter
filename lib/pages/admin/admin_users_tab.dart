import 'package:flutter/material.dart';

import '../../components/breakpoints.dart';
import '../../components/empty_view.dart';
import '../../components/error_view.dart';
import '../../components/loading_view.dart';
import '../../components/app_error_message.dart';
import '../../controllers/admin_users_controller.dart';
import '../../controllers/base_controller.dart';
import '../../design/tokens.dart';
import '../../l10n/generated/app_localizations.dart';
import '../../models/account_role.dart';
import '../../models/admin_user.dart';
import 'admin_user_details.dart';

/// Width of the gold bar at the start of the selected row.
const double _selectionBarWidth = 3;

/// The Users tab (S143): the search field, the result list with "Load more", and the details of the
/// picked account (a side panel on wide screens, a full-height sheet on narrow ones).
class AdminUsersTab extends StatefulWidget {
  const AdminUsersTab({super.key, required this.controller});

  final AdminUsersController controller;

  @override
  State<AdminUsersTab> createState() => _AdminUsersTabState();
}

class _AdminUsersTabState extends State<AdminUsersTab>
    with AutomaticKeepAliveClientMixin {
  @override
  bool get wantKeepAlive => true;

  AdminUsersController get _controller => widget.controller;

  Future<void> _open(AdminUser user) async {
    _controller.select(user);
    if (isWide(context)) return;
    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      builder: (context) => SizedBox(
        height: MediaQuery.sizeOf(context).height,
        child: AdminUserDetails(controller: _controller, onClose: _closeSheet),
      ),
    );
    _controller.select(null);
  }

  void _closeSheet() => Navigator.of(context).maybePop();

  @override
  Widget build(BuildContext context) {
    super.build(context);
    final l10n = AppLocalizations.of(context);
    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.symmetric(vertical: AppSpacing.md),
          child: TextField(
            decoration: InputDecoration(
              prefixIcon: const Icon(Icons.search),
              hintText: l10n.adminSearchHint,
              border: const OutlineInputBorder(),
            ),
            onChanged: _controller.setQuery,
          ),
        ),
        Expanded(
          child: ListenableBuilder(
            listenable: _controller,
            builder: (context, _) => _body(context, l10n),
          ),
        ),
      ],
    );
  }

  Widget _body(BuildContext context, AppLocalizations l10n) {
    switch (_controller.state) {
      case ViewState.idle:
      case ViewState.loading:
        return const LoadingView(skeleton: true);
      case ViewState.error:
        return ErrorView(error: _controller.error!, onRetry: _controller.load);
      case ViewState.ready:
        break;
    }
    final list = _controller.users.isEmpty
        ? EmptyView(icon: Icons.search_off, title: l10n.adminNoUsers, body: '')
        : _list(context, l10n);
    final selected = _controller.selected;
    if (!isWide(context) || selected == null) return list;
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Expanded(child: list),
        const SizedBox(width: AppSpacing.md),
        Expanded(
          child: Card(
            margin: EdgeInsets.zero,
            child: AdminUserDetails(
              controller: _controller,
              onClose: () => _controller.select(null),
            ),
          ),
        ),
      ],
    );
  }

  Widget _list(BuildContext context, AppLocalizations l10n) {
    final users = _controller.users;
    final selectedId = _controller.selected?.userId;
    final loadMoreError = _controller.loadMoreError;
    final rows = ListView(
      shrinkWrap: true,
      children: [
        for (final user in users)
          _row(context, l10n, user, selected: user.userId == selectedId),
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
    // The list sits on a card surface like the league cards (S162); ListTile paints on the Card.
    // The card wraps its rows and sits at the top (S167).
    return Align(
      alignment: Alignment.topCenter,
      child: Card(
        margin: EdgeInsets.zero,
        clipBehavior: Clip.antiAlias,
        child: rows,
      ),
    );
  }

  /// One account row. Selected: surfaceVariant with a gold bar at the start and the normal text
  /// colour; hover: surfaceVariant without the bar (S167).
  Widget _row(
    BuildContext context,
    AppLocalizations l10n,
    AdminUser user, {
    required bool selected,
  }) {
    final tile = ListTile(
      selected: selected,
      selectedColor: AppColors.textPrimary(context),
      hoverColor: AppColors.surfaceVariant(context),
      selectedTileColor: AppColors.surfaceVariant(context),
      title: Text(user.email, overflow: TextOverflow.ellipsis),
      subtitle: _subtitle(l10n, user),
      trailing: const Icon(Icons.chevron_right),
      onTap: () => _open(user),
    );
    if (!selected) return tile;
    return DecoratedBox(
      key: ValueKey('admin-selected-${user.userId}'),
      position: DecorationPosition.foreground,
      decoration: BoxDecoration(
        border: BorderDirectional(
          start: BorderSide(color: AppColors.gold, width: _selectionBarWidth),
        ),
      ),
      child: tile,
    );
  }

  Widget? _subtitle(AppLocalizations l10n, AdminUser user) {
    final name = user.fullName;
    final chips = [
      for (final role in AccountRole.values)
        if (user.roles.contains(role) && role != AccountRole.statistician)
          Chip(
            label: Text(roleLabel(l10n, role)),
            visualDensity: VisualDensity.compact,
          ),
    ];
    if ((name == null || name.isEmpty) && chips.isEmpty) return null;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (name != null && name.isNotEmpty) Text(name),
        if (chips.isNotEmpty)
          Wrap(
            spacing: AppSpacing.xs,
            runSpacing: AppSpacing.xs,
            children: chips,
          ),
      ],
    );
  }
}

/// The localised name of an account role in the admin panel.
String roleLabel(AppLocalizations l10n, AccountRole role) => switch (role) {
  AccountRole.organizer => l10n.adminRoleOrganizer,
  AccountRole.teamOwner => l10n.adminRoleTeamOwner,
  AccountRole.referee => l10n.adminRoleReferee,
  AccountRole.platformAdmin => l10n.adminRoleAdmin,
  AccountRole.statistician => l10n.teamRoleStatistician,
};
