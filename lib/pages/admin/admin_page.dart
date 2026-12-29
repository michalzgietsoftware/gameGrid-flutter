import 'package:flutter/material.dart';

import '../../app_dependencies.dart';
import '../../components/app_scaffold.dart';
import '../../components/error_view.dart';
import '../../components/loading_view.dart';
import '../../components/page_heading.dart';
import '../../controllers/account_roles_controller.dart';
import '../../controllers/admin_audit_controller.dart';
import '../../controllers/admin_users_controller.dart';
import '../../design/tokens.dart';
import '../../l10n/generated/app_localizations.dart';
import '../../models/account_role.dart';
import '../../router/routes.dart';
import '../not_found_page.dart';
import 'admin_activity_tab.dart';
import 'admin_users_tab.dart';

/// The admin panel (S143, decision 0024, `/admin`): the Users and Activity tabs.
///
/// Waits for the account roles; without `platformAdmin` it shows the not-found view, so the page gives no
/// hint that it exists. That is only the mirror of the database: every admin RPC refuses a caller without
/// the role.
class AdminPage extends StatelessWidget {
  const AdminPage({super.key});

  @override
  Widget build(BuildContext context) {
    final roles = Dependencies.of(context).accountRoles;
    return ListenableBuilder(
      listenable: roles,
      builder: (context, _) {
        if (roles.loaded) {
          return roles.has(AccountRole.platformAdmin)
              ? const _AdminTabs()
              : const NotFoundPage();
        }
        return _AdminShell(child: _waiting(context, roles));
      },
    );
  }

  Widget _waiting(BuildContext context, AccountRolesController roles) {
    final error = roles.error;
    if (error == null) return const LoadingView();
    return ErrorView(error: error, onRetry: roles.refresh);
  }
}

/// The page chrome while the roles are read.
class _AdminShell extends StatelessWidget {
  const _AdminShell({required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) {
    return AppScaffold(
      title: AppLocalizations.of(context).adminPanel,
      backPath: Routes.dashboard,
      body: child,
    );
  }
}

class _AdminTabs extends StatefulWidget {
  const _AdminTabs();

  @override
  State<_AdminTabs> createState() => _AdminTabsState();
}

class _AdminTabsState extends State<_AdminTabs> {
  bool _initialised = false;
  late AdminUsersController _users;
  late AdminAuditController _audit;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_initialised) return;
    _initialised = true;
    // bootstrapApp and the test helper always wire the admin service.
    final service = Dependencies.of(context).admin!;
    _users = AdminUsersController(service)..load();
    _audit = AdminAuditController(service)..load();
  }

  @override
  void dispose() {
    _users.dispose();
    _audit.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    return DefaultTabController(
      length: 2,
      child: _AdminShell(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            PageHeading(l10n.adminPanel),
            const SizedBox(height: AppSpacing.sm),
            TabBar(
              tabs: [
                Tab(text: l10n.adminTabUsers),
                Tab(text: l10n.adminTabActivity),
              ],
            ),
            Expanded(
              child: TabBarView(
                children: [
                  AdminUsersTab(controller: _users),
                  AdminActivityTab(controller: _audit),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
