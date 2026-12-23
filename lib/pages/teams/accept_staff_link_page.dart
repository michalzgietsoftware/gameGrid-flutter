import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../../app_dependencies.dart';
import '../../components/app_error_message.dart';
import '../../components/app_scaffold.dart';
import '../../components/loading_view.dart';
import '../../components/page_heading.dart';
import '../../controllers/accept_staff_link_controller.dart';
import '../../controllers/session_controller.dart';
import '../../controllers/staff_link_token_store.dart';
import '../../design/tokens.dart';
import '../../domain/staff_link_url.dart';
import '../../l10n/generated/app_localizations.dart';
import '../../router/routes.dart';

/// Accepts a statistician link (S109, `/staff/claim#t=<token>`).
///
/// The token comes from the fragment, which the router passes in [fragment]. The page keeps it in
/// [store] and replaces the address with the bare path, so the token leaves the address bar. Signed out,
/// the page offers sign-in and registration; the token stays in [store] and the page reads it back after
/// the redirect. Signed in, the page previews the team of the token (it claims nothing) and shows the
/// declaration with that team's name; the invitee ticks it and accepts. Signed in without a token (the page
/// was reloaded, or came back from e-mail confirmation), the page asks to open the invitation link again.
class AcceptStaffLinkPage extends StatefulWidget {
  const AcceptStaffLinkPage({
    super.key,
    required this.store,
    this.fragment = '',
  });

  /// Keeps the token between the link and the sign-in redirect (see [StaffLinkTokenStore]).
  final StaffLinkTokenStore store;

  /// The URL fragment of the link (`t=<token>`), or empty on a return from sign-in.
  final String fragment;

  @override
  State<AcceptStaffLinkPage> createState() => _AcceptStaffLinkPageState();
}

class _AcceptStaffLinkPageState extends State<AcceptStaffLinkPage> {
  bool _initialised = false;
  AcceptStaffLinkController? _controller;
  bool _declared = false;
  bool _needsDeclaration = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_initialised) return;
    _initialised = true;
    final fromLink = staffClaimTokenFromFragment(widget.fragment);
    if (fromLink != null) {
      widget.store.remember(fromLink);
      // Only the router can replace the location; a bare page (tests) keeps its address.
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted && GoRouter.maybeOf(context) != null) {
          context.replace(Routes.staffClaim);
        }
      });
    }
  }

  @override
  void dispose() {
    _controller?.dispose();
    super.dispose();
  }

  /// The controller for the stored token, created once the invitee is signed in. Its preview starts after
  /// the first frame, so no call runs during build.
  AcceptStaffLinkController? _controllerFor(AppDependencies deps) {
    final existing = _controller;
    if (existing != null) return existing;
    final token = widget.store.token;
    final roster = deps.teamRoster;
    if (token == null || roster == null) return null;
    final created = AcceptStaffLinkController(token, roster)
      ..addListener(_onChanged);
    _controller = created;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) created.peek();
    });
    return created;
  }

  void _onChanged() {
    final controller = _controller;
    if (controller == null || !mounted) return;
    if (controller.tokenSpent) widget.store.clear();
    setState(() {});
  }

  Future<void> _accept() async {
    final controller = _controller;
    if (controller == null) return;
    if (!_declared) {
      setState(() => _needsDeclaration = true);
      return;
    }
    setState(() => _needsDeclaration = false);
    await controller.accept(declarationAccepted: true);
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final deps = Dependencies.of(context);
    return AppScaffold(
      body: SingleChildScrollView(
        padding: const EdgeInsets.symmetric(vertical: AppSpacing.lg),
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: _contentMaxWidth),
            child: Padding(
              padding: const EdgeInsets.all(AppSpacing.md),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  PageHeading(l10n.staffLinkTitle),
                  const SizedBox(height: AppSpacing.md),
                  ListenableBuilder(
                    listenable: deps.session,
                    builder: (context, _) => _body(context, deps),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _body(BuildContext context, AppDependencies deps) {
    final l10n = AppLocalizations.of(context);
    final status = deps.session.status;
    if (status == SessionStatus.unknown) return const LoadingView();
    if (status == SessionStatus.signedOut) {
      if (widget.store.token == null) {
        return _Message(text: l10n.staffLinkInvalid);
      }
      return _SignInPrompt(
        onSignIn: () =>
            context.go(Routes.withRedirect(Routes.login, Routes.staffClaim)),
        onRegister: () =>
            context.go(Routes.withRedirect(Routes.register, Routes.staffClaim)),
      );
    }
    // An existing controller wins: an accepted link clears the store but still shows its result.
    final controller = _controller ?? _controllerFor(deps);
    if (controller == null) {
      return _Message(
        text: widget.store.token == null
            ? l10n.staffLinkOpenAgain
            : l10n.staffLinkInvalid,
      );
    }
    final teamName = controller.teamName;
    if (teamName != null) {
      return _Done(
        message: l10n.staffLinkAccepted(teamName),
        onPressed: () => context.go(Routes.dashboard),
        buttonLabel: l10n.invitationGoToDashboard,
      );
    }
    final team = controller.team;
    if (team == null) {
      // The preview is running, or it refused the token (the error text then).
      final error = controller.error;
      if (error != null) {
        return _Message(text: appErrorMessage(context, error));
      }
      return const LoadingView();
    }
    return _form(context, controller, team);
  }

  Widget _form(
    BuildContext context,
    AcceptStaffLinkController controller,
    String team,
  ) {
    final l10n = AppLocalizations.of(context);
    final busy = controller.accepting;
    final error = controller.error;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        CheckboxListTile(
          value: _declared,
          contentPadding: EdgeInsets.zero,
          controlAffinity: ListTileControlAffinity.leading,
          title: Text(l10n.staffLinkDeclaration(team)),
          onChanged: busy
              ? null
              : (value) => setState(() {
                  _declared = value ?? false;
                  _needsDeclaration = false;
                }),
        ),
        if (_needsDeclaration)
          Text(
            l10n.staffLinkDeclarationRequired,
            style: TextStyle(color: AppColors.stateWarning(context)),
          ),
        if (error != null)
          Padding(
            padding: const EdgeInsets.only(top: AppSpacing.sm),
            child: Text(
              appErrorMessage(context, error),
              style: TextStyle(color: AppColors.stateWarning(context)),
            ),
          ),
        const SizedBox(height: AppSpacing.md),
        FilledButton(
          onPressed: busy || controller.tokenSpent ? null : _accept,
          child: busy
              ? const SizedBox(
                  height: _spinnerSize,
                  width: _spinnerSize,
                  child: CircularProgressIndicator(strokeWidth: 2),
                )
              : Text(l10n.staffLinkAcceptButton),
        ),
      ],
    );
  }
}

/// Widest the page gets on wide screens.
const double _contentMaxWidth = 480;

/// Spinner size inside the accept button.
const double _spinnerSize = 20;

class _Message extends StatelessWidget {
  const _Message({required this.text});

  final String text;

  @override
  Widget build(BuildContext context) {
    return Text(
      text,
      textAlign: TextAlign.center,
      style: Theme.of(context).textTheme.bodyLarge,
    );
  }
}

class _SignInPrompt extends StatelessWidget {
  const _SignInPrompt({required this.onSignIn, required this.onRegister});

  final VoidCallback onSignIn;
  final VoidCallback onRegister;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(
          l10n.staffLinkSignInPrompt,
          textAlign: TextAlign.center,
          style: Theme.of(context).textTheme.bodyLarge,
        ),
        const SizedBox(height: AppSpacing.lg),
        FilledButton(onPressed: onSignIn, child: Text(l10n.staffLinkSignIn)),
        const SizedBox(height: AppSpacing.sm),
        OutlinedButton(
          onPressed: onRegister,
          child: Text(l10n.staffLinkRegister),
        ),
      ],
    );
  }
}

class _Done extends StatelessWidget {
  const _Done({
    required this.message,
    required this.buttonLabel,
    required this.onPressed,
  });

  final String message;
  final String buttonLabel;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(
          message,
          textAlign: TextAlign.center,
          style: Theme.of(context).textTheme.bodyLarge,
        ),
        const SizedBox(height: AppSpacing.lg),
        FilledButton(onPressed: onPressed, child: Text(buttonLabel)),
      ],
    );
  }
}
