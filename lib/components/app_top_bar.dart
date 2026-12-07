import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../app_dependencies.dart';
import '../controllers/session_controller.dart';
import '../design/component_tokens.dart';
import '../design/tokens.dart';
import '../l10n/generated/app_localizations.dart';
import '../router/routes.dart';
import 'app_logo.dart';
import 'user_menu.dart';

/// Compact text buttons for the top bar. The theme's button size would not leave room for the
/// brand beside two buttons at 320 dp.
final ButtonStyle _topBarButton = TextButton.styleFrom(
  minimumSize: const Size(0, AppComponentTokens.controlMinHeight),
  padding: const EdgeInsets.symmetric(horizontal: AppSpacing.xs),
);

/// The top bar of every page built with `AppScaffold` (S17, SCR-TOPBAR). An AppBar replacement.
///
/// Left: the logo and app name (link to `/`), then the page [title] when there is one. Right:
/// [actions], then the user menu when signed in, otherwise the Sign In button and, when
/// `flags.registerAccount` is on, the Sign Up button. Rebuilds on every session change.
class AppTopBar extends StatelessWidget implements PreferredSizeWidget {
  const AppTopBar({super.key, this.title, this.actions = const []});

  /// Already localised by the caller.
  final String? title;
  final List<Widget> actions;

  @override
  Size get preferredSize => const Size.fromHeight(kToolbarHeight);

  @override
  Widget build(BuildContext context) {
    final deps = Dependencies.of(context);
    return ListenableBuilder(
      listenable: deps.session,
      builder: (context, _) {
        final session = deps.session;
        final user = session.status == SessionStatus.signedIn
            ? session.user
            : null;
        final l10n = AppLocalizations.of(context);
        return AppBar(
          title: _Brand(title: title),
          actions: [
            ...actions,
            if (user != null)
              UserMenu(email: user.email)
            else ...[
              TextButton(
                style: _topBarButton,
                onPressed: () => context.go(Routes.login),
                child: Text(l10n.topBarSignIn),
              ),
              if (deps.flags.registerAccount)
                TextButton(
                  style: _topBarButton,
                  onPressed: () => context.go(Routes.register),
                  child: Text(l10n.topBarSignUp),
                ),
            ],
          ],
        );
      },
    );
  }
}

/// Logo and app name (link to `/`), then the page title. Everything is inside flexible regions or
/// a [FittedBox], so the brand shrinks (logo last, then the texts with an ellipsis) instead of
/// overflowing when the actions take most of a 320 dp bar.
class _Brand extends StatelessWidget {
  const _Brand({this.title});

  final String? title;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final theme = Theme.of(context);
    final style =
        theme.appBarTheme.titleTextStyle ?? theme.textTheme.titleLarge;
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Flexible(
          child: InkWell(
            onTap: () => context.go(Routes.landing),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                const FittedBox(
                  fit: BoxFit.scaleDown,
                  child: ExcludeSemantics(child: AppLogo()),
                ),
                Flexible(
                  child: Padding(
                    padding: const EdgeInsets.only(left: AppSpacing.sm),
                    child: Text(
                      l10n.appTitle,
                      style: style,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
        if (title != null)
          Flexible(
            child: Padding(
              padding: const EdgeInsets.only(left: AppSpacing.sm),
              child: Text(
                title!,
                style: style,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
            ),
          ),
      ],
    );
  }
}
