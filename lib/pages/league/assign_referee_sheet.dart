import 'package:flutter/material.dart';

import '../../components/app_error_message.dart';
import '../../components/test_id.dart';
import '../../controllers/match_referee_controller.dart';
import '../../design/tokens.dart';
import '../../domain/app_error.dart';
import '../../domain/result.dart';
import '../../l10n/generated/app_localizations.dart';
import '../../models/match_referee.dart';
import '../../models/referee_candidate.dart';

/// Opens the referee picker of one match (S64, owner and admin only; the page decides who sees the entry).
///
/// The sheet shows the active referee with a remove button, then the league's favourites, then the search
/// results. Tapping a candidate assigns them as pending and closes the sheet. The star toggles a favourite
/// (S105). All rules are in [MatchRefereeController] and the database.
Future<void> showAssignRefereeSheet(
  BuildContext context, {
  required MatchRefereeController referees,
  required String matchId,
}) {
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    showDragHandle: true,
    builder: (_) => AssignRefereeSheet(referees: referees, matchId: matchId),
  );
}

/// Body of the referee picker. Owns the search field and the last action error; the lists come from
/// [referees]. Opened by [showAssignRefereeSheet].
class AssignRefereeSheet extends StatefulWidget {
  const AssignRefereeSheet({
    super.key,
    required this.referees,
    required this.matchId,
  });

  final MatchRefereeController referees;
  final String matchId;

  @override
  State<AssignRefereeSheet> createState() => _AssignRefereeSheetState();
}

class _AssignRefereeSheetState extends State<AssignRefereeSheet> {
  final TextEditingController _search = TextEditingController();
  AppError? _error;

  @override
  void initState() {
    super.initState();
    // The favourites come with the first (empty) search.
    widget.referees.searchReferees('');
  }

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  Future<void> _assign(String userId) async {
    final result = await widget.referees.assign(widget.matchId, userId);
    if (!mounted) return;
    switch (result) {
      case Ok<void>():
        Navigator.of(context).pop();
      case Err<void>(:final error):
        setState(() => _error = error);
    }
  }

  Future<void> _unassign() async {
    final result = await widget.referees.unassign(widget.matchId);
    if (!mounted) return;
    switch (result) {
      case Ok<void>():
        Navigator.of(context).pop();
      case Err<void>(:final error):
        setState(() => _error = error);
    }
  }

  Future<void> _toggle(RefereeCandidate candidate) async {
    final result = await widget.referees.toggleFavourite(candidate);
    if (!mounted) return;
    if (result is Err<void>) setState(() => _error = result.error);
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final referees = widget.referees;
    return ListenableBuilder(
      listenable: referees,
      builder: (context, _) {
        final current = referees.refereeFor(widget.matchId);
        final active = current != null && current.status.isActive;
        final busy = referees.isBusy(widget.matchId);
        final shownError = _error ?? referees.pickerError;
        final query = referees.query;
        return SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(
            AppSpacing.md,
            0,
            AppSpacing.md,
            AppSpacing.md,
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                l10n.refereeAssign,
                style: Theme.of(context).textTheme.titleLarge,
              ),
              const SizedBox(height: AppSpacing.sm),
              if (active) ...[
                _ActiveRow(
                  name: _refereeName(current, l10n.membersUnnamed),
                  onRemove: busy ? null : _unassign,
                  label: l10n.refereeUnassign,
                ),
                const SizedBox(height: AppSpacing.sm),
              ],
              TestId(
                'referee-search',
                child: TextField(
                  controller: _search,
                  decoration: InputDecoration(hintText: l10n.refereeSearchHint),
                  onChanged: referees.searchReferees,
                ),
              ),
              if (shownError != null) ...[
                const SizedBox(height: AppSpacing.xs),
                Text(
                  appErrorMessage(context, shownError),
                  style: TextStyle(color: AppColors.stateWarning(context)),
                ),
              ],
              if (referees.favourites.isNotEmpty) ...[
                const SizedBox(height: AppSpacing.md),
                Text(
                  l10n.refereeFavourites,
                  style: Theme.of(context).textTheme.titleSmall,
                ),
                for (final c in referees.favourites)
                  _CandidateRow(
                    candidate: c,
                    name: _candidateName(c, l10n.membersUnnamed),
                    enabled: !busy && !active,
                    onAssign: () => _assign(c.userId),
                    onStar: () => _toggle(c),
                    starLabel: l10n.refereeFavouriteRemove,
                  ),
              ],
              if (referees.candidates.isNotEmpty) ...[
                const SizedBox(height: AppSpacing.md),
                for (final c in referees.candidates)
                  _CandidateRow(
                    candidate: c,
                    name: _candidateName(c, l10n.membersUnnamed),
                    enabled: !busy && !active,
                    onAssign: () => _assign(c.userId),
                    onStar: () => _toggle(c),
                    starLabel: l10n.refereeFavouriteAdd,
                  ),
              ],
              if (referees.searching)
                const Padding(
                  padding: EdgeInsets.all(AppSpacing.sm),
                  child: Center(child: CircularProgressIndicator()),
                ),
              if (!referees.searching &&
                  query.length >= 3 &&
                  referees.candidates.isEmpty)
                Padding(
                  padding: const EdgeInsets.only(top: AppSpacing.sm),
                  child: Text(l10n.refereeNoResults),
                ),
            ],
          ),
        );
      },
    );
  }
}

/// The name of the active referee, or [fallback] when there is none to show (a viewer gets no name).
String _refereeName(MatchReferee referee, String fallback) =>
    _orFallback(referee.displayName, fallback);

/// The name of a candidate, or [fallback] when the profile has none.
String _candidateName(RefereeCandidate candidate, String fallback) =>
    _orFallback(candidate.displayName, fallback);

String _orFallback(String? name, String fallback) {
  final trimmed = name?.trim();
  return (trimmed == null || trimmed.isEmpty) ? fallback : trimmed;
}

class _ActiveRow extends StatelessWidget {
  const _ActiveRow({
    required this.name,
    required this.onRemove,
    required this.label,
  });

  final String name;
  final VoidCallback? onRemove;
  final String label;

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        Expanded(
          child: Text(
            name,
            style: Theme.of(context).textTheme.bodyLarge,
            softWrap: true,
          ),
        ),
        TextButton(onPressed: onRemove, child: Text(label)),
      ],
    );
  }
}

class _CandidateRow extends StatelessWidget {
  const _CandidateRow({
    required this.candidate,
    required this.name,
    required this.enabled,
    required this.onAssign,
    required this.onStar,
    required this.starLabel,
  });

  final RefereeCandidate candidate;
  final String name;
  final bool enabled;
  final VoidCallback onAssign;
  final VoidCallback onStar;
  final String starLabel;

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        Expanded(
          child: InkWell(
            onTap: enabled ? onAssign : null,
            child: Padding(
              padding: const EdgeInsets.symmetric(vertical: AppSpacing.sm),
              child: Text(
                name,
                style: Theme.of(context).textTheme.bodyLarge?.copyWith(
                  color: enabled ? null : AppColors.textTertiary(context),
                ),
              ),
            ),
          ),
        ),
        IconButton(
          tooltip: starLabel,
          isSelected: candidate.isFavourite,
          icon: const Icon(Icons.star_border),
          selectedIcon: const Icon(Icons.star),
          onPressed: onStar,
        ),
      ],
    );
  }
}
