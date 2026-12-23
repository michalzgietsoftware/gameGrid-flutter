import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../../app_dependencies.dart';
import '../../components/app_scaffold.dart';
import '../../components/page_heading.dart';
import '../../controllers/delete_account_controller.dart';
import '../../design/tokens.dart';
import '../../domain/app_error.dart';
import '../../domain/client_origin.dart';
import '../../l10n/generated/app_localizations.dart';
import '../../router/routes.dart';
import '../auth/auth_error_banner.dart';

/// Account deletion page (S134, `/account/delete`, signed in): the explanation, the current password
/// and a checkbox. State and submit are in [DeleteAccountController]; this widget forwards the values
/// and shows the outcome.
///
/// On success the page goes to the landing page with `?deleted=1` (and `client` when it was given),
/// which shows the deletion message. The controller signs out locally after that navigation.
class DeleteAccountPage extends StatefulWidget {
  const DeleteAccountPage({super.key, this.client});

  /// The client app that sent the user here (`?client=`), or null.
  final ClientOrigin? client;

  @override
  State<DeleteAccountPage> createState() => _DeleteAccountPageState();
}

class _DeleteAccountPageState extends State<DeleteAccountPage> {
  bool _initialised = false;
  late DeleteAccountController _controller;
  final _password = TextEditingController();

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_initialised) return;
    _initialised = true;
    _controller = DeleteAccountController(
      Dependencies.of(context).auth,
      client: widget.client,
    )..addListener(_onChanged);
  }

  @override
  void dispose() {
    _controller.removeListener(_onChanged);
    _controller.dispose();
    _password.dispose();
    super.dispose();
  }

  /// Leaves the page once the account is gone.
  void _onChanged() {
    if (_controller.state != DeleteAccountState.deleted) return;
    context.go(Routes.landingDeleted(_controller.client));
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    return AppScaffold(
      title: l10n.deleteAccountTitle,
      body: ListenableBuilder(
        listenable: _controller,
        builder: (context, _) => SingleChildScrollView(
          padding: const EdgeInsets.all(AppSpacing.md),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              PageHeading(l10n.deleteAccountTitle),
              Text(
                l10n.deleteAccountExplanation,
                style: Theme.of(context).textTheme.bodyMedium,
              ),
              const SizedBox(height: AppSpacing.lg),
              if (_bannerText(l10n) case final banner?) ...[
                AuthErrorBanner(text: banner),
                const SizedBox(height: AppSpacing.md),
              ],
              TextField(
                controller: _password,
                obscureText: true,
                enableSuggestions: false,
                autocorrect: false,
                textInputAction: TextInputAction.done,
                onChanged: _controller.setPassword,
                decoration: InputDecoration(
                  labelText: l10n.deleteAccountPasswordLabel,
                  errorText:
                      _controller.state == DeleteAccountState.wrongPassword
                      ? l10n.deleteAccountWrongPassword
                      : null,
                ),
              ),
              const SizedBox(height: AppSpacing.md),
              CheckboxListTile(
                value: _controller.confirmed,
                onChanged: _controller.isBusy
                    ? null
                    : (value) => _controller.setConfirmed(value ?? false),
                title: Text(l10n.deleteAccountConfirmCheckbox),
                controlAffinity: ListTileControlAffinity.leading,
                contentPadding: EdgeInsets.zero,
              ),
              const SizedBox(height: AppSpacing.lg),
              FilledButton(
                onPressed: _controller.canSubmit ? _controller.submit : null,
                child: _controller.isBusy
                    ? SizedBox.square(
                        dimension: 20,
                        child: CircularProgressIndicator(
                          strokeWidth: 2,
                          semanticsLabel: l10n.commonLoading,
                        ),
                      )
                    : Text(l10n.deleteAccountSubmit),
              ),
            ],
          ),
        ),
      ),
    );
  }

  /// The banner text for the outcomes that have no field: rate limit and failures. Null otherwise.
  String? _bannerText(AppLocalizations l10n) {
    final controller = _controller;
    if (controller.state == DeleteAccountState.rateLimited) {
      return l10n.deleteAccountRateLimited;
    }
    if (controller.state == DeleteAccountState.failed) {
      return controller.failure is Network
          ? l10n.errorNetwork
          : l10n.errorUnknown;
    }
    return null;
  }
}
