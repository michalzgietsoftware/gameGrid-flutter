import 'dart:async';

import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../../app_dependencies.dart';
import '../../components/app_scaffold.dart';
import '../../components/page_heading.dart';
import '../../components/test_id.dart';
import '../../controllers/login_controller.dart';
import '../../controllers/session_controller.dart';
import '../../design/tokens.dart';
import '../../domain/validators/auth_validators.dart';
import '../../l10n/generated/app_localizations.dart';
import '../../router/auth_guard.dart';
import '../../router/routes.dart';
import 'auth_error_banner.dart';

/// Widest the login form gets on wide screens.
const double _formMaxWidth = 420;

/// How long to wait for the session event after a successful sign-in before navigating anyway.
const Duration _sessionWait = Duration(seconds: 3);

/// Email and password sign-in (S12, SCR-LOGIN).
///
/// [redirect] is the `?redirect=` value and [error] the `?error=` value of the URL. The redirect is
/// used only after `safeRedirectPath` accepts it; otherwise the user lands on the dashboard.
class LoginPage extends StatefulWidget {
  const LoginPage({super.key, this.redirect, this.error});

  final String? redirect;
  final String? error;

  @override
  State<LoginPage> createState() => _LoginPageState();
}

class _LoginPageState extends State<LoginPage> {
  final _email = TextEditingController();
  final _password = TextEditingController();
  bool _initialised = false;
  late SessionController _session;
  late LoginController _controller;
  bool _awaitingSession = false;
  bool _navigated = false;
  Timer? _fallback;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_initialised) return;
    _initialised = true;
    final deps = Dependencies.of(context);
    _session = deps.session;
    _controller = LoginController(deps.auth, externalError: widget.error);
  }

  @override
  void didUpdateWidget(LoginPage oldWidget) {
    super.didUpdateWidget(oldWidget);
    // The route stays mounted when only the query changes: a new `?error=` needs a new controller.
    if (oldWidget.error != widget.error) {
      final auth = Dependencies.of(context).auth;
      _controller.dispose();
      _controller = LoginController(auth, externalError: widget.error);
    }
  }

  @override
  void dispose() {
    _session.removeListener(_onSignedIn);
    _fallback?.cancel();
    _controller.dispose();
    _email.dispose();
    _password.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (_awaitingSession) return;
    final signedIn = await _controller.submit(_email.text, _password.text);
    if (!signedIn || !mounted) return;
    // The guard reads the session, so navigate only once the session reports signed in.
    if (_session.status == SessionStatus.signedIn) {
      _goAfterLogin();
    } else {
      _awaitSession();
    }
  }

  /// Waits for the signedIn event. Re-subscribing first keeps a single listener per wait.
  void _awaitSession() {
    setState(() => _awaitingSession = true);
    _session.removeListener(_onSignedIn);
    _session.addListener(_onSignedIn);
    _fallback?.cancel();
    _fallback = Timer(_sessionWait, _goAfterLogin);
  }

  void _onSignedIn() {
    if (_session.status == SessionStatus.signedIn) _goAfterLogin();
  }

  /// Navigates at most once, whichever of the session event or the fallback comes first.
  void _goAfterLogin() {
    if (_navigated || !mounted) return;
    _navigated = true;
    _session.removeListener(_onSignedIn);
    _fallback?.cancel();
    // Replaces the login entry: a carried invitation link must not stay in the history (S62).
    context.replace(safeRedirectPath(widget.redirect) ?? Routes.dashboard);
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    return AppScaffold(
      body: SingleChildScrollView(
        padding: const EdgeInsets.symmetric(vertical: AppSpacing.lg),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            PageHeading(l10n.loginTitle),
            Center(
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: _formMaxWidth),
                child: ListenableBuilder(
                  // The session also changes the banner: an expired session shows its reason (S52).
                  listenable: Listenable.merge([_controller, _session]),
                  builder: (context, _) => _buildForm(context, l10n),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildForm(BuildContext context, AppLocalizations l10n) {
    final submitting = _controller.isSubmitting || _awaitingSession;
    final bannerText = _bannerText(l10n);
    return Form(
      child: AutofillGroup(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (bannerText != null) ...[
              AuthErrorBanner(text: bannerText),
              const SizedBox(height: AppSpacing.md),
            ],
            TestId(
              'login-email',
              child: TextFormField(
                controller: _email,
                keyboardType: TextInputType.emailAddress,
                textInputAction: TextInputAction.next,
                autocorrect: false,
                autofillHints: const [AutofillHints.email],
                decoration: InputDecoration(
                  labelText: l10n.loginEmail,
                  errorText: _emailErrorText(l10n),
                ),
              ),
            ),
            const SizedBox(height: AppSpacing.md),
            TestId(
              'login-password',
              child: TextFormField(
                controller: _password,
                obscureText: true,
                enableSuggestions: false,
                autocorrect: false,
                textInputAction: TextInputAction.done,
                autofillHints: const [AutofillHints.password],
                onFieldSubmitted: (_) => _submit(),
                decoration: InputDecoration(
                  labelText: l10n.loginPassword,
                  errorText: _passwordErrorText(l10n),
                ),
              ),
            ),
            const SizedBox(height: AppSpacing.lg),
            TestId(
              'login-submit',
              child: FilledButton(
                onPressed: submitting ? null : _submit,
                child: submitting
                    ? SizedBox.square(
                        dimension: 20,
                        child: CircularProgressIndicator(
                          strokeWidth: 2,
                          semanticsLabel: l10n.commonLoading,
                        ),
                      )
                    : Text(l10n.loginSubmit),
              ),
            ),
            const SizedBox(height: AppSpacing.sm),
            TextButton(
              onPressed: () => context.go(Routes.resetPassword),
              child: Text(l10n.loginForgotPassword),
            ),
            TextButton(
              onPressed: () => context.go(
                Routes.withRedirect(
                  Routes.register,
                  safeRedirectPath(widget.redirect),
                ),
              ),
              child: Text(l10n.loginNoAccount),
            ),
          ],
        ),
      ),
    );
  }

  /// The `?error=` text wins over the controller banner until the next submit clears it.
  String? _bannerText(AppLocalizations l10n) {
    final external = _controller.externalError;
    if (external != null) return external;
    return switch (_controller.banner) {
      null => _session.sessionExpired ? l10n.errorUnauthenticated : null,
      LoginBanner.invalidCredentials => l10n.loginInvalidCredentials,
      LoginBanner.network => l10n.errorNetwork,
      LoginBanner.unknown => l10n.errorUnknown,
    };
  }

  String? _emailErrorText(AppLocalizations l10n) =>
      switch (_controller.emailError) {
        AuthFieldError.emailRequired => l10n.commonRequired(l10n.loginEmail),
        AuthFieldError.emailInvalid => l10n.validationEmailInvalid,
        _ => null,
      };

  String? _passwordErrorText(AppLocalizations l10n) =>
      switch (_controller.passwordError) {
        AuthFieldError.passwordRequired => l10n.commonRequired(
          l10n.loginPassword,
        ),
        _ => null,
      };
}
