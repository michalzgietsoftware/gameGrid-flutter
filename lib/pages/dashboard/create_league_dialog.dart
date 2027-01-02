import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../../app_dependencies.dart';
import '../../components/app_error_message.dart';
import '../../components/breakpoints.dart';
import '../../components/test_id.dart';
import '../../controllers/account_roles_controller.dart';
import '../../controllers/create_league_controller.dart';
import '../../design/tokens.dart';
import '../../domain/validators/league_validators.dart';
import '../../l10n/generated/app_localizations.dart';
import '../../models/league.dart';
import '../../services/league_service.dart';
import '../auth/auth_error_banner.dart';

/// Widest the create league dialog gets on wide screens.
const double _dialogMaxWidth = 480;

/// Opens the create league form (S20): a dialog on wide screens, a bottom sheet on narrow ones.
///
/// Completes with the created league, or null when the form was closed without creating one.
/// [now] is the clock for the default start date and the past-day checks (tests pass a fixed one).
Future<League?> showCreateLeague(
  BuildContext context, {
  DateTime Function()? now,
}) async {
  final deps = Dependencies.of(context);
  final leagues = deps.leagues;
  final accountRoles = deps.accountRoles;
  final clock = now ?? DateTime.now;
  // Set as soon as the server creates the league, so the result is kept even when the route is
  // closed before the save completes (see `_CreateLeagueFormState._submit`).
  League? created;
  void onCreated(League league) => created = league;
  final closed = isWide(context)
      ? await showDialog<League>(
          context: context,
          builder: (_) => Dialog(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: _dialogMaxWidth),
              child: SingleChildScrollView(
                padding: const EdgeInsets.all(AppSpacing.lg),
                child: _CreateLeagueForm(
                  leagues: leagues,
                  accountRoles: accountRoles,
                  clock: clock,
                  onCreated: onCreated,
                ),
              ),
            ),
          ),
        )
      // Not dismissible by drag or barrier tap: the save must not be left behind. Cancel and the
      // back button (blocked while saving) close the sheet.
      : await showModalBottomSheet<League>(
          context: context,
          isScrollControlled: true,
          useSafeArea: true,
          showDragHandle: true,
          enableDrag: false,
          isDismissible: false,
          builder: (sheetContext) => Padding(
            // Keeps the focused field above the on-screen keyboard.
            padding: EdgeInsets.only(
              bottom: MediaQuery.viewInsetsOf(sheetContext).bottom,
            ),
            child: SingleChildScrollView(
              padding: const EdgeInsets.fromLTRB(
                AppSpacing.lg,
                0,
                AppSpacing.lg,
                AppSpacing.lg,
              ),
              child: _CreateLeagueForm(
                leagues: leagues,
                accountRoles: accountRoles,
                clock: clock,
                onCreated: onCreated,
              ),
            ),
          ),
        );
  return created ?? closed;
}

/// The form itself. It owns its [CreateLeagueController] and text fields, so closing the dialog
/// or sheet disposes them and the next opening starts empty.
class _CreateLeagueForm extends StatefulWidget {
  const _CreateLeagueForm({
    required this.leagues,
    required this.accountRoles,
    required this.clock,
    required this.onCreated,
  });

  final LeagueService leagues;

  /// The account roles, read again after a refusal for a missing role (S138).
  final AccountRolesController accountRoles;
  final DateTime Function() clock;

  /// Called with the league as soon as it exists, before the form is closed.
  final void Function(League league) onCreated;

  @override
  State<_CreateLeagueForm> createState() => _CreateLeagueFormState();
}

class _CreateLeagueFormState extends State<_CreateLeagueForm> {
  final _name = TextEditingController();
  final _season = TextEditingController();
  late final CreateLeagueController _controller = CreateLeagueController(
    widget.leagues,
    widget.clock,
    accountRoles: widget.accountRoles,
  );

  @override
  void dispose() {
    _controller.dispose();
    _name.dispose();
    _season.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    final league = await _controller.submit(
      name: _name.text,
      season: _season.text,
    );
    if (league == null) return;
    widget.onCreated(league);
    if (!mounted) return;
    Navigator.of(context).pop(league);
  }

  Future<void> _pickDate() async {
    final today = _dayOf(widget.clock());
    final current = _controller.startDate;
    final picked = await showDatePicker(
      context: context,
      // The picker asserts initialDate >= firstDate; the chosen day may be stale after midnight.
      initialDate: current.isBefore(today) ? today : current,
      firstDate: today,
      lastDate: DateTime(today.year + 10, 12, 31),
    );
    if (picked == null || !mounted) return;
    _controller.setStartDate(picked);
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final theme = Theme.of(context);
    // PopScope sits inside the builder so `canPop` follows `isSubmitting` on every notification.
    // It covers the back button and the dialog barrier (both go through maybePop). A save in
    // flight keeps the form open; the button and Cancel are disabled too.
    return ListenableBuilder(
      listenable: _controller,
      builder: (context, _) => PopScope(
        canPop: !_controller.isSubmitting,
        child: _buildForm(context, l10n, theme),
      ),
    );
  }

  Widget _buildForm(
    BuildContext context,
    AppLocalizations l10n,
    ThemeData theme,
  ) {
    final controller = _controller;
    final errors = controller.fieldErrors;
    final saving = controller.isSubmitting;
    final banner = controller.bannerError;
    final locale = Localizations.localeOf(context).toLanguageTag();
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(l10n.createLeagueTitle, style: theme.textTheme.titleLarge),
        const SizedBox(height: AppSpacing.xs),
        Text(l10n.createLeagueDescription, style: theme.textTheme.bodyMedium),
        const SizedBox(height: AppSpacing.md),
        if (banner != null) ...[
          AuthErrorBanner(text: appErrorMessage(context, banner)),
          const SizedBox(height: AppSpacing.md),
        ],
        TestId(
          'create-league-name',
          child: TextFormField(
            controller: _name,
            enabled: !saving,
            textInputAction: TextInputAction.next,
            onChanged: (_) => _controller.nameChanged(),
            decoration: InputDecoration(
              labelText: l10n.createLeagueName,
              errorText: _fieldError(l10n, errors.name, l10n.createLeagueName),
            ),
          ),
        ),
        const SizedBox(height: AppSpacing.md),
        TestId(
          'create-league-season',
          child: TextFormField(
            controller: _season,
            enabled: !saving,
            textInputAction: TextInputAction.done,
            onChanged: (_) => _controller.seasonChanged(),
            onFieldSubmitted: (_) => _submit(),
            decoration: InputDecoration(
              labelText: l10n.createLeagueSeason,
              errorText: _fieldError(
                l10n,
                errors.seasonName,
                l10n.createLeagueSeason,
              ),
            ),
          ),
        ),
        const SizedBox(height: AppSpacing.md),
        InkWell(
          onTap: saving ? null : _pickDate,
          borderRadius: BorderRadius.circular(AppRadius.md),
          child: InputDecorator(
            decoration: InputDecoration(
              labelText: l10n.createLeagueStartDate,
              errorText: _fieldError(
                l10n,
                errors.startDate,
                l10n.createLeagueStartDate,
              ),
              suffixIcon: const Icon(Icons.calendar_today),
            ),
            child: Text(DateFormat.yMMMd(locale).format(controller.startDate)),
          ),
        ),
        CheckboxListTile(
          contentPadding: EdgeInsets.zero,
          controlAffinity: ListTileControlAffinity.leading,
          title: Text(l10n.createLeaguePublic),
          subtitle: Text(l10n.createLeaguePublicHint),
          value: controller.isPublic,
          onChanged: saving
              ? null
              : (value) => controller.setPublic(value ?? false),
        ),
        const SizedBox(height: AppSpacing.md),
        TestId(
          'create-league-submit',
          child: FilledButton(
            onPressed: saving ? null : _submit,
            child: saving
                ? SizedBox.square(
                    dimension: 20,
                    child: CircularProgressIndicator(
                      strokeWidth: 2,
                      semanticsLabel: l10n.commonLoading,
                    ),
                  )
                : Text(l10n.createLeagueSubmit),
          ),
        ),
        const SizedBox(height: AppSpacing.sm),
        TextButton(
          onPressed: saving ? null : () => Navigator.of(context).pop(),
          child: Text(l10n.commonCancel),
        ),
      ],
    );
  }

  /// Localised text of a field error. [label] is the field name used in the messages.
  String? _fieldError(
    AppLocalizations l10n,
    LeagueFieldCode? code,
    String label,
  ) => switch (code) {
    null => null,
    LeagueFieldCode.required => l10n.commonRequired(label),
    LeagueFieldCode.tooLong => l10n.validationMaxLength100(label),
    LeagueFieldCode.controlCharacter => l10n.validationNoControlCharacters(
      label,
    ),
    LeagueFieldCode.startDatePast => l10n.validationStartDatePast,
  };
}

DateTime _dayOf(DateTime value) => DateTime(value.year, value.month, value.day);
