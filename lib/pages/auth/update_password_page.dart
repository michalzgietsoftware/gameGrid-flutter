import 'dart:async';

import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../../app_dependencies.dart';
import '../../components/app_scaffold.dart';
import '../../components/page_heading.dart';
import '../../controllers/update_password_controller.dart';
import '../../design/tokens.dart';
import '../../domain/client_origin.dart';
import '../../domain/validators/auth_validators.dart';
import '../../l10n/generated/app_localizations.dart';
import '../../router/routes.dart';
import 'auth_error_banner.dart';
import 'return_to_client_view.dart';

/// Widest the update password form gets on wide screens.
const double _formMaxWidth = 420;

/// How long the success text stays before the user goes to the dashboard.
const Duration _doneDelay = Duration(seconds: 3);

/// Set a new password from the recovery session (S15, SCR-UPDATE-PW).
///
/// The user stays signed in after the change (legacy "reset" flow). On success the page shows the
/// confirmation and moves to the dashboard. With a client origin (S134) it shows the return message
/// instead and stays put. With no valid recovery session the form is replaced by
/// the expired-link text and a link to the reset password request (S14).
class UpdatePasswordPage extends StatefulWidget {
  const UpdatePasswordPage({super.key, this.client});

  /// The client app of the recovery link (`?client=`, S134). Null for the plain flow.
  final ClientOrigin? client;

  @override
  State<UpdatePasswordPage> createState() => _UpdatePasswordPageState();
}

class _UpdatePasswordPageState extends State<UpdatePasswordPage> {
  final _password = TextEditingController();
  final _confirm = TextEditingController();
  bool _initialised = false;
  bool _navigated = false;
  Timer? _doneTimer;
  late UpdatePasswordController _controller;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_initialised) return;
    _initialised = true;
    final deps = Dependencies.of(context);
    _controller = UpdatePasswordController(
      deps.auth,
      deps.session,
      client: widget.client,
    );
    _controller.addListener(_onChanged);
  }

  @override
  void dispose() {
    _doneTimer?.cancel();
    _controller.removeListener(_onChanged);
    _controller.dispose();
    _password.dispose();
    _confirm.dispose();
    super.dispose();
  }

  /// Starts the timer to the dashboard once, after success. A client-origin flow stays on the page.
  void _onChanged() {
    if (!_controller.succeeded || _controller.returnToClient) return;
    if (_navigated || _doneTimer != null) return;
    _doneTimer = Timer(_doneDelay, _goToDashboard);
  }

  void _goToDashboard() {
    if (_navigated || !mounted) return;
    _navigated = true;
    context.go(Routes.dashboard);
  }

  Future<void> _submit() =>
      _controller.submit(password: _password.text, confirm: _confirm.text);

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    return AppScaffold(
      body: SingleChildScrollView(
        padding: const EdgeInsets.symmetric(vertical: AppSpacing.lg),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            PageHeading(l10n.updatePasswordTitle),
            Center(
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: _formMaxWidth),
                child: ListenableBuilder(
                  listenable: _controller,
                  builder: (context, _) => _buildBody(l10n),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildBody(AppLocalizations l10n) {
    if (_controller.succeeded) {
      final done = Text(
        l10n.updatePasswordDone,
        style: Theme.of(context).textTheme.bodyLarge,
      );
      final client = _controller.client;
      if (!_controller.returnToClient || client == null) return done;
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          done,
          const SizedBox(height: AppSpacing.lg),
          ReturnToClientView(client: client),
        ],
      );
    }
    if (_controller.linkExpired) return _buildExpired(l10n);
    return _buildForm(l10n);
  }

  Widget _buildExpired(AppLocalizations l10n) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        AuthErrorBanner(text: l10n.updatePasswordExpired),
        const SizedBox(height: AppSpacing.md),
        TextButton(
          onPressed: () => context.go(Routes.resetPassword),
          child: Text(l10n.resetSubmit),
        ),
      ],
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
              controller: _password,
              obscureText: true,
              enableSuggestions: false,
              autocorrect: false,
              textInputAction: TextInputAction.next,
              autofillHints: const [AutofillHints.newPassword],
              decoration: InputDecoration(
                labelText: l10n.updatePasswordNew,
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
                  : Text(l10n.updatePasswordSubmit),
            ),
          ],
        ),
      ),
    );
  }

  String? _bannerText(AppLocalizations l10n) => switch (_controller.banner) {
    null => null,
    UpdatePasswordBanner.network => l10n.errorNetwork,
    UpdatePasswordBanner.unknown => l10n.errorUnknown,
  };

  String? _passwordErrorText(AppLocalizations l10n) =>
      switch (_controller.passwordError) {
        AuthFieldError.passwordRequired => l10n.commonRequired(
          l10n.updatePasswordNew,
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
