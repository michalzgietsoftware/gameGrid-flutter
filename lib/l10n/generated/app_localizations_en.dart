// ignore: unused_import
import 'package:intl/intl.dart' as intl;

import 'app_localizations.dart';

// ignore_for_file: type=lint

/// The translations for English (`en`).
class AppLocalizationsEn extends AppLocalizations {
  AppLocalizationsEn([String locale = 'en']) : super(locale);

  @override
  String get appTitle => 'SMYLE-volley';

  @override
  String get loginTitle => 'Sign in';

  @override
  String get loginEmail => 'Email';

  @override
  String get loginPassword => 'Password';

  @override
  String get loginSubmit => 'Sign in';

  @override
  String get loginInvalidCredentials => 'Invalid email or password';

  @override
  String get loginForgotPassword => 'Forgot password?';

  @override
  String get loginNoAccount => 'No account? Sign up';

  @override
  String get validationEmailInvalid => 'Invalid email format';

  @override
  String get placeholderWelcome => 'League admin for amateur volleyball';

  @override
  String get placeholderNotConfigured =>
      'Supabase is not configured. Pass SUPABASE_URL and SUPABASE_ANON_KEY with --dart-define.';

  @override
  String get commonCancel => 'Cancel';

  @override
  String get commonSave => 'Save';

  @override
  String get commonSaving => 'Saving...';

  @override
  String get commonRetry => 'Retry';

  @override
  String get commonDelete => 'Delete';

  @override
  String get commonEdit => 'Edit';

  @override
  String get commonLoading => 'Loading...';

  @override
  String commonRequired(String field) {
    return '$field is required';
  }

  @override
  String get commonLanguage => 'Language';

  @override
  String get routerPlaceholderBody => 'This screen is not built yet.';

  @override
  String get notFoundTitle => 'Page not found';

  @override
  String get notFoundBody => 'The page you are looking for does not exist.';

  @override
  String get notFoundGoHome => 'Go to home page';

  @override
  String get errorUnauthenticated =>
      'Your session has expired. Please sign in again.';

  @override
  String get errorForbidden => 'You do not have access to this.';

  @override
  String get errorNotFound => 'Not found.';

  @override
  String get errorNetwork =>
      'Connection error. Check your internet connection.';

  @override
  String get offlineBanner => 'You are offline. Showing the last loaded data.';

  @override
  String get errorUnknown => 'Something went wrong. Please try again.';

  @override
  String get errorConflict =>
      'This change conflicts with the current data. Refresh and try again.';

  @override
  String get conflictArchivePlanned =>
      'Cannot archive a PLANNED league. Use delete instead.';

  @override
  String get conflictVersionMismatch =>
      'This league was changed elsewhere. The list was refreshed, please try again.';

  @override
  String get conflictInvalidStatusTransition =>
      'This status change is not allowed.';

  @override
  String get conflictDeleteStarted =>
      'Cannot delete a STARTED or FINISHED league. Use archive instead to preserve match history.';

  @override
  String get conflictTeamsFrozen => 'Teams are frozen. League has started.';

  @override
  String get conflictNotEnoughTeams => 'At least 4 teams are required.';

  @override
  String get conflictTooManyTeams => 'At most 30 teams are supported.';

  @override
  String get conflictScheduleStarted =>
      'Cannot regenerate schedule: league has finished matches.';

  @override
  String get errorValidation =>
      'Some of the data is invalid. Check the form and try again.';

  @override
  String get commonConfirm => 'Confirm';

  @override
  String get commonCannotUndo => 'This operation cannot be undone.';

  @override
  String get appLogoSemantics => 'SMYLE logo';

  @override
  String get teamAvatarSemantics => 'Team logo';

  @override
  String versionFooterSemantics(String version, String env) {
    return 'Build $version, environment $env';
  }

  @override
  String get registerTitle => 'Create account';

  @override
  String get registerConfirmPassword => 'Confirm password';

  @override
  String get registerSubmit => 'Sign up';

  @override
  String registerCheckInbox(String email) {
    return 'We sent a verification email to $email. Click the link to activate your account.';
  }

  @override
  String get registerGoToSignIn => 'Go to sign in';

  @override
  String get registerEmailExists =>
      'A user with this email address already exists';

  @override
  String get validationPasswordMin => 'Password must be at least 8 characters';

  @override
  String get validationPasswordsMismatch => 'Passwords do not match';

  @override
  String get resetTitle => 'Reset password';

  @override
  String get resetSubmit => 'Send reset link';

  @override
  String get resetSent =>
      'If an account with that email exists, we\'ve sent a password reset link. The link will be active for 1 hour.';

  @override
  String get resetBackToSignIn => 'Back to sign in';

  @override
  String get updatePasswordTitle => 'Set a new password';

  @override
  String get updatePasswordNew => 'New password';

  @override
  String get updatePasswordSubmit => 'Update password';

  @override
  String get updatePasswordDone => 'Password successfully updated';

  @override
  String get updatePasswordExpired =>
      'Reset link has expired or is invalid. Please request a new password reset.';

  @override
  String get authReturnToClientTitle => 'Your account is ready';

  @override
  String authReturnToClientBody(String client) {
    return 'Return to $client and sign in.';
  }

  @override
  String get authCallbackFailed =>
      'This link is invalid or has expired. Try signing in, or request a new link.';

  @override
  String get profileTitle => 'Profile';

  @override
  String get profileAccountInfo => 'Account information';

  @override
  String get profileUserId => 'User ID';

  @override
  String get profileChangePassword => 'Change password';

  @override
  String get profileCurrentPassword => 'Current password';

  @override
  String get profilePasswordChangedLogout =>
      'After changing your password, you will be logged out.';

  @override
  String get profilePasswordChanged => 'Password changed successfully!';

  @override
  String get profileCurrentPasswordWrong => 'Current password is incorrect';

  @override
  String get languageSystem => 'System';

  @override
  String get languageEnglish => 'English';

  @override
  String get languagePolish => 'Polski';

  @override
  String get landingTagline =>
      'The easiest way to manage your volleyball league.';

  @override
  String get landingGetStarted => 'Get Started';

  @override
  String get backButtonTooltip => 'Back';

  @override
  String get topBarSignIn => 'Sign In';

  @override
  String get topBarSignUp => 'Sign Up';

  @override
  String get userMenuAccount => 'My Account';

  @override
  String get userMenuLogout => 'Logout';

  @override
  String get userMenuLoggingOut => 'Logging out...';

  @override
  String get dashboardTitle => 'Dashboard';

  @override
  String get dashboardCreateLeague => 'Create New League';

  @override
  String get dashboardSectionTeams => 'My teams';

  @override
  String get dashboardSectionLeagues => 'My leagues';

  @override
  String get dashboardSectionNotifications => 'Notifications';

  @override
  String notificationLeagueInvitation(
    String inviter,
    String league,
    String season,
    String role,
  ) {
    return '$inviter invites you to $league ($season) as $role.';
  }

  @override
  String get leagueInvitationDeclined => 'Invitation declined.';

  @override
  String get leagueInvitationUnknownInviter => 'Someone from the league';

  @override
  String get invitationDeclined => 'This invitation was already declined.';

  @override
  String get invitationEmailNotConfirmed =>
      'Confirm your e-mail address to answer this invitation.';

  @override
  String notificationRefereeAssignment(
    String home,
    String away,
    String league,
    String date,
  ) {
    return 'You are asked to referee $home vs $away ($league) on $date.';
  }

  @override
  String get dashboardSectionRefereeing => 'My refereeing';

  @override
  String get dashboardSectionStatistics => 'Statistics';

  @override
  String get dashboardAllTeams => 'All my teams';

  @override
  String get dashboardAllAssignments => 'All assignments';

  @override
  String get dashboardNoRolesTitle => 'No roles yet';

  @override
  String get dashboardNoRolesBody =>
      'Your account has no role yet. Ask the administrator, or open an invitation link you received.';

  @override
  String get dashboardRefereeingEmpty => 'No refereeing assignments yet.';

  @override
  String get dashboardStatisticsEmpty => 'No statistics yet.';

  @override
  String dashboardPlanned(int count) {
    return 'Planned Leagues ($count)';
  }

  @override
  String dashboardActive(int count) {
    return 'Active Leagues ($count)';
  }

  @override
  String dashboardFinished(int count) {
    return 'Finished Leagues ($count)';
  }

  @override
  String dashboardStarts(String date) {
    return 'Starts: $date';
  }

  @override
  String get dashboardEmptyTitle => 'No leagues yet';

  @override
  String get dashboardEmptyBody =>
      'Create your first volleyball league. You will be able to add teams, generate schedules and track standings.';

  @override
  String get dashboardEmptyCta => 'Create Your First League';

  @override
  String get statusPlanned => 'PLANNED';

  @override
  String get statusStarted => 'STARTED';

  @override
  String get statusFinished => 'FINISHED';

  @override
  String get createLeagueTitle => 'Create New League';

  @override
  String get createLeagueDescription =>
      'Enter the details of your volleyball league. You can add teams after creating it.';

  @override
  String get createLeagueName => 'League Name';

  @override
  String get createLeagueSeason => 'Season Name';

  @override
  String get createLeagueStartDate => 'Start Date';

  @override
  String get createLeaguePublic => 'Public League';

  @override
  String get createLeaguePublicHint =>
      'Public leagues can be viewed by anyone. Private leagues are only visible to you.';

  @override
  String get createLeagueSubmit => 'Create League';

  @override
  String get createLeagueSuccess => 'League created';

  @override
  String get validationStartDatePast => 'Start date cannot be in the past';

  @override
  String validationMaxLength100(String field) {
    return '$field cannot exceed 100 characters';
  }

  @override
  String validationNoControlCharacters(String field) {
    return '$field cannot contain control characters';
  }

  @override
  String get leagueTitle => 'League';

  @override
  String get leagueTabTeams => 'Teams';

  @override
  String get leagueTabSchedule => 'Schedule';

  @override
  String get leagueTabStandings => 'Standings';

  @override
  String get leagueNotFound => 'League not found.';

  @override
  String get leagueBackToDashboard => 'Back to dashboard';

  @override
  String leagueCreated(String date) {
    return 'Created: $date';
  }

  @override
  String leagueStartDate(String date) {
    return 'Start Date: $date';
  }

  @override
  String leagueFinished(String date) {
    return 'Finished: $date';
  }

  @override
  String get deleteLeagueTitle => 'Delete league';

  @override
  String deleteLeagueQuestion(String name) {
    return 'Are you sure you want to delete league \"$name\"?';
  }

  @override
  String get deleteLeagueWarning =>
      'All associated data (teams, matches, results) will be permanently deleted.';

  @override
  String deleteLeagueDone(String name) {
    return 'League \"$name\" deleted successfully';
  }

  @override
  String get deleteLeagueFailed => 'Delete Failed';

  @override
  String get archiveLeagueTitle => 'Archive League';

  @override
  String get archiveLeagueBody =>
      'Archiving hides the league from your dashboard but keeps all teams, matches and results.';

  @override
  String archiveLeagueDone(String name) {
    return 'League \"$name\" archived';
  }

  @override
  String get commonArchive => 'Archive';

  @override
  String get teamsAdd => 'Add team';

  @override
  String get teamsEmpty => 'No teams. Add the first team to start.';

  @override
  String get teamDialogAddTitle => 'Add new team';

  @override
  String get teamDialogEditTitle => 'Edit team';

  @override
  String get teamName => 'Team Name';

  @override
  String get teamLogoUrl => 'Logo (URL)';

  @override
  String get teamNameRequired => 'Team name is required';

  @override
  String get teamNameTooLong => 'Team name cannot exceed 100 characters';

  @override
  String get teamAlreadyExists => 'Team already exists';

  @override
  String get teamAdded => 'Team added successfully!';

  @override
  String get teamUpdated => 'Team updated successfully!';

  @override
  String get validationLogoUrl => 'Logo must be a valid URL';

  @override
  String get teamDeleteTitle => 'Delete team';

  @override
  String teamDeleteQuestion(String name) {
    return 'Are you sure you want to delete team \"$name\"?';
  }

  @override
  String get teamDeleteNote => 'The team will be permanently deleted.';

  @override
  String get teamDeleted => 'Team deleted successfully!';

  @override
  String get teamSearchHint => 'Type at least 3 letters to find a team';

  @override
  String teamSearchNewTeam(String name) {
    return 'Add \"$name\" as a new team';
  }

  @override
  String get teamLinkedBadge => 'Linked team';

  @override
  String get teamLinkPendingBadge => 'Waiting for the team manager';

  @override
  String get teamLinkRevoke => 'Cancel request';

  @override
  String get teamUnlink => 'Unlink team';

  @override
  String get teamUnlinkNote =>
      'The entry stays in the league, but it is no longer linked to the team profile.';

  @override
  String get teamUnlinked => 'Team unlinked.';

  @override
  String get teamLinkRevoked => 'Request cancelled.';

  @override
  String teamLinkRevokeRemoveConfirm(String team) {
    return 'Cancel the invitation and remove $team from the league?';
  }

  @override
  String get teamLinkRevokedRemoved =>
      'Invitation cancelled, team removed from the league.';

  @override
  String get teamLinkDeclinedNote =>
      'The team\'s owner declined to take part. The team is removed when the schedule is created or the league starts.';

  @override
  String get teamLinkRenew => 'Renew invitation';

  @override
  String get teamLinkRenewed => 'Invitation sent again.';

  @override
  String get linkRequestsTitle => 'League requests';

  @override
  String linkRequestText(String league, String season, String team) {
    return '$league ($season) wants to add $team. Confirm only if your team really takes part in this league.';
  }

  @override
  String linkRequestTextUnknownLeague(String team) {
    return 'A league wants to add $team. Confirm only if your team really takes part in this league.';
  }

  @override
  String get teamLinkedNoManager =>
      'Linked. The team has no manager yet; you can invite one.';

  @override
  String get teamLinked => 'Team linked';

  @override
  String get linkRequestAccept => 'Accept';

  @override
  String get linkRequestDecline => 'Decline';

  @override
  String get linkRequestAcceptNote =>
      'If the league is public, your team page becomes public.';

  @override
  String get linkRequestAccepted =>
      'Request accepted. The team is linked to the league.';

  @override
  String get linkRequestDeclined => 'Request declined.';

  @override
  String get scheduleGenerate => 'Generate schedule';

  @override
  String get scheduleGenerating => 'Generating...';

  @override
  String scheduleMinTeams(int count) {
    return 'At least 4 teams are required (currently: $count/4 teams).';
  }

  @override
  String scheduleGenerated(int count) {
    return 'Schedule generated! ($count matches)';
  }

  @override
  String get scheduleInfoTitle => 'Circle method';

  @override
  String get scheduleInfoBody =>
      'Each team plays every other team twice (home and away). Teams rotate in a circle so home/away is balanced across rounds.';

  @override
  String get scheduleEmpty =>
      'Schedule will be available after generating the match calendar.';

  @override
  String get scheduleDateFrom => 'Date from';

  @override
  String get scheduleDateTo => 'Date to';

  @override
  String get scheduleNoMatchesInRange =>
      'No matches in the selected date range. Change the filters to display the schedule.';

  @override
  String get matchPlanned => 'Planned';

  @override
  String get matchFinished => 'Finished';

  @override
  String get matchVs => 'vs';

  @override
  String matchTitle(String home, String away) {
    return 'Match: $home vs $away';
  }

  @override
  String get matchStatusScheduled => 'SCHEDULED';

  @override
  String get matchStatusFinished => 'FINISHED';

  @override
  String matchLeagueLink(String league, String season) {
    return '$league - $season';
  }

  @override
  String get matchQrSpectatorLabel => 'QR code to follow the match';

  @override
  String get matchQrSpectatorCaption => 'Follow the score';

  @override
  String matchScoreLabel(String home, String away) {
    return '$home to $away';
  }

  @override
  String get scheduleOptionsTitle => 'Schedule options';

  @override
  String get scheduleStartDate => 'Start date';

  @override
  String get scheduleEndDate => 'End date (optional)';

  @override
  String get scheduleEndDateOpen => 'No end date (open)';

  @override
  String get scheduleEndDateClear => 'Clear end date';

  @override
  String get scheduleWeekdays => 'Playing days';

  @override
  String get scheduleFirstMatchTime => 'First match time';

  @override
  String get scheduleSlotMinutes => 'Minutes between matches';

  @override
  String scheduleSlotOption(int minutes) {
    return '$minutes min';
  }

  @override
  String scheduleWindowPreview(
    int matches,
    int days,
    int perDay,
    String first,
    String last,
  ) {
    String _temp0 = intl.Intl.pluralLogic(
      matches,
      locale: localeName,
      other: '$matches matches',
      one: '1 match',
    );
    String _temp1 = intl.Intl.pluralLogic(
      days,
      locale: localeName,
      other: '$days days',
      one: '1 day',
    );
    return '$_temp0 on $_temp1, up to $perDay per day, $first - $last';
  }

  @override
  String get scheduleWindowNoWeekdays => 'Select at least one playing day.';

  @override
  String get scheduleWindowEndBeforeStart =>
      'The end date is before the start date.';

  @override
  String get scheduleWindowNoCandidateDays =>
      'None of the selected playing days falls within these dates.';

  @override
  String get scheduleWindowSlotDoesNotFit =>
      'The first match is too late for one match to fit on a day.';

  @override
  String scheduleWindowTooManyMatches(
    int maxPerDay,
    int requiredPerDay,
    int minDays,
    int windowDays,
  ) {
    String _temp0 = intl.Intl.pluralLogic(
      maxPerDay,
      locale: localeName,
      other: 'up to $maxPerDay matches fit',
      one: 'up to 1 match fits',
    );
    return 'Not enough room: $_temp0 per day, but $requiredPerDay are needed. At least $minDays playing days are needed; this window has $windowDays.';
  }

  @override
  String get scheduleWindowStartInPast =>
      'The start date cannot be in the past.';

  @override
  String get conflictScheduleWindowInvalid =>
      'The schedule window cannot hold all matches.';

  @override
  String get conflictResultAlreadySubmitted =>
      'A result was already entered. Only the owner can correct it.';

  @override
  String get correctResultAction => 'Correct result';

  @override
  String get correctResultReason => 'Reason for the correction';

  @override
  String get correctResultReasonRequired =>
      'Enter the reason for the correction.';

  @override
  String get setErrorEqual => 'Scores must be different.';

  @override
  String setErrorBelowTarget(int target) {
    return 'Winner must score at least $target points.';
  }

  @override
  String get setErrorLead => 'Winner must have at least a 2-point lead.';

  @override
  String setErrorDeuce(int limit) {
    return 'When the winning score is above $limit, the point difference must be exactly 2.';
  }

  @override
  String get setErrorGap => 'Sets must be filled sequentially without gaps.';

  @override
  String get setErrorBothRequired => 'Both scores must be filled.';

  @override
  String get setErrorAfterFinished =>
      'No score should be entered after the match is finished.';

  @override
  String get matchErrorTooFew => 'At least 3 sets must be filled.';

  @override
  String get matchErrorNotFinished =>
      'The match is not finished yet. One team must win 3 sets.';

  @override
  String get matchErrorCount =>
      'The number of sets won does not match the number of sets played.';

  @override
  String get resultDialogTitle => 'Add match result';

  @override
  String resultSet(int n) {
    return 'Set $n';
  }

  @override
  String resultSetsEntered(int count) {
    return '$count of 5 sets entered';
  }

  @override
  String get resultScores => 'Set Scores';

  @override
  String get resultSaved => 'Match result saved successfully!';

  @override
  String resultClearSet(int n) {
    return 'Clear set $n';
  }

  @override
  String resultSetHomeScore(int n) {
    return 'Set $n home score';
  }

  @override
  String resultSetAwayScore(int n) {
    return 'Set $n away score';
  }

  @override
  String get resultActionAdd => 'Add result';

  @override
  String get resultActionEdit => 'Edit result';

  @override
  String get resultLockedHint => 'Clear a set to edit';

  @override
  String get resultModeSets => 'Set by set';

  @override
  String get resultModeFinal => 'Final score only';

  @override
  String get resultModeLocked =>
      'This match has set scores; edit them set by set.';

  @override
  String get resultFinalScoreHint => 'Choose the final score.';

  @override
  String get standingsRank => '#';

  @override
  String get standingsRankFull => 'Position';

  @override
  String get standingsTeam => 'Team';

  @override
  String get standingsPlayed => 'M';

  @override
  String get standingsPlayedFull => 'Matches';

  @override
  String get standingsWins => 'W';

  @override
  String get standingsWinsFull => 'Wins';

  @override
  String get standingsLosses => 'L';

  @override
  String get standingsLossesFull => 'Losses';

  @override
  String get standingsPoints => 'Pts';

  @override
  String get standingsPointsFull => 'Points';

  @override
  String get standingsSetsWon => 'SW';

  @override
  String get standingsSetsWonFull => 'Sets won';

  @override
  String get standingsSetsLost => 'SL';

  @override
  String get standingsSetsLostFull => 'Sets lost';

  @override
  String standingsLoaded(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Standings loaded. $count teams displayed.',
      one: 'Standings loaded. 1 team displayed.',
    );
    return '$_temp0';
  }

  @override
  String get standingsEmpty => 'No standings data available';

  @override
  String standingsSkippedNotice(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count results were ignored because their scores are not valid.',
      one: 'One result was ignored because its score is not valid.',
    );
    return '$_temp0';
  }

  @override
  String get publicLeagueOpenAdmin => 'Open in admin';

  @override
  String get publicLeagueReadOnly => 'Read-only view';

  @override
  String get leagueVisibilityPublic => 'Public';

  @override
  String get leagueVisibilityPrivate => 'Private';

  @override
  String get leagueVisibilityToggleLabel =>
      'Public league (visible to everyone)';

  @override
  String get leagueVisibilityToggleHint =>
      'Anyone with the link can see standings, schedule and matches.';

  @override
  String get leagueVisibilityMadePublic => 'League is now public.';

  @override
  String get leagueVisibilityMadePrivate => 'League is now private.';

  @override
  String get leagueVisibilityConfirmTitle => 'Make this league public?';

  @override
  String get leagueVisibilityConfirmBody =>
      'Anyone with the link will be able to see the league, its standings, schedule and matches.';

  @override
  String get conflictMatchAlreadyStarted => 'This match has already started.';

  @override
  String get conflictMatchNotStarted => 'This match is not live.';

  @override
  String get conflictMatchFinished => 'This match has already finished.';

  @override
  String get matchRefereeQrLabel => 'QR code for the referee (VolleyRef)';

  @override
  String get matchRefereeQrShow => 'Show referee QR';

  @override
  String matchRefereeQrExpires(String time) {
    return 'The code expires at $time';
  }

  @override
  String get matchRefereeQrStarted =>
      'The match has started, the referee code is no longer needed';

  @override
  String get matchStatusLive => 'Live';

  @override
  String matchLiveSet(int number) {
    return 'Set $number';
  }

  @override
  String get matchLiveRefereeAssigned => 'Referee assigned';

  @override
  String get matchStatsAvailable => 'Statistics available';

  @override
  String get matchAbortLive => 'Cancel live match';

  @override
  String get matchAbortLiveConfirm =>
      'Return this match to scheduled? Live data is removed.';

  @override
  String get shareCopyLink => 'Copy link';

  @override
  String get shareLeague => 'Share';

  @override
  String get teamActions => 'Team actions';

  @override
  String get linkCopied => 'Link copied';

  @override
  String get linkCopyFailed => 'Could not copy. Select the link below.';

  @override
  String get leagueShareHintPrivate =>
      'This league is private. Make it public to share a link.';

  @override
  String get matchShareHintPrivate =>
      'The league is private, so the match page cannot be shared.';

  @override
  String get qrShow => 'Display QR';

  @override
  String get qrClose => 'Close';

  @override
  String get qrDownload => 'Download QR';

  @override
  String get qrPrint => 'Print QR';

  @override
  String get qrDownloadFailed => 'Could not save the file.';

  @override
  String get qrPrintUnavailable => 'Printing is not available here.';

  @override
  String get leagueQrLabel => 'QR code of the league page';

  @override
  String get leagueQrCaption => 'Follow the league';

  @override
  String get membersTab => 'Members';

  @override
  String get membersAdd => 'Add member';

  @override
  String get membersAddEmail => 'E-mail of an existing account';

  @override
  String get membersAddRole => 'Role';

  @override
  String get membersRemove => 'Remove';

  @override
  String get membersRemoveConfirm => 'Remove this person from the league?';

  @override
  String get membersLeave => 'Leave league';

  @override
  String get membersEmpty => 'Only you so far.';

  @override
  String get membersUnnamed => 'Unnamed member';

  @override
  String get membersRowActions => 'Member actions';

  @override
  String get memberUserNotFound => 'No account with this address.';

  @override
  String get memberAlreadyMember => 'This person is already a member.';

  @override
  String get memberRateLimited => 'Too many attempts. Try again later.';

  @override
  String get roleOwner => 'Owner';

  @override
  String get roleAdmin => 'Admin';

  @override
  String get roleViewer => 'Viewer';

  @override
  String get invitationTitle => 'League invitation';

  @override
  String get invitationAccepting => 'Joining the league in SMYLE-volley...';

  @override
  String get invitationInvalid => 'This invitation link is not valid.';

  @override
  String get invitationRevoked =>
      'This invitation was cancelled by the league.';

  @override
  String get invitationAlreadyAccepted =>
      'This invitation has already been used.';

  @override
  String get invitationExpired =>
      'This invitation has expired. Ask the league for a new one.';

  @override
  String get invitationEmailMismatch =>
      'This invitation was sent to another e-mail address. Sign out and sign in with the address that received it.';

  @override
  String get invitationGoToDashboard => 'Go to dashboard';

  @override
  String get registerInvitationHint =>
      'After you confirm your address, open the invitation link in your e-mail again.';

  @override
  String get membersInvite => 'Invite';

  @override
  String get membersInviteHint =>
      'We e-mail a link to this address. The link joins SMYLE-volley with the role you choose and expires after seven days.';

  @override
  String get membersInviteEmail => 'E-mail address';

  @override
  String get inviteSend => 'Send invitation';

  @override
  String get inviteSent => 'Invitation sent.';

  @override
  String get inviteDuplicatePending =>
      'An invitation to this address is already waiting for an answer.';

  @override
  String get appErrorTeamAlreadyLinked =>
      'This team is already linked to a team profile.';

  @override
  String get appErrorLinkRequestPending =>
      'A link request for this team is already waiting for an answer.';

  @override
  String get appErrorLinkRequestNotPending =>
      'This link request has already been answered.';

  @override
  String get appErrorTeamNotLinked =>
      'This team is not linked to a team profile.';

  @override
  String get appErrorTeamProfileNotFound =>
      'This team profile no longer exists.';

  @override
  String get invitePendingTitle => 'Pending invitations';

  @override
  String get invitePendingEmpty => 'No pending invitations.';

  @override
  String inviteValidUntil(String date) {
    return 'Valid until $date';
  }

  @override
  String get inviteExpired => 'Expired';

  @override
  String get inviteRevoke => 'Revoke';

  @override
  String get inviteRevokeConfirm =>
      'Revoke this invitation? The link will stop working.';

  @override
  String get inviteRevoked => 'Invitation revoked.';

  @override
  String get conflictStartDateLocked =>
      'The start date can only be changed before the league starts.';

  @override
  String get leagueStartDateEdit => 'Change start date';

  @override
  String get startDateDialogTitle => 'Change start date';

  @override
  String get startDateDialogHint =>
      'Matches already in the schedule keep their own dates.';

  @override
  String get startDateSaved => 'Start date saved.';

  @override
  String startNoticeTitle(int minTeams) {
    return 'Start date reached. The league starts when it has at least $minTeams teams and a schedule.';
  }

  @override
  String startNoticeTeams(int count, int minTeams) {
    return 'Teams: $count of $minTeams';
  }

  @override
  String get startNoticeScheduleMissing => 'Schedule: missing';

  @override
  String get startNoticeScheduleReady => 'Schedule: ready';

  @override
  String get myTeamsTitle => 'My teams';

  @override
  String myTeamsCounter(int count, int limit) {
    return '$count of $limit teams';
  }

  @override
  String get myTeamsNoTeamOwnerRole =>
      'Creating teams needs the team owner role. Ask the administrator.';

  @override
  String get myTeamsLimitReached => 'You have reached the team limit.';

  @override
  String get myTeamsEmpty => 'You do not manage any team yet.';

  @override
  String get myTeamsNotOwner => 'Only the owner can delete this team.';

  @override
  String get myTeamsLastOwner => 'The last owner cannot leave the team.';

  @override
  String get teamCreate => 'Create team';

  @override
  String get teamNameLabel => 'Team name';

  @override
  String get teamCityLabel => 'City (optional)';

  @override
  String get teamDescriptionLabel => 'Description';

  @override
  String get teamDescriptionHint =>
      'Do not include other people\'s personal data.';

  @override
  String get teamDeclarationCheckbox =>
      'I represent this team and may publish its data.';

  @override
  String get teamRosterPlayers => 'Players';

  @override
  String get teamRosterStaff => 'Staff';

  @override
  String get teamPersonAdd => 'Add person';

  @override
  String get teamPersonAddTitle => 'Add person';

  @override
  String get teamPersonEditTitle => 'Edit person';

  @override
  String get teamDetailsTitle => 'Team details';

  @override
  String get teamDeleteAction => 'Delete team';

  @override
  String get teamCreated => 'Team created.';

  @override
  String get teamSaved => 'Team saved.';

  @override
  String get teamProfileDeleted => 'Team deleted.';

  @override
  String get personSaved => 'Person saved.';

  @override
  String get personDeleted => 'Person deleted.';

  @override
  String get personFirstName => 'First name';

  @override
  String get personLastName => 'Last name';

  @override
  String get personAlias => 'Nickname (optional)';

  @override
  String get personHeight => 'Height in cm (optional)';

  @override
  String get personGender => 'Gender (optional)';

  @override
  String get personGenderFemale => 'Female';

  @override
  String get personGenderMale => 'Male';

  @override
  String get personGenderOther => 'Other';

  @override
  String get personAge => 'Age (optional)';

  @override
  String get personIsMinor => 'Minor';

  @override
  String get personMinorByAge => 'Counts as a minor because of the age.';

  @override
  String get personRoles => 'Roles';

  @override
  String get personJerseyNumber => 'Number';

  @override
  String get personPosition => 'Position';

  @override
  String get personPublicConsent =>
      'This person agreed to show their name or nickname, height and photo publicly. Without consent only the number and position are public.';

  @override
  String get teamRolePlayer => 'Player';

  @override
  String get teamRoleCaptain => 'Captain';

  @override
  String get teamRoleHeadCoach => 'Head coach';

  @override
  String get teamRoleAssistantCoach => 'Assistant coach';

  @override
  String get teamRoleStatistician => 'Statistician';

  @override
  String get teamRolePhysiotherapist => 'Physiotherapist';

  @override
  String get teamRoleDoctor => 'Doctor';

  @override
  String get teamRoleTeamManager => 'Team manager';

  @override
  String get teamRoleBoardMember => 'Board member';

  @override
  String get teamRolePresident => 'President';

  @override
  String get positionSetter => 'Setter';

  @override
  String get positionOutsideHitter => 'Outside hitter';

  @override
  String get positionOpposite => 'Opposite';

  @override
  String get positionMiddleBlocker => 'Middle blocker';

  @override
  String get positionLibero => 'Libero';

  @override
  String get positionDefensiveSpecialist => 'Defensive specialist';

  @override
  String rosterErrorJerseyTaken(int number) {
    return 'Number $number is already taken.';
  }

  @override
  String get rosterErrorCaptainTaken => 'The team already has a captain.';

  @override
  String get rosterErrorPlayerFields =>
      'A player needs a number and a position.';

  @override
  String get rosterErrorRolesEmpty => 'Choose at least one role.';

  @override
  String get rosterErrorFull => 'The roster is full (40 people).';

  @override
  String get rosterErrorNames =>
      'First and last name are required (60 and 80 characters at most).';

  @override
  String get rosterErrorAlias => 'A nickname has 1 to 40 characters.';

  @override
  String get rosterErrorHeight => 'Height is 100 to 250 cm.';

  @override
  String get rosterErrorBirthYear => 'Enter a valid age.';

  @override
  String get rosterErrorJerseyRange => 'The number is 0 to 99.';

  @override
  String get rosterErrorCaptainNeedsPlayer => 'Only a player can be captain.';

  @override
  String get rosterErrorInvalid => 'Check the marked fields.';

  @override
  String get teamDeleteConfirm =>
      'Delete this team with its roster? League entries keep their name.';

  @override
  String get personDeleteConfirm => 'Delete this person and all their data?';

  @override
  String get privacyPolicyLink => 'Privacy policy';

  @override
  String get registerPolicyNotice =>
      'By creating an account you accept the privacy policy.';

  @override
  String get teamDataNotice =>
      'You enter data of other people. Inform them and follow the privacy policy.';

  @override
  String get deleteAccountTitle => 'Delete account';

  @override
  String get deleteAccountExplanation =>
      'Your account and sign-in are removed for every SMYLE product, VolleyRef included. Leagues you own go to the archive account. Results and audit records stay, without your name. This cannot be undone.';

  @override
  String get deleteAccountPasswordLabel => 'Current password';

  @override
  String get deleteAccountConfirmCheckbox =>
      'I understand that deleting the account cannot be undone.';

  @override
  String get deleteAccountSubmit => 'Delete account';

  @override
  String get deleteAccountWrongPassword =>
      'The password is incorrect. Nothing was deleted.';

  @override
  String get deleteAccountRateLimited =>
      'Too many attempts. Try again in a few minutes.';

  @override
  String get deleteAccountDone => 'Your account was deleted.';

  @override
  String deleteAccountDoneClient(String client) {
    return 'You can close this page; $client signs you out the next time you open it.';
  }

  @override
  String get profileDeleteAccount => 'Delete account';

  @override
  String get refereeAssign => 'Assign referee';

  @override
  String get refereeUnassign => 'Remove referee';

  @override
  String get refereeFavourites => 'Favourite referees';

  @override
  String get refereeSearchHint => 'Type at least 3 letters or an email';

  @override
  String get refereePending => 'Waiting for confirmation';

  @override
  String get refereeConfirmed => 'Confirmed';

  @override
  String get refereeDeclined => 'Declined';

  @override
  String get refereeExpired => 'No answer';

  @override
  String get refereeNotAReferee =>
      'This person has not turned on the referee role.';

  @override
  String get profileRefereeHeld => 'You are a referee.';

  @override
  String get profileRefereeNotHeld =>
      'You are not a referee. The administrator grants this role.';

  @override
  String get profileRefereeWithdraw => 'Withdraw referee role';

  @override
  String get profileRefereeWithdrawConfirm =>
      'Withdraw the referee role? Your open assignments will be declined. Only the administrator can give it back.';

  @override
  String get refereeFavouriteAdd => 'Add to favourites';

  @override
  String get refereeFavouriteRemove => 'Remove from favourites';

  @override
  String get refereeNoResults => 'No referees found';

  @override
  String get myRefereeingTitle => 'My refereeing';

  @override
  String get myRefereeingPending => 'Waiting for your answer';

  @override
  String get myRefereeingConfirmed => 'Confirmed matches';

  @override
  String get myRefereeingConfirm => 'Confirm';

  @override
  String get myRefereeingDecline => 'Decline';

  @override
  String get myRefereeingWithdrawConfirm =>
      'Withdraw from this match? The league admin will be told.';

  @override
  String get myRefereeingEmpty => 'No assignments.';

  @override
  String get resultAwaitingApproval => 'Awaiting approval';

  @override
  String resultProposalBy(String name, String time) {
    return 'Result from referee $name, $time';
  }

  @override
  String resultProposalByUnnamed(String time) {
    return 'Result from a referee, $time';
  }

  @override
  String get resultApprove => 'Approve result';

  @override
  String get resultReject => 'Reject';

  @override
  String get resultRejectReason => 'Reason (optional)';

  @override
  String get resultRejectedEnterManually =>
      'Result rejected. Enter the correct result.';

  @override
  String get publicAwaitingConfirmation => 'Awaiting confirmation';

  @override
  String get resultReviewButton => 'Review result';

  @override
  String get resultApprovalTitle => 'Check the result';

  @override
  String get conflictResultNotPending =>
      'This result is no longer waiting for approval.';

  @override
  String get staffLinkThisIsMe => 'This is me';

  @override
  String get staffLinkInvite => 'Invite to the statistician role';

  @override
  String get staffLinkInviteHint =>
      'Send this link to the statistician. It works once and expires in 7 days.';

  @override
  String staffLinkDeclaration(String team) {
    return 'I am the statistician of $team and will record statistics for its matches.';
  }

  @override
  String get staffLinkDeclarationRequired =>
      'Confirm the declaration to continue.';

  @override
  String staffLinkAccepted(String team) {
    return 'You are now the statistician of $team.';
  }

  @override
  String get staffLinkAcceptButton => 'Accept the role';

  @override
  String get staffLinkTitle => 'Statistician role';

  @override
  String get staffLinkSignInPrompt =>
      'Sign in or create an account to accept the statistician role.';

  @override
  String get staffLinkSignIn => 'Sign in';

  @override
  String get staffLinkRegister => 'Create an account';

  @override
  String get staffLinkInvalid =>
      'This link is invalid or has expired. Ask the team manager for a new one.';

  @override
  String get staffLinkRateLimited =>
      'Too many failed attempts. Try again in a few minutes.';

  @override
  String get staffLinkLeave => 'Leave this role';

  @override
  String staffLinkLeft(String team) {
    return 'You left the statistician role of $team.';
  }

  @override
  String get staffLinkPaused => 'Paused: the team has no manager.';

  @override
  String get staffLinkLinkedBadge => 'Linked to an account';

  @override
  String get profileStatisticianRoles => 'My statistician roles';

  @override
  String get profileStatisticianRolesEmpty =>
      'You are not the statistician of any team.';

  @override
  String get appErrorStaffNotStatistician =>
      'This person is not in the statistician role.';

  @override
  String get appErrorStaffAlreadyLinked =>
      'This team already has an account for this person, or the entry is already linked.';

  @override
  String get accountRoleRequired =>
      'You do not have the role for this action. Ask the administrator.';

  @override
  String get appErrorStaffNotLinked =>
      'This entry is not linked to an account.';

  @override
  String staffLinkLeaveConfirm(String team) {
    return 'You will lose the statistician role of $team and its access to the match statistics.';
  }

  @override
  String get staffLinkOpenAgain =>
      'Open the invitation link again to accept the statistician role. The link was lost when the page reloaded or you came back from sign-in.';

  @override
  String get statsAccessTitle => 'Statistics access';

  @override
  String get statsAccessExplain =>
      'The team\'s managers and statisticians can always open this team\'s match statistics. Other people need to be added here.';

  @override
  String get statsAccessViaRole => 'via role';

  @override
  String get statsAccessAlreadyHasAccess =>
      'This person already has access through their role.';

  @override
  String get statsAccessAdd => 'Add person';

  @override
  String get statsAccessEmail => 'Email of a registered user';

  @override
  String get statsAccessScopeAll => 'All matches';

  @override
  String get statsAccessScopeMatch => 'One match';

  @override
  String get statsAccessUserNotFound => 'No registered user with this email.';

  @override
  String get statsAccessRemove => 'Remove';

  @override
  String get profileStatsICanRead => 'Statistics I can read';

  @override
  String get statsAccessNone => 'Nobody else has access yet.';

  @override
  String get statsAccessNoMatches => 'This team has no matches yet.';

  @override
  String get profileStatsICanReadEmpty => 'No statistics are shared with you.';

  @override
  String get adminPanel => 'Admin panel';

  @override
  String get adminTabUsers => 'Users';

  @override
  String get adminTabActivity => 'Activity';

  @override
  String get adminSearchHint => 'Search by e-mail or name';

  @override
  String get adminNoUsers => 'No accounts match.';

  @override
  String get adminLoadMore => 'Load more';

  @override
  String get adminEmailConfirmed => 'E-mail confirmed';

  @override
  String get adminEmailNotConfirmed => 'E-mail not confirmed';

  @override
  String adminCreatedAt(String date) {
    return 'Registered $date';
  }

  @override
  String adminLastSignIn(String date) {
    return 'Last sign-in $date';
  }

  @override
  String get adminLastSignInNever => 'Never signed in';

  @override
  String get adminRoles => 'Account roles';

  @override
  String get adminRoleOrganizer => 'Organizer';

  @override
  String get adminRoleTeamOwner => 'Team owner';

  @override
  String get adminRoleReferee => 'Referee';

  @override
  String get adminRoleAdmin => 'Administrator';

  @override
  String get adminRevokeRefereeConfirm =>
      'Revoke the referee role? The user\'s open assignments will be declined.';

  @override
  String get adminRoleGranted => 'Role granted.';

  @override
  String get adminRoleRevoked => 'Role revoked.';

  @override
  String get adminNoActivity => 'No admin activity yet.';

  @override
  String adminActionRoleGranted(String actor, String role, String target) {
    return '$actor granted $role to $target';
  }

  @override
  String adminActionRoleRevoked(String actor, String role, String target) {
    return '$actor revoked $role from $target';
  }

  @override
  String get roleNotAssignable =>
      'This role can only be granted in the database.';

  @override
  String get adminAccount => 'Account';

  @override
  String get adminFullName => 'Full name';

  @override
  String get adminEditFullName => 'Change name';

  @override
  String get adminChangeEmail => 'Change e-mail';

  @override
  String get adminNewEmail => 'New e-mail address';

  @override
  String get adminChangeEmailNote =>
      'The user is signed out on every device and signs in with the new address.';

  @override
  String get adminSendReset => 'Send password reset link';

  @override
  String adminSendResetConfirm(String email) {
    return 'Send a password reset link to $email?';
  }

  @override
  String get adminResetSent => 'Reset link sent.';

  @override
  String get adminEmailChanged => 'E-mail changed.';

  @override
  String get adminFullNameChanged => 'Name changed.';

  @override
  String get adminEmailTaken =>
      'This e-mail address is already used by another account.';

  @override
  String get adminSameEmail => 'This is the current address.';

  @override
  String get adminNoEmail => 'This account has no e-mail address.';

  @override
  String adminActionPasswordResetSent(String actor, String target) {
    return '$actor sent a password reset link to $target';
  }

  @override
  String adminActionEmailChanged(String actor, String target) {
    return '$actor changed the e-mail of $target';
  }

  @override
  String adminActionFullNameChanged(String actor, String target) {
    return '$actor changed the name of $target';
  }

  @override
  String get bracketRoundFinal => 'Final';

  @override
  String get bracketRoundSemifinal => 'Semifinal';

  @override
  String get bracketRoundQuarterfinal => 'Quarterfinal';

  @override
  String bracketRoundOf(int count, int half) {
    String _temp0 = intl.Intl.pluralLogic(
      half,
      locale: localeName,
      other: 'Round of $count',
    );
    return '$_temp0';
  }

  @override
  String get bracketThirdPlace => 'Third place match';

  @override
  String get bracketBye => 'Bye';

  @override
  String bracketWinnerOf(String match) {
    return 'Winner $match';
  }

  @override
  String bracketLoserOf(String match) {
    return 'Loser $match';
  }

  @override
  String bracketGroupPlace(int place, String group) {
    return '$place. group $group';
  }

  @override
  String bracketBestPlace(int place, int index) {
    return 'Best $place. place #$index';
  }

  @override
  String bracketTablePlace(int place) {
    return '$place. in table';
  }

  @override
  String bracketSeed(int seed) {
    return 'Seed $seed';
  }

  @override
  String bracketGroupPlaceShort(int place, String group) {
    return '$group$place';
  }

  @override
  String bracketBestPlaceShort(int place, String ord, int index) {
    String _temp0 = intl.Intl.selectLogic(ord, {
      'one': '${place}st',
      'two': '${place}nd',
      'few': '${place}rd',
      'other': '${place}th',
    });
    return 'Best $_temp0 #$index';
  }

  @override
  String bracketTablePlaceShort(int place, String ord) {
    String _temp0 = intl.Intl.selectLogic(ord, {
      'one': '${place}st',
      'two': '${place}nd',
      'few': '${place}rd',
      'other': '${place}th',
    });
    return '$_temp0 in table';
  }

  @override
  String bracketSeedShort(int seed) {
    return 'Seed $seed';
  }

  @override
  String bracketCourt(String court) {
    return 'Court $court';
  }

  @override
  String get walkoverBadge => 'w.o.';

  @override
  String bracketMatchName(String round, int position) {
    return '$round $position';
  }

  @override
  String bracketMatchCode(String round, int position) {
    String _temp0 = intl.Intl.selectLogic(round, {
      'final': 'F',
      'semifinal': 'SF$position',
      'quarterfinal': 'QF$position',
      'roundOf16': 'R16-$position',
      'roundOf32': 'R32-$position',
      'roundOf64': 'R64-$position',
      'other': '$position',
    });
    return '$_temp0';
  }

  @override
  String bracketNodeSemantics(
    String round,
    int position,
    String home,
    String homeSets,
    String away,
    String awaySets,
    String state,
  ) {
    return '$round $position: $home $homeSets, $away $awaySets, $state';
  }
}
