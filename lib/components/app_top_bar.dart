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

/// Height of the thin separator between the app name and the page title.
const double _separatorHeight = 20;

/// Back button in the leading slot. Pages open with `context.go`, so the AppBar has no route to
/// pop: the button goes to [path] instead. Shown only when a page sets `backPath`.
class TopBarBackButton extends StatelessWidget {
  const TopBarBackButton({super.key, required this.path});

  /// The in-app location the button opens.
  final String path;

  @override
  Widget build(BuildContext context) {
    return IconButton(
      icon: const Icon(Icons.arrow_back),
      tooltip: AppLocalizations.of(context).topBarBack,
      onPressed: () => context.go(path),
    );
  }
}

/// The top bar of every page built with `AppScaffold` (S17, SCR-TOPBAR). An AppBar replacement.
///
/// Left: [backPath] as a back button when set, then the logo and app name (link to `/`), then the
/// page [title] when there is one, separated from the app name. Right: [actions], then the user
/// menu when signed in, otherwise the Sign In button and, when `flags.registerAccount` is on, the
/// Sign Up button. Rebuilds on every session change.
class AppTopBar extends StatelessWidget implements PreferredSizeWidget {
  const AppTopBar({
    super.key,
    this.title,
    this.actions = const [],
    this.backPath,
  });

  /// Already localised by the caller.
  final String? title;
  final List<Widget> actions;

  /// Location of the back button. Null means no back button.
  final String? backPath;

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
        final back = backPath;
        return AppBar(
          leading: back == null ? null : TopBarBackButton(path: back),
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

/// Logo and app name (link to `/`), then a separator and the page title. Everything is inside
/// flexible regions or a [FittedBox], so the brand shrinks (logo last, then the texts with an
/// ellipsis) instead of overflowing when the actions take most of a 320 dp bar.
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
                    // The gap before the separator sits inside the flexible region: a fixed
                    // gap would not fit beside the actions at 320 dp.
                    padding: EdgeInsets.only(
                      left: AppSpacing.sm,
                      right: title == null ? 0 : AppSpacing.sm,
                    ),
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
        if (title != null) ...[
          // A 1 dp line with no fixed margins: the gap on its right is part of the title's flexible
          // region (see above), so 320 dp with a long email and a title still fits.
          ExcludeSemantics(
            child: Container(
              key: const Key('topBarSeparator'),
              width: 1,
              height: _separatorHeight,
              color: theme.dividerColor,
            ),
          ),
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
      ],
    );
  }
}
