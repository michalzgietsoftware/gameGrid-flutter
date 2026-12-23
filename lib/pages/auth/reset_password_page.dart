import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../../app_dependencies.dart';
import '../../components/app_scaffold.dart';
import '../../components/page_heading.dart';
import '../../controllers/reset_password_controller.dart';
import '../../design/tokens.dart';
import '../../domain/client_origin.dart';
import '../../domain/validators/auth_validators.dart';
import '../../l10n/generated/app_localizations.dart';
import '../../router/routes.dart';
import 'auth_error_banner.dart';

/// Widest the reset form gets on wide screens.
const double _formMaxWidth = 420;

/// Reset password request (S14, SCR-RESET).
///
/// The message after a request is the same for known and unknown emails. On success the form is
/// replaced by that message and a back-to-sign-in button. The recovery link itself is handled by
/// the callback route (S15).
class ResetPasswordPage extends StatefulWidget {
  const ResetPasswordPage({super.key, this.client});

  /// The client app of the visit (`?client=`, S134). Carried on the reset link; null for the plain flow.
  final ClientOrigin? client;

  @override
  State<ResetPasswordPage> createState() => _ResetPasswordPageState();
}

class _ResetPasswordPageState extends State<ResetPasswordPage> {
  final _email = TextEditingController();
  bool _initialised = false;
  late ResetPasswordController _controller;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_initialised) return;
    _initialised = true;
    _controller = ResetPasswordController(
      Dependencies.of(context).auth,
      client: widget.client,
    );
  }

  @override
  void dispose() {
    _controller.dispose();
    _email.dispose();
    super.dispose();
  }

  Future<void> _submit() => _controller.submit(_email.text);

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    return AppScaffold(
      body: SingleChildScrollView(
        padding: const EdgeInsets.symmetric(vertical: AppSpacing.lg),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            PageHeading(l10n.resetTitle),
            Center(
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: _formMaxWidth),
                child: ListenableBuilder(
                  listenable: _controller,
                  builder: (context, _) =>
                      _controller.sent ? _buildSent(l10n) : _buildForm(l10n),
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
              textInputAction: TextInputAction.done,
              autocorrect: false,
              autofillHints: const [AutofillHints.email],
              onFieldSubmitted: (_) => _submit(),
              decoration: InputDecoration(
                labelText: l10n.loginEmail,
                errorText: _emailErrorText(l10n),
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
                  : Text(l10n.resetSubmit),
            ),
            const SizedBox(height: AppSpacing.sm),
            TextButton(
              onPressed: () => context.go(Routes.login),
              child: Text(l10n.resetBackToSignIn),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildSent(AppLocalizations l10n) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(l10n.resetSent, style: Theme.of(context).textTheme.bodyLarge),
        const SizedBox(height: AppSpacing.lg),
        FilledButton(
          onPressed: () => context.go(Routes.login),
          child: Text(l10n.resetBackToSignIn),
        ),
      ],
    );
  }

  String? _bannerText(AppLocalizations l10n) => switch (_controller.banner) {
    null => null,
    ResetBanner.network => l10n.errorNetwork,
    ResetBanner.unknown => l10n.errorUnknown,
  };

  String? _emailErrorText(AppLocalizations l10n) =>
      switch (_controller.emailError) {
        AuthFieldError.emailRequired => l10n.commonRequired(l10n.loginEmail),
        AuthFieldError.emailInvalid => l10n.validationEmailInvalid,
        _ => null,
      };
}
