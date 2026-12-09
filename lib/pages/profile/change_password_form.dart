import 'package:flutter/material.dart';

import '../../components/snackbar_service.dart';
import '../../components/test_id.dart';
import '../../controllers/change_password_controller.dart';
import '../../design/tokens.dart';
import '../../domain/validators/auth_validators.dart';
import '../../l10n/generated/app_localizations.dart';
import '../auth/auth_error_banner.dart';

/// Change password form on the profile page (S16). State and submit are in
/// [ChangePasswordController]; this widget forwards the field values and shows the errors.
///
/// A wrong current password clears that field. On success the form is cleared and a snackbar
/// confirms the change. The service signs the user out, so the auth guard moves the app to the
/// login page; the snackbar's messenger is captured before the submit, so it still shows there.
class ChangePasswordForm extends StatefulWidget {
  const ChangePasswordForm({super.key, required this.controller});

  final ChangePasswordController controller;

  @override
  State<ChangePasswordForm> createState() => _ChangePasswordFormState();
}

class _ChangePasswordFormState extends State<ChangePasswordForm> {
  final _current = TextEditingController();
  final _password = TextEditingController();
  final _confirm = TextEditingController();
  late int _seenWrongCount;

  @override
  void initState() {
    super.initState();
    _seenWrongCount = widget.controller.currentWrongCount;
    widget.controller.addListener(_onControllerChanged);
  }

  @override
  void didUpdateWidget(ChangePasswordForm oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.controller != widget.controller) {
      oldWidget.controller.removeListener(_onControllerChanged);
      _seenWrongCount = widget.controller.currentWrongCount;
      widget.controller.addListener(_onControllerChanged);
    }
  }

  @override
  void dispose() {
    widget.controller.removeListener(_onControllerChanged);
    _current.dispose();
    _password.dispose();
    _confirm.dispose();
    super.dispose();
  }

  /// Clears the current password after each wrong-password result, and all fields after success.
  void _onControllerChanged() {
    final controller = widget.controller;
    if (controller.currentWrongCount != _seenWrongCount) {
      _seenWrongCount = controller.currentWrongCount;
      _current.clear();
    }
    if (controller.succeeded) {
      _current.clear();
      _password.clear();
      _confirm.clear();
    }
  }

  Future<void> _submit() async {
    final controller = widget.controller;
    if (controller.isSubmitting || controller.succeeded) return;
    final messenger = ScaffoldMessenger.of(context);
    final message = AppLocalizations.of(context).profilePasswordChanged;
    await controller.submit(
      oldPassword: _current.text,
      newPassword: _password.text,
      confirm: _confirm.text,
    );
    if (controller.succeeded) {
      const SnackbarService().showSuccessOn(messenger, message);
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    return ListenableBuilder(
      listenable: widget.controller,
      builder: (context, _) => _buildForm(context, l10n),
    );
  }

  Widget _buildForm(BuildContext context, AppLocalizations l10n) {
    final controller = widget.controller;
    final submitting = controller.isSubmitting;
    final banner = _bannerText(l10n);
    return Form(
      child: AutofillGroup(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              l10n.profileChangePassword,
              style: Theme.of(context).textTheme.titleMedium,
            ),
            const SizedBox(height: AppSpacing.sm),
            Text(
              l10n.profilePasswordChangedLogout,
              style: Theme.of(context).textTheme.bodyMedium,
            ),
            const SizedBox(height: AppSpacing.md),
            if (banner != null) ...[
              AuthErrorBanner(text: banner),
              const SizedBox(height: AppSpacing.md),
            ],
            TestId(
              'change-password-current',
              child: TextFormField(
                controller: _current,
                obscureText: true,
                enableSuggestions: false,
                autocorrect: false,
                textInputAction: TextInputAction.next,
                autofillHints: const [AutofillHints.password],
                decoration: InputDecoration(
                  labelText: l10n.profileCurrentPassword,
                  errorText: _currentErrorText(l10n),
                ),
              ),
            ),
            const SizedBox(height: AppSpacing.md),
            TestId(
              'change-password-new',
              child: TextFormField(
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
            ),
            const SizedBox(height: AppSpacing.md),
            TestId(
              'change-password-confirm',
              child: TextFormField(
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
            ),
            const SizedBox(height: AppSpacing.lg),
            TestId(
              'change-password-submit',
              child: FilledButton(
                onPressed: submitting || controller.succeeded ? null : _submit,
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
            ),
          ],
        ),
      ),
    );
  }

  String? _bannerText(AppLocalizations l10n) =>
      switch (widget.controller.banner) {
        null => null,
        ChangePasswordBanner.network => l10n.errorNetwork,
        ChangePasswordBanner.unknown => l10n.errorUnknown,
      };

  String? _currentErrorText(AppLocalizations l10n) {
    final controller = widget.controller;
    if (controller.currentWrong) return l10n.profileCurrentPasswordWrong;
    return switch (controller.currentError) {
      AuthFieldError.currentPasswordRequired => l10n.commonRequired(
        l10n.profileCurrentPassword,
      ),
      _ => null,
    };
  }

  String? _passwordErrorText(AppLocalizations l10n) =>
      switch (widget.controller.passwordError) {
        AuthFieldError.passwordRequired => l10n.commonRequired(
          l10n.updatePasswordNew,
        ),
        AuthFieldError.passwordTooShort => l10n.validationPasswordMin,
        _ => null,
      };

  String? _confirmErrorText(AppLocalizations l10n) =>
      switch (widget.controller.confirmError) {
        AuthFieldError.confirmRequired => l10n.commonRequired(
          l10n.registerConfirmPassword,
        ),
        AuthFieldError.passwordsMismatch => l10n.validationPasswordsMismatch,
        _ => null,
      };
}
