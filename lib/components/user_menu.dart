import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../app_dependencies.dart';
import '../controllers/account_roles_controller.dart';
import '../design/tokens.dart';
import '../domain/result.dart';
import '../l10n/generated/app_localizations.dart';
import '../models/account_role.dart';
import '../router/routes.dart';
import 'app_error_message.dart';
import 'snackbar_service.dart';

/// Widest the email label gets in the button before it is cut with an ellipsis.
const double _labelMaxWidth = 180;

enum _UserMenuAction { myTeams, myRefereeing, admin, profile, logout }

/// Signed-in menu in the top bar (S17, SCR-TOPBAR): the email as the button label, a disabled
/// email header, then Profile and Logout.
///
/// Logout calls `SessionController.signOut`. The menu closes on selection, so the progress shows on
/// the button itself: it reads "Logging out..." and is disabled until the sign-out returns. On
/// success the router goes to `/` even when the guard has already moved a protected page to
/// `/login` (and so unmounted this menu).
class UserMenu extends StatefulWidget {
  const UserMenu({super.key, required this.email});

  final String email;

  @override
  State<UserMenu> createState() => _UserMenuState();
}

class _UserMenuState extends State<UserMenu> {
  bool _loggingOut = false;
  bool _initialised = false;
  late AccountRolesController _roles;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_initialised) return;
    _initialised = true;
    _roles = Dependencies.of(context).accountRoles;
  }

  void _onSelected(_UserMenuAction action) {
    switch (action) {
      case _UserMenuAction.myTeams:
        context.go(Routes.myTeams);
      case _UserMenuAction.myRefereeing:
        context.go(Routes.myRefereeing);
      case _UserMenuAction.admin:
        context.go(Routes.admin);
      case _UserMenuAction.profile:
        context.go(Routes.profile);
      case _UserMenuAction.logout:
        _logout();
    }
  }

  Future<void> _logout() async {
    // The router is captured before the await: a successful sign-out lets the guard move a
    // protected page to /login, which unmounts this menu, so the success path must not touch
    // the context again.
    final router = GoRouter.of(context);
    final session = Dependencies.of(context).session;
    setState(() => _loggingOut = true);
    final result = await session.signOut();
    switch (result) {
      case Ok<void>():
        router.go(Routes.landing);
      case Err<void>(:final error):
        if (!mounted) return;
        setState(() => _loggingOut = false);
        const SnackbarService().showError(
          context,
          appErrorMessage(context, error),
        );
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final theme = Theme.of(context);
    final label = _loggingOut ? l10n.userMenuLoggingOut : widget.email;
    return PopupMenuButton<_UserMenuAction>(
      enabled: !_loggingOut,
      tooltip: l10n.userMenuAccount,
      onSelected: _onSelected,
      itemBuilder: (context) => [
        PopupMenuItem<_UserMenuAction>(
          enabled: false,
          child: Text(
            widget.email,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
          ),
        ),
        const PopupMenuDivider(),
        PopupMenuItem<_UserMenuAction>(
          value: _UserMenuAction.myTeams,
          child: Text(l10n.myTeamsTitle),
        ),
        // The entry follows the referee account role (S138); the menu is built each time it opens.
        if (_roles.has(AccountRole.referee))
          PopupMenuItem<_UserMenuAction>(
            value: _UserMenuAction.myRefereeing,
            child: Text(l10n.myRefereeingTitle),
          ),
        // The entry follows the platform_admin role (S143); the database refuses every admin call anyway.
        if (_roles.has(AccountRole.platformAdmin))
          PopupMenuItem<_UserMenuAction>(
            value: _UserMenuAction.admin,
            child: Text(l10n.adminPanel),
          ),
        PopupMenuItem<_UserMenuAction>(
          value: _UserMenuAction.profile,
          child: Text(l10n.profileTitle),
        ),
        PopupMenuItem<_UserMenuAction>(
          value: _UserMenuAction.logout,
          child: Text(l10n.userMenuLogout),
        ),
      ],
      child: Semantics(
        label: _loggingOut ? l10n.userMenuLoggingOut : l10n.userMenuAccount,
        child: ExcludeSemantics(
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: AppSpacing.sm),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                if (_loggingOut) ...[
                  const SizedBox.square(
                    dimension: AppSpacing.lg,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  ),
                  const SizedBox(width: AppSpacing.sm),
                ],
                ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: _labelMaxWidth),
                  child: Text(
                    label,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: theme.textTheme.labelLarge,
                  ),
                ),
                const Icon(Icons.arrow_drop_down),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
