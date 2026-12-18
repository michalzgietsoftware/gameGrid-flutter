import 'package:flutter/material.dart';

import '../../components/team_avatar.dart';
import '../../components/test_id.dart';
import '../../controllers/team_search_controller.dart';
import '../../l10n/generated/app_localizations.dart';
import '../../models/team_profile_suggestion.dart';

/// Edge length of the logo in a suggestion row.
const double _suggestionAvatarSize = 32;

/// Tallest the suggestion list gets before it scrolls (ten rows and the new-team row).
const double _listMaxHeight = 320;

/// Suggestions under the name field of the add team dialog (S98).
///
/// Below [TeamSearchController.minLength] trimmed characters it shows the hint text instead. From there
/// it lists the first row "Add as a new team" (keeps the typed name) and then [suggestions]: name and
/// city, with the logo. Picking a row calls [onPick]; the new-team row calls [onNewTeam]. Both are null
/// while the form is saving, which disables the rows.
class TeamSuggestions extends StatelessWidget {
  const TeamSuggestions({
    super.key,
    required this.query,
    required this.suggestions,
    this.onPick,
    this.onNewTeam,
  });

  /// The trimmed text of the name field.
  final String query;
  final List<TeamProfileSuggestion> suggestions;
  final ValueChanged<TeamProfileSuggestion>? onPick;
  final VoidCallback? onNewTeam;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final theme = Theme.of(context);
    if (query.length < TeamSearchController.minLength) {
      return Text(l10n.teamSearchHint, style: theme.textTheme.bodySmall);
    }
    return TestId(
      'team-suggestions',
      child: Card(
        margin: EdgeInsets.zero,
        clipBehavior: Clip.antiAlias,
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxHeight: _listMaxHeight),
          child: ListView(
            shrinkWrap: true,
            padding: EdgeInsets.zero,
            children: [
              ListTile(
                leading: const Icon(Icons.add),
                title: Text(l10n.teamSearchNewTeam(query)),
                onTap: onNewTeam,
              ),
              for (final suggestion in suggestions)
                ListTile(
                  leading: TeamAvatar(
                    logoUrl: suggestion.logoUrl,
                    size: _suggestionAvatarSize,
                  ),
                  title: Text(suggestion.name),
                  subtitle: suggestion.city == null
                      ? null
                      : Text(suggestion.city!),
                  onTap: onPick == null ? null : () => onPick!(suggestion),
                ),
            ],
          ),
        ),
      ),
    );
  }
}
