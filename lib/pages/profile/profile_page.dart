import 'package:flutter/material.dart';

import '../../app_dependencies.dart';
import '../../components/app_scaffold.dart';
import '../../components/breakpoints.dart';
import '../../components/page_heading.dart';
import '../../controllers/change_password_controller.dart';
import '../../controllers/locale_controller.dart';
import '../../controllers/my_statistics_grants_controller.dart';
import '../../controllers/referee_capability_controller.dart';
import '../../controllers/statistician_roles_controller.dart';
import '../../design/tokens.dart';
import '../../l10n/generated/app_localizations.dart';
import 'account_section.dart';
import 'change_password_form.dart';
import 'language_section.dart';
import 'referee_section.dart';
import 'statistician_roles_section.dart';
import 'statistics_grants_section.dart';

/// Width of the wide-layout rail (S131): one width for every section, wide enough for the longest
/// label in EN and PL. Labels wrap inside it and never widen it.
const double _railWidth = 160;

/// One section of the profile page: its navigation entry and its content.
class _SectionEntry {
  const _SectionEntry({
    required this.icon,
    required this.label,
    required this.child,
  });

  final IconData icon;
  final String label;
  final Widget child;
}

/// Profile page (S16, SCR-PROFILE): account information, change password and the language choice.
///
/// Wide screens show the sections in a side navigation rail, one at a time. Narrow screens stack
/// them. [localeController] is null when no language choice is wired; the language section is then
/// left out. The change password state lives here, so it survives a switch between sections.
class ProfilePage extends StatefulWidget {
  const ProfilePage({super.key, this.localeController});

  final LocaleController? localeController;

  @override
  State<ProfilePage> createState() => _ProfilePageState();
}

class _ProfilePageState extends State<ProfilePage> {
  bool _initialised = false;
  late ChangePasswordController _password;
  RefereeCapabilityController? _referee;
  StatisticianRolesController? _statisticianRoles;
  MyStatisticsGrantsController? _statisticsGrants;
  int _selected = 0;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_initialised) return;
    _initialised = true;
    final deps = Dependencies.of(context);
    _password = ChangePasswordController(deps.auth);
    // The referee status (S64, S138) is left out without the match referee service.
    final matchReferees = deps.matchReferees;
    if (matchReferees != null) {
      _referee = RefereeCapabilityController(matchReferees, deps.accountRoles);
    }
    // The statistician roles list (S109) is left out without the team roster service.
    final teamRoster = deps.teamRoster;
    if (teamRoster != null) {
      _statisticianRoles = StatisticianRolesController(teamRoster)..load();
    }
    // The statistics this user can read (S112) are left out without the statistics access service.
    final statisticsAccess = deps.statisticsAccess;
    if (statisticsAccess != null) {
      _statisticsGrants = MyStatisticsGrantsController(statisticsAccess)
        ..load();
    }
  }

  @override
  void dispose() {
    _password.dispose();
    _referee?.dispose();
    _statisticianRoles?.dispose();
    _statisticsGrants?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final session = Dependencies.of(context).session;
    final localeController = widget.localeController;
    final sections = [
      _SectionEntry(
        icon: Icons.person_outline,
        label: l10n.profileAccountInfo,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            AccountSection(session: session),
            if (_referee case final referee?) ...[
              const SizedBox(height: AppSpacing.lg),
              RefereeSection(controller: referee),
            ],
            const SizedBox(height: AppSpacing.xl),
            const DangerZone(),
          ],
        ),
      ),
      _SectionEntry(
        icon: Icons.lock_outline,
        label: l10n.profileChangePassword,
        child: ChangePasswordForm(controller: _password),
      ),
      if (_statisticianRoles case final roles?)
        _SectionEntry(
          icon: Icons.assignment_ind_outlined,
          label: l10n.profileStatisticianRoles,
          child: StatisticianRolesSection(controller: roles),
        ),
      if (_statisticsGrants case final grants?)
        _SectionEntry(
          icon: Icons.visibility_outlined,
          label: l10n.profileStatsICanRead,
          child: StatisticsGrantsSection(controller: grants),
        ),
      if (localeController != null)
        _SectionEntry(
          icon: Icons.language,
          label: l10n.commonLanguage,
          child: LanguageSection(controller: localeController),
        ),
    ];
    return AppScaffold(
      title: l10n.profileTitle,
      body: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          PageHeading(l10n.profileTitle),
          Expanded(
            child: isWide(context)
                ? _wide(context, sections)
                : _narrow(sections),
          ),
        ],
      ),
    );
  }

  Widget _wide(BuildContext context, List<_SectionEntry> sections) {
    final selected = _selected.clamp(0, sections.length - 1);
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        // A surface card as tall as its destinations (S168): no outline, no divider.
        SizedBox(
          width: _railWidth,
          child: DecoratedBox(
            decoration: BoxDecoration(
              color: AppColors.surface(context),
              borderRadius: BorderRadius.circular(AppRadius.md),
            ),
            child: ClipRRect(
              borderRadius: BorderRadius.circular(AppRadius.md),
              // IntrinsicHeight: the rail column would otherwise fill the row.
              child: IntrinsicHeight(
                child: NavigationRail(
                  backgroundColor: Colors.transparent,
                  selectedIndex: selected,
                  labelType: NavigationRailLabelType.all,
                  onDestinationSelected: (index) =>
                      setState(() => _selected = index),
                  destinations: [
                    for (final section in sections)
                      NavigationRailDestination(
                        icon: Icon(section.icon),
                        label: Text(section.label),
                      ),
                  ],
                ),
              ),
            ),
          ),
        ),
        const SizedBox(width: AppSpacing.lg),
        Expanded(
          child: SingleChildScrollView(
            padding: const EdgeInsets.symmetric(vertical: AppSpacing.lg),
            child: sections[selected].child,
          ),
        ),
      ],
    );
  }

  Widget _narrow(List<_SectionEntry> sections) {
    return SingleChildScrollView(
      padding: const EdgeInsets.symmetric(vertical: AppSpacing.lg),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          for (final section in sections) ...[
            section.child,
            const SizedBox(height: AppSpacing.xl),
          ],
        ],
      ),
    );
  }
}
