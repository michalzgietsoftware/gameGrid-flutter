import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../../app_dependencies.dart';
import '../../components/app_scaffold.dart';
import '../../components/page_heading.dart';
import '../../components/policy_link.dart';
import '../../controllers/register_controller.dart';
import '../../design/tokens.dart';
import '../../domain/client_origin.dart';
import '../../domain/validators/auth_validators.dart';
import '../../l10n/generated/app_localizations.dart';
import '../../router/auth_guard.dart';
import '../../router/routes.dart';
import 'auth_error_banner.dart';

/// Widest the register form gets on wide screens.
const double _formMaxWidth = 420;

/// Email, password and confirmation sign-up (S13, SCR-REGISTER).
///
/// On success the form is replaced by the "check your inbox" state. There is no automatic sign-in:
/// the user follows the link in the email, then signs in on the login page.
class RegisterPage extends StatefulWidget {
  const RegisterPage({super.key, this.redirect, this.client});

  /// The `?redirect=` value of the URL (S62): an invitation link the visitor came from. It is kept on
  /// the links to sign-in and read through `safeRedirectPath`.
  final String? redirect;

  /// The client app of the visit (`?client=`, S134). Passed to the sign-up; null for the plain flow.
  final ClientOrigin? client;

  @override
  State<RegisterPage> createState() => _RegisterPageState();
}

class _RegisterPageState extends State<RegisterPage> {
  final _email = TextEditingController();
  final _password = TextEditingController();
  final _confirm = TextEditingController();
  bool _initialised = false;
  late RegisterController _controller;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_initialised) return;
    _initialised = true;
    _controller = RegisterController(
      Dependencies.of(context).auth,
      client: widget.client,
    );
  }

  @override
  void dispose() {
    _controller.dispose();
    _email.dispose();
    _password.dispose();
    _confirm.dispose();
    super.dispose();
  }

  /// Sign-in, keeping the carried redirect. Replaces this entry, so the link does not stay in history.
  void _goToSignIn() {
    context.replace(
      Routes.withRedirect(Routes.login, safeRedirectPath(widget.redirect)),
    );
  }

  Future<void> _submit() => _controller.submit(
    email: _email.text,
    password: _password.text,
    confirm: _confirm.text,
  );

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    return AppScaffold(
      body: SingleChildScrollView(
        padding: const EdgeInsets.symmetric(vertical: AppSpacing.lg),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            PageHeading(l10n.registerTitle),
            Center(
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: _formMaxWidth),
                child: ListenableBuilder(
                  listenable: _controller,
                  builder: (context, _) => _controller.succeeded
                      ? _buildCheckInbox(l10n)
                      : _buildForm(l10n),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildForm(AppLocalizations l10n) {
    final submitting = _controller.isSubmitting;
    final banner = _bannerText(l10n);
    return Form(
      child: AutofillGroup(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (banner != null) ...[
              AuthErrorBanner(text: banner),
              const SizedBox(height: AppSpacing.md),
            ],
            TextFormField(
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
            const SizedBox(height: AppSpacing.md),
            TextFormField(
              controller: _password,
              obscureText: true,
              enableSuggestions: false,
              autocorrect: false,
              textInputAction: TextInputAction.next,
              autofillHints: const [AutofillHints.newPassword],
              decoration: InputDecoration(
                labelText: l10n.loginPassword,
                errorText: _passwordErrorText(l10n),
              ),
            ),
            const SizedBox(height: AppSpacing.md),
            TextFormField(
              controller: _confirm,
              obscureText: true,
              enableSuggestions: false,
              autocorrect: false,
              textInputAction: TextInputAction.done,
              autofillHints: const [AutofillHints.newPassword],
              onFieldSubmitted: (_) => _submit(),
              decoration: InputDecoration(
                labelText: l10n.registerConfirmPassword,
                errorText: _confirmErrorText(l10n),
              ),
            ),
            const SizedBox(height: AppSpacing.lg),
            FilledButton(
              onPressed: submitting ? null : _submit,
              child: submitting
                  ? SizedBox.square(
                      dimension: 20,
                      child: CircularProgressIndicator(
                        strokeWidth: 2,
                        semanticsLabel: l10n.commonLoading,
                      ),
                    )
                  : Text(l10n.registerSubmit),
            ),
            const SizedBox(height: AppSpacing.sm),
            TextButton(
              onPressed: _goToSignIn,
              child: Text(l10n.registerGoToSignIn),
            ),
            const SizedBox(height: AppSpacing.md),
            Text(
              l10n.registerPolicyNotice,
              style: Theme.of(context).textTheme.bodySmall,
              textAlign: TextAlign.center,
            ),
            const PolicyLink(),
          ],
        ),
      ),
    );
  }

  Widget _buildCheckInbox(AppLocalizations l10n) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(
          l10n.registerCheckInbox(_controller.submittedEmail ?? ''),
          style: Theme.of(context).textTheme.bodyLarge,
        ),
        // The invitation link was not carried through the mail: it is opened again from the invitation.
        if ((safeRedirectPath(widget.redirect) ?? '').startsWith(
          '${Routes.invitations}/',
        )) ...[
          const SizedBox(height: AppSpacing.md),
          Text(
            l10n.registerInvitationHint,
            style: Theme.of(context).textTheme.bodyMedium,
          ),
        ],
        const SizedBox(height: AppSpacing.lg),
        FilledButton(
          onPressed: _goToSignIn,
          child: Text(l10n.registerGoToSignIn),
        ),
      ],
    );
  }

  String? _bannerText(AppLocalizations l10n) => switch (_controller.banner) {
    null => null,
    RegisterBanner.emailAlreadyRegistered => l10n.registerEmailExists,
    RegisterBanner.network => l10n.errorNetwork,
    RegisterBanner.unknown => l10n.errorUnknown,
  };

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
        AuthFieldError.passwordTooShort => l10n.validationPasswordMin,
        _ => null,
      };

  String? _confirmErrorText(AppLocalizations l10n) =>
      switch (_controller.confirmError) {
        AuthFieldError.confirmRequired => l10n.commonRequired(
          l10n.registerConfirmPassword,
        ),
        AuthFieldError.passwordsMismatch => l10n.validationPasswordsMismatch,
        _ => null,
      };
}
