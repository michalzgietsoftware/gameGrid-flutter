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
/// Left: the logo and the brand text (link to `/`) and nothing else, so the bar stays the same
/// while a page loads (S113). The page title is not here: `AppScaffold` sets it for the browser
/// tab and the screen reader, and the page body shows it. The back button is not here either:
/// `AppScaffold` overlays it on the content.
/// Right: [actions], then the user menu when signed in, otherwise the Sign In button and, when
/// `flags.registerAccount` is on, the Sign Up button. Rebuilds on every session change.
class AppTopBar extends StatelessWidget implements PreferredSizeWidget {
  const AppTopBar({super.key, this.actions = const []});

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
          // Never a back button here, even on a pushed route (owner rule): back is the content
          // overlay (BackOverlayButton). No leading widget and no implied leading.
          automaticallyImplyLeading: false,
          title: const _Brand(),
          actions: [
            // Page actions take at most 40 % of the bar, so the brand keeps its tap target (S51).
            for (final action in actions)
              ConstrainedBox(
                constraints: BoxConstraints(
                  maxWidth: MediaQuery.sizeOf(context).width * _actionShare,
                ),
                child: action,
              ),
            if (user != null)
              UserMenu(email: user.email)
            else if (_isCompact(context))
              _AuthMenu(showSignUp: deps.flags.registerAccount)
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

/// Below this width, or at a large text scale, the signed-out Sign In and Sign Up buttons collapse
/// into one menu button (S51): two text buttons leave the brand no room at 320 dp.
const double _compactWidth = 480;
const double _compactTextScale = 1.3;

/// Share of the bar width that the page actions may take.
const double _actionShare = 0.4;

bool _isCompact(BuildContext context) =>
    MediaQuery.sizeOf(context).width < _compactWidth ||
    MediaQuery.textScalerOf(context).scale(1) > _compactTextScale;

/// The signed-out menu of the compact top bar: one 48 dp button labelled with the account text,
/// with Sign In and (when registration is on) Sign Up as items.
class _AuthMenu extends StatelessWidget {
  const _AuthMenu({required this.showSignUp});

  final bool showSignUp;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    return PopupMenuButton<String>(
      tooltip: l10n.userMenuAccount,
      // 48 dp in total: the icon (24) and the default 8 dp padding would give 40.
      padding: const EdgeInsets.all(12),
      icon: const Icon(Icons.account_circle_outlined),
      onSelected: (path) => context.go(path),
      itemBuilder: (context) => [
        PopupMenuItem<String>(
          value: Routes.login,
          child: Text(l10n.topBarSignIn),
        ),
        if (showSignUp)
          PopupMenuItem<String>(
            value: Routes.register,
            child: Text(l10n.topBarSignUp),
          ),
      ],
    );
  }
}

/// Logo and brand text (link to `/`). The logo and the text are inside flexible regions or a
/// [FittedBox], so the brand shrinks (logo last, then the text with an ellipsis) instead of
/// overflowing when the actions take most of a 320 dp bar.
class _Brand extends StatelessWidget {
  const _Brand();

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
            // The brand link is a tap target: at least 48 dp tall (S51), content stays centred.
            child: ConstrainedBox(
              constraints: const BoxConstraints(
                minHeight: kMinInteractiveDimension,
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  // Flexible, not a plain child: at 320 dp and a large text scale the logo is the
                  // first thing that gives way; a non-flex logo overflowed the bar by a fraction.
                  Flexible(
                    child: FittedBox(
                      fit: BoxFit.scaleDown,
                      child: ExcludeSemantics(child: AppLogo()),
                    ),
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
        ),
      ],
    );
  }
}
