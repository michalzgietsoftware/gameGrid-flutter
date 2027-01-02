import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:intl/intl.dart' as intl;

import 'app_localizations_en.dart';
import 'app_localizations_pl.dart';

// ignore_for_file: type=lint

/// Callers can lookup localized strings with an instance of AppLocalizations
/// returned by `AppLocalizations.of(context)`.
///
/// Applications need to include `AppLocalizations.delegate()` in their app's
/// `localizationDelegates` list, and the locales they support in the app's
/// `supportedLocales` list. For example:
///
/// ```dart
/// import 'generated/app_localizations.dart';
///
/// return MaterialApp(
///   localizationsDelegates: AppLocalizations.localizationsDelegates,
///   supportedLocales: AppLocalizations.supportedLocales,
///   home: MyApplicationHome(),
/// );
/// ```
///
/// ## Update pubspec.yaml
///
/// Please make sure to update your pubspec.yaml to include the following
/// packages:
///
/// ```yaml
/// dependencies:
///   # Internationalization support.
///   flutter_localizations:
///     sdk: flutter
///   intl: any # Use the pinned version from flutter_localizations
///
///   # Rest of dependencies
/// ```
///
/// ## iOS Applications
///
/// iOS applications define key application metadata, including supported
/// locales, in an Info.plist file that is built into the application bundle.
/// To configure the locales supported by your app, you’ll need to edit this
/// file.
///
/// First, open your project’s ios/Runner.xcworkspace Xcode workspace file.
/// Then, in the Project Navigator, open the Info.plist file under the Runner
/// project’s Runner folder.
///
/// Next, select the Information Property List item, select Add Item from the
/// Editor menu, then select Localizations from the pop-up menu.
///
/// Select and expand the newly-created Localizations item then, for each
/// locale your application supports, add a new item and select the locale
/// you wish to add from the pop-up menu in the Value field. This list should
/// be consistent with the languages listed in the AppLocalizations.supportedLocales
/// property.
abstract class AppLocalizations {
  AppLocalizations(String locale)
    : localeName = intl.Intl.canonicalizedLocale(locale.toString());

  final String localeName;

  static AppLocalizations of(BuildContext context) {
    return Localizations.of<AppLocalizations>(context, AppLocalizations)!;
  }

  static const LocalizationsDelegate<AppLocalizations> delegate =
      _AppLocalizationsDelegate();

  /// A list of this localizations delegate along with the default localizations
  /// delegates.
  ///
  /// Returns a list of localizations delegates containing this delegate along with
  /// GlobalMaterialLocalizations.delegate, GlobalCupertinoLocalizations.delegate,
  /// and GlobalWidgetsLocalizations.delegate.
  ///
  /// Additional delegates can be added by appending to this list in
  /// MaterialApp. This list does not have to be used at all if a custom list
  /// of delegates is preferred or required.
  static const List<LocalizationsDelegate<dynamic>> localizationsDelegates =
      <LocalizationsDelegate<dynamic>>[
        delegate,
        GlobalMaterialLocalizations.delegate,
        GlobalCupertinoLocalizations.delegate,
        GlobalWidgetsLocalizations.delegate,
      ];

  /// A list of this localizations delegate's supported locales.
  static const List<Locale> supportedLocales = <Locale>[
    Locale('en'),
    Locale('pl'),
  ];

  /// Application name shown in the title bar and app switcher.
  ///
  /// In en, this message translates to:
  /// **'SMYLE-volley'**
  String get appTitle;

  /// Title of the login page (app bar).
  ///
  /// In en, this message translates to:
  /// **'Sign in'**
  String get loginTitle;

  /// Label of the email field on the login page; also the field name in the required-field message.
  ///
  /// In en, this message translates to:
  /// **'Email'**
  String get loginEmail;

  /// Label of the password field on the login page; also the field name in the required-field message.
  ///
  /// In en, this message translates to:
  /// **'Password'**
  String get loginPassword;

  /// Submit button of the login form.
  ///
  /// In en, this message translates to:
  /// **'Sign in'**
  String get loginSubmit;

  /// Banner after a rejected sign-in. Generic on purpose: it does not say which field was wrong.
  ///
  /// In en, this message translates to:
  /// **'Invalid email or password'**
  String get loginInvalidCredentials;

  /// Link from the login page to the reset password request screen.
  ///
  /// In en, this message translates to:
  /// **'Forgot password?'**
  String get loginForgotPassword;

  /// Link from the login page to the register screen.
  ///
  /// In en, this message translates to:
  /// **'No account? Sign up'**
  String get loginNoAccount;

  /// Field error when the email does not match the email format (auth forms).
  ///
  /// In en, this message translates to:
  /// **'Invalid email format'**
  String get validationEmailInvalid;

  /// Subtitle on the placeholder home page.
  ///
  /// In en, this message translates to:
  /// **'League admin for amateur volleyball'**
  String get placeholderWelcome;

  /// Shown on the home page when Supabase dart-defines are missing.
  ///
  /// In en, this message translates to:
  /// **'Supabase is not configured. Pass SUPABASE_URL and SUPABASE_ANON_KEY with --dart-define.'**
  String get placeholderNotConfigured;

  /// Cancel button label.
  ///
  /// In en, this message translates to:
  /// **'Cancel'**
  String get commonCancel;

  /// Save button label.
  ///
  /// In en, this message translates to:
  /// **'Save'**
  String get commonSave;

  /// Label while a save is in progress.
  ///
  /// In en, this message translates to:
  /// **'Saving...'**
  String get commonSaving;

  /// Retry button after an error.
  ///
  /// In en, this message translates to:
  /// **'Retry'**
  String get commonRetry;

  /// Delete button label.
  ///
  /// In en, this message translates to:
  /// **'Delete'**
  String get commonDelete;

  /// Edit button label.
  ///
  /// In en, this message translates to:
  /// **'Edit'**
  String get commonEdit;

  /// Label while data is loading.
  ///
  /// In en, this message translates to:
  /// **'Loading...'**
  String get commonLoading;

  /// Validation message for an empty required form field.
  ///
  /// In en, this message translates to:
  /// **'{field} is required'**
  String commonRequired(String field);

  /// Label for the language setting.
  ///
  /// In en, this message translates to:
  /// **'Language'**
  String get commonLanguage;

  /// Shown on placeholder routes until their screen is built.
  ///
  /// In en, this message translates to:
  /// **'This screen is not built yet.'**
  String get routerPlaceholderBody;

  /// Title of the 404 page.
  ///
  /// In en, this message translates to:
  /// **'Page not found'**
  String get notFoundTitle;

  /// Body text of the 404 page.
  ///
  /// In en, this message translates to:
  /// **'The page you are looking for does not exist.'**
  String get notFoundBody;

  /// Button on the 404 page that opens the landing page.
  ///
  /// In en, this message translates to:
  /// **'Go to home page'**
  String get notFoundGoHome;

  /// Error shown when there is no valid session or it has expired.
  ///
  /// In en, this message translates to:
  /// **'Your session has expired. Please sign in again.'**
  String get errorUnauthenticated;

  /// Error shown when the server refuses the action (RLS or privileges).
  ///
  /// In en, this message translates to:
  /// **'You do not have access to this.'**
  String get errorForbidden;

  /// Error shown when the requested item does not exist or is not visible.
  ///
  /// In en, this message translates to:
  /// **'Not found.'**
  String get errorNotFound;

  /// Error shown when the request never reached the server or timed out.
  ///
  /// In en, this message translates to:
  /// **'Connection error. Check your internet connection.'**
  String get errorNetwork;

  /// Strip above the whole app while the backend cannot be reached. Shown until the connection is back.
  ///
  /// In en, this message translates to:
  /// **'You are offline. Showing the last loaded data.'**
  String get offlineBanner;

  /// Generic fallback error for unexpected failures.
  ///
  /// In en, this message translates to:
  /// **'Something went wrong. Please try again.'**
  String get errorUnknown;

  /// Generic error for business-rule conflicts that have no specific message yet.
  ///
  /// In en, this message translates to:
  /// **'This change conflicts with the current data. Refresh and try again.'**
  String get errorConflict;

  /// Conflict shown when archiving a league still in PLANNED status (delete it instead).
  ///
  /// In en, this message translates to:
  /// **'Cannot archive a PLANNED league. Use delete instead.'**
  String get conflictArchivePlanned;

  /// Conflict shown when a league changed since the screen read it (S24, optimistic locking). The list is reloaded.
  ///
  /// In en, this message translates to:
  /// **'This league was changed elsewhere. The list was refreshed, please try again.'**
  String get conflictVersionMismatch;

  /// Conflict shown when a league status change is not a valid transition (S24).
  ///
  /// In en, this message translates to:
  /// **'This status change is not allowed.'**
  String get conflictInvalidStatusTransition;

  /// Conflict shown when deleting a league that has started or finished (archive it instead).
  ///
  /// In en, this message translates to:
  /// **'Cannot delete a STARTED or FINISHED league. Use archive instead to preserve match history.'**
  String get conflictDeleteStarted;

  /// Conflict shown when adding, editing or deleting teams in a league that is no longer PLANNED.
  ///
  /// In en, this message translates to:
  /// **'Teams are frozen. League has started.'**
  String get conflictTeamsFrozen;

  /// Conflict shown when generating a schedule with fewer than 4 teams.
  ///
  /// In en, this message translates to:
  /// **'At least 4 teams are required.'**
  String get conflictNotEnoughTeams;

  /// Conflict shown when generating a schedule with more than 30 teams.
  ///
  /// In en, this message translates to:
  /// **'At most 30 teams are supported.'**
  String get conflictTooManyTeams;

  /// Conflict shown when regenerating a schedule of a league that has finished matches.
  ///
  /// In en, this message translates to:
  /// **'Cannot regenerate schedule: league has finished matches.'**
  String get conflictScheduleStarted;

  /// Generic error when the server rejected the input.
  ///
  /// In en, this message translates to:
  /// **'Some of the data is invalid. Check the form and try again.'**
  String get errorValidation;

  /// Default confirm button label on confirmation dialogs.
  ///
  /// In en, this message translates to:
  /// **'Confirm'**
  String get commonConfirm;

  /// Warning line shown on destructive confirmation dialogs.
  ///
  /// In en, this message translates to:
  /// **'This operation cannot be undone.'**
  String get commonCannotUndo;

  /// Screen reader label of the SMYLE brand logo.
  ///
  /// In en, this message translates to:
  /// **'SMYLE logo'**
  String get appLogoSemantics;

  /// Screen reader label of a team avatar image (logo or default).
  ///
  /// In en, this message translates to:
  /// **'Team logo'**
  String get teamAvatarSemantics;

  /// Screen reader label of the footer that shows the build version and environment name.
  ///
  /// In en, this message translates to:
  /// **'Build {version}, environment {env}'**
  String versionFooterSemantics(String version, String env);

  /// Title of the register page (app bar).
  ///
  /// In en, this message translates to:
  /// **'Create account'**
  String get registerTitle;

  /// Label of the confirm password field on the register page; also the field name in the required-field message.
  ///
  /// In en, this message translates to:
  /// **'Confirm password'**
  String get registerConfirmPassword;

  /// Submit button of the register form.
  ///
  /// In en, this message translates to:
  /// **'Sign up'**
  String get registerSubmit;

  /// Success state after sign-up: asks the user to confirm the email. {email} is the address the account was created for.
  ///
  /// In en, this message translates to:
  /// **'We sent a verification email to {email}. Click the link to activate your account.'**
  String registerCheckInbox(String email);

  /// Button in the register success state, and link back to the login page.
  ///
  /// In en, this message translates to:
  /// **'Go to sign in'**
  String get registerGoToSignIn;

  /// Banner when sign-up is rejected because the email already has an account.
  ///
  /// In en, this message translates to:
  /// **'A user with this email address already exists'**
  String get registerEmailExists;

  /// Field error when a new password is shorter than 8 characters (register and other auth forms that set a password).
  ///
  /// In en, this message translates to:
  /// **'Password must be at least 8 characters'**
  String get validationPasswordMin;

  /// Field error when the confirmation differs from the password.
  ///
  /// In en, this message translates to:
  /// **'Passwords do not match'**
  String get validationPasswordsMismatch;

  /// Title of the reset password request page (app bar).
  ///
  /// In en, this message translates to:
  /// **'Reset password'**
  String get resetTitle;

  /// Submit button of the reset password request form.
  ///
  /// In en, this message translates to:
  /// **'Send reset link'**
  String get resetSubmit;

  /// Success text after a reset request. Identical for known and unknown emails (anti-enumeration); mentions the 1-hour validity of the link.
  ///
  /// In en, this message translates to:
  /// **'If an account with that email exists, we\'ve sent a password reset link. The link will be active for 1 hour.'**
  String get resetSent;

  /// Button in the reset success state and link back to the login page from the reset form.
  ///
  /// In en, this message translates to:
  /// **'Back to sign in'**
  String get resetBackToSignIn;

  /// Page title of the update password page (recovery link).
  ///
  /// In en, this message translates to:
  /// **'Set a new password'**
  String get updatePasswordTitle;

  /// Label of the new password field on the update password page; also the field name in the required-field message.
  ///
  /// In en, this message translates to:
  /// **'New password'**
  String get updatePasswordNew;

  /// Submit button of the update password form.
  ///
  /// In en, this message translates to:
  /// **'Update password'**
  String get updatePasswordSubmit;

  /// Success text on the update password page; the user is sent to the dashboard a few seconds later.
  ///
  /// In en, this message translates to:
  /// **'Password successfully updated'**
  String get updatePasswordDone;

  /// Shown on the update password page when the recovery session is missing or the link has expired. The text links to the reset password page.
  ///
  /// In en, this message translates to:
  /// **'Reset link has expired or is invalid. Please request a new password reset.'**
  String get updatePasswordExpired;

  /// Heading of the return message after a client-origin sign-up confirmation or password reset (S134). Shown with authReturnToClientBody. Gender-neutral.
  ///
  /// In en, this message translates to:
  /// **'Your account is ready'**
  String get authReturnToClientTitle;

  /// Text of the return message (S134): the user goes back to the client app named in {client} and signs in there. {client} is the brand name, not translated.
  ///
  /// In en, this message translates to:
  /// **'Return to {client} and sign in.'**
  String authReturnToClientBody(String client);

  /// Shown on the login page when a verification or recovery link could not be used and the provider gave no error text.
  ///
  /// In en, this message translates to:
  /// **'This link is invalid or has expired. Try signing in, or request a new link.'**
  String get authCallbackFailed;

  /// Title of the profile page (app bar).
  ///
  /// In en, this message translates to:
  /// **'Profile'**
  String get profileTitle;

  /// Heading of the account section on the profile page; also its navigation label.
  ///
  /// In en, this message translates to:
  /// **'Account information'**
  String get profileAccountInfo;

  /// Label of the user id line in the account section. The id itself is selectable text.
  ///
  /// In en, this message translates to:
  /// **'User ID'**
  String get profileUserId;

  /// Heading of the change password section on the profile page; also its navigation label.
  ///
  /// In en, this message translates to:
  /// **'Change password'**
  String get profileChangePassword;

  /// Label of the current password field on the profile page; also the field name in the required-field message.
  ///
  /// In en, this message translates to:
  /// **'Current password'**
  String get profileCurrentPassword;

  /// Note under the change password heading: the change signs the user out.
  ///
  /// In en, this message translates to:
  /// **'After changing your password, you will be logged out.'**
  String get profilePasswordChangedLogout;

  /// Success snackbar after the password was changed. The user is signed out and shown the login page.
  ///
  /// In en, this message translates to:
  /// **'Password changed successfully!'**
  String get profilePasswordChanged;

  /// Error on the current password field when the old password does not match. The field is cleared.
  ///
  /// In en, this message translates to:
  /// **'Current password is incorrect'**
  String get profileCurrentPasswordWrong;

  /// Language choice: follow the system language.
  ///
  /// In en, this message translates to:
  /// **'System'**
  String get languageSystem;

  /// Language choice: English. Shown in English in both ARB files (language names are written in their own language).
  ///
  /// In en, this message translates to:
  /// **'English'**
  String get languageEnglish;

  /// Language choice: Polish. Shown as Polski in both ARB files (language names are written in their own language).
  ///
  /// In en, this message translates to:
  /// **'Polski'**
  String get languagePolish;

  /// Landing page: one line under the app title.
  ///
  /// In en, this message translates to:
  /// **'The easiest way to manage your volleyball league.'**
  String get landingTagline;

  /// Landing page button: go to the sign-up page. Hidden when registration is off.
  ///
  /// In en, this message translates to:
  /// **'Get Started'**
  String get landingGetStarted;

  /// Back button overlaid on the page content (shown when a page sets a back path): go to the page's parent location. Tooltip and accessible label.
  ///
  /// In en, this message translates to:
  /// **'Back'**
  String get backButtonTooltip;

  /// Top bar button (signed out) and landing button: go to the sign-in page.
  ///
  /// In en, this message translates to:
  /// **'Sign In'**
  String get topBarSignIn;

  /// Top bar button (signed out): go to the sign-up page. Hidden when registration is off.
  ///
  /// In en, this message translates to:
  /// **'Sign Up'**
  String get topBarSignUp;

  /// Accessible label of the user menu in the top bar (the visible label is the user's email).
  ///
  /// In en, this message translates to:
  /// **'My Account'**
  String get userMenuAccount;

  /// User menu item: sign out.
  ///
  /// In en, this message translates to:
  /// **'Logout'**
  String get userMenuLogout;

  /// User menu label while the sign-out runs; the menu is disabled meanwhile.
  ///
  /// In en, this message translates to:
  /// **'Logging out...'**
  String get userMenuLoggingOut;

  /// Dashboard page title (app bar).
  ///
  /// In en, this message translates to:
  /// **'Dashboard'**
  String get dashboardTitle;

  /// Dashboard header button that opens the create league form. Disabled until the form exists (S20).
  ///
  /// In en, this message translates to:
  /// **'Create New League'**
  String get dashboardCreateLeague;

  /// Section title of the dashboard summary of the teams the user manages (S139).
  ///
  /// In en, this message translates to:
  /// **'My teams'**
  String get dashboardSectionTeams;

  /// Dashboard section title of the user's leagues (S139).
  ///
  /// In en, this message translates to:
  /// **'My leagues'**
  String get dashboardSectionLeagues;

  /// Dashboard section title of the answers waiting for the user (S141).
  ///
  /// In en, this message translates to:
  /// **'Notifications'**
  String get dashboardSectionNotifications;

  /// Notifications section: a pending league invitation of the user (S142). {inviter} is the inviter's name, {league} the league name, {season} the season, {role} the localized role name.
  ///
  /// In en, this message translates to:
  /// **'{inviter} invites you to {league} ({season}) as {role}.'**
  String notificationLeagueInvitation(
    String inviter,
    String league,
    String season,
    String role,
  );

  /// Notifications section: a league invitation was declined (S142).
  ///
  /// In en, this message translates to:
  /// **'Invitation declined.'**
  String get leagueInvitationDeclined;

  /// Notifications section: stands in for the inviter's name when the profile has none (S142).
  ///
  /// In en, this message translates to:
  /// **'Someone from the league'**
  String get leagueInvitationUnknownInviter;

  /// Notifications section: the invitation was declined before (S142).
  ///
  /// In en, this message translates to:
  /// **'This invitation was already declined.'**
  String get invitationDeclined;

  /// Notifications section: the account e-mail is not confirmed, so the invitation cannot be answered in the app (S142).
  ///
  /// In en, this message translates to:
  /// **'Confirm your e-mail address to answer this invitation.'**
  String get invitationEmailNotConfirmed;

  /// Notifications section: text of a pending referee assignment (S141). {home} and {away} are the team names, {league} the league name, {date} the date and time of the match.
  ///
  /// In en, this message translates to:
  /// **'You are asked to referee {home} vs {away} ({league}) on {date}.'**
  String notificationRefereeAssignment(
    String home,
    String away,
    String league,
    String date,
  );

  /// Dashboard section title of the referee assignments (S139).
  ///
  /// In en, this message translates to:
  /// **'My refereeing'**
  String get dashboardSectionRefereeing;

  /// Dashboard section title of the teams whose statistics the user keeps (S139).
  ///
  /// In en, this message translates to:
  /// **'Statistics'**
  String get dashboardSectionStatistics;

  /// Dashboard link under the teams summary to the full My teams page (S139).
  ///
  /// In en, this message translates to:
  /// **'All my teams'**
  String get dashboardAllTeams;

  /// Dashboard link under the referee summary to the full My refereeing page (S139).
  ///
  /// In en, this message translates to:
  /// **'All assignments'**
  String get dashboardAllAssignments;

  /// Dashboard state when the account has no role and no data (S139).
  ///
  /// In en, this message translates to:
  /// **'No roles yet'**
  String get dashboardNoRolesTitle;

  /// Body of the dashboard no-roles state (S139).
  ///
  /// In en, this message translates to:
  /// **'Your account has no role yet. Ask the administrator, or open an invitation link you received.'**
  String get dashboardNoRolesBody;

  /// Dashboard section of a referee without assignments (S139).
  ///
  /// In en, this message translates to:
  /// **'No refereeing assignments yet.'**
  String get dashboardRefereeingEmpty;

  /// Dashboard section of a statistician without teams (S139).
  ///
  /// In en, this message translates to:
  /// **'No statistics yet.'**
  String get dashboardStatisticsEmpty;

  /// Dashboard section title for planned leagues (lifecycle flag on). Shown only when the section is not empty.
  ///
  /// In en, this message translates to:
  /// **'Planned Leagues ({count})'**
  String dashboardPlanned(int count);

  /// Dashboard section title for started leagues (lifecycle flag on). Shown only when the section is not empty.
  ///
  /// In en, this message translates to:
  /// **'Active Leagues ({count})'**
  String dashboardActive(int count);

  /// Dashboard section title for finished leagues (lifecycle flag on). Shown only when the section is not empty.
  ///
  /// In en, this message translates to:
  /// **'Finished Leagues ({count})'**
  String dashboardFinished(int count);

  /// League card line with the scheduled start date (lifecycle flag on).
  ///
  /// In en, this message translates to:
  /// **'Starts: {date}'**
  String dashboardStarts(String date);

  /// Dashboard empty state title.
  ///
  /// In en, this message translates to:
  /// **'No leagues yet'**
  String get dashboardEmptyTitle;

  /// Dashboard empty state body text.
  ///
  /// In en, this message translates to:
  /// **'Create your first volleyball league. You will be able to add teams, generate schedules and track standings.'**
  String get dashboardEmptyBody;

  /// Dashboard empty state button. Disabled until the create league form exists (S20).
  ///
  /// In en, this message translates to:
  /// **'Create Your First League'**
  String get dashboardEmptyCta;

  /// League status badge: planned league.
  ///
  /// In en, this message translates to:
  /// **'PLANNED'**
  String get statusPlanned;

  /// League status badge: started league.
  ///
  /// In en, this message translates to:
  /// **'STARTED'**
  String get statusStarted;

  /// League status badge: finished league.
  ///
  /// In en, this message translates to:
  /// **'FINISHED'**
  String get statusFinished;

  /// Title of the create league dialog or bottom sheet (S20).
  ///
  /// In en, this message translates to:
  /// **'Create New League'**
  String get createLeagueTitle;

  /// Intro text under the title of the create league form (S20).
  ///
  /// In en, this message translates to:
  /// **'Enter the details of your volleyball league. You can add teams after creating it.'**
  String get createLeagueDescription;

  /// Label of the league name field; also the field name in the validation messages (S20).
  ///
  /// In en, this message translates to:
  /// **'League Name'**
  String get createLeagueName;

  /// Label of the season name field; also the field name in the required-field message (S20).
  ///
  /// In en, this message translates to:
  /// **'Season Name'**
  String get createLeagueSeason;

  /// Label of the start date field; the value is the chosen date (S20).
  ///
  /// In en, this message translates to:
  /// **'Start Date'**
  String get createLeagueStartDate;

  /// Label of the public league checkbox (S20).
  ///
  /// In en, this message translates to:
  /// **'Public League'**
  String get createLeaguePublic;

  /// Hint under the public league checkbox (S20).
  ///
  /// In en, this message translates to:
  /// **'Public leagues can be viewed by anyone. Private leagues are only visible to you.'**
  String get createLeaguePublicHint;

  /// Submit button of the create league form (S20).
  ///
  /// In en, this message translates to:
  /// **'Create League'**
  String get createLeagueSubmit;

  /// Success snackbar after a league was created on the dashboard (S20).
  ///
  /// In en, this message translates to:
  /// **'League created'**
  String get createLeagueSuccess;

  /// Field error when the chosen start date is before today (S20).
  ///
  /// In en, this message translates to:
  /// **'Start date cannot be in the past'**
  String get validationStartDatePast;

  /// Field error when a text field is longer than 100 characters after trimming (S20).
  ///
  /// In en, this message translates to:
  /// **'{field} cannot exceed 100 characters'**
  String validationMaxLength100(String field);

  /// Field error when a text field holds a control character such as a tab or DEL (S126). Line breaks never reach it: the field turns them into spaces.
  ///
  /// In en, this message translates to:
  /// **'{field} cannot contain control characters'**
  String validationNoControlCharacters(String field);

  /// League detail page title (app bar) while the league is loading or unavailable.
  ///
  /// In en, this message translates to:
  /// **'League'**
  String get leagueTitle;

  /// League page tab: teams (default tab).
  ///
  /// In en, this message translates to:
  /// **'Teams'**
  String get leagueTabTeams;

  /// League page tab: match schedule.
  ///
  /// In en, this message translates to:
  /// **'Schedule'**
  String get leagueTabSchedule;

  /// League page tab: standings table.
  ///
  /// In en, this message translates to:
  /// **'Standings'**
  String get leagueTabStandings;

  /// League page message when the league does not exist or belongs to another user. Never says which.
  ///
  /// In en, this message translates to:
  /// **'League not found.'**
  String get leagueNotFound;

  /// Button on the league not-found view: go to the dashboard.
  ///
  /// In en, this message translates to:
  /// **'Back to dashboard'**
  String get leagueBackToDashboard;

  /// League header line with the creation date.
  ///
  /// In en, this message translates to:
  /// **'Created: {date}'**
  String leagueCreated(String date);

  /// League header line with the scheduled start date (lifecycle flag on).
  ///
  /// In en, this message translates to:
  /// **'Start Date: {date}'**
  String leagueStartDate(String date);

  /// League header line with the finish date (lifecycle flag on, only when the league is finished).
  ///
  /// In en, this message translates to:
  /// **'Finished: {date}'**
  String leagueFinished(String date);

  /// Title of the delete league confirmation dialog (S23).
  ///
  /// In en, this message translates to:
  /// **'Delete league'**
  String get deleteLeagueTitle;

  /// Delete league dialog question. {name} is the league name (S23).
  ///
  /// In en, this message translates to:
  /// **'Are you sure you want to delete league \"{name}\"?'**
  String deleteLeagueQuestion(String name);

  /// Delete league dialog warning about the cascade delete (S23).
  ///
  /// In en, this message translates to:
  /// **'All associated data (teams, matches, results) will be permanently deleted.'**
  String get deleteLeagueWarning;

  /// Success snackbar after deleting a league. {name} is the league name (S23).
  ///
  /// In en, this message translates to:
  /// **'League \"{name}\" deleted successfully'**
  String deleteLeagueDone(String name);

  /// Title of the error snackbar when deleting a league fails (S23).
  ///
  /// In en, this message translates to:
  /// **'Delete Failed'**
  String get deleteLeagueFailed;

  /// Title of the archive league confirmation dialog (S23).
  ///
  /// In en, this message translates to:
  /// **'Archive League'**
  String get archiveLeagueTitle;

  /// Body of the archive league confirmation dialog (S23).
  ///
  /// In en, this message translates to:
  /// **'Archiving hides the league from your dashboard but keeps all teams, matches and results.'**
  String get archiveLeagueBody;

  /// Success snackbar after archiving a league. {name} is the league name (S23).
  ///
  /// In en, this message translates to:
  /// **'League \"{name}\" archived'**
  String archiveLeagueDone(String name);

  /// Generic archive action label, used as the archive confirm button (S23).
  ///
  /// In en, this message translates to:
  /// **'Archive'**
  String get commonArchive;

  /// Teams tab: button that opens the add-team dialog (S27). Disabled with the frozen tooltip once the league has started.
  ///
  /// In en, this message translates to:
  /// **'Add team'**
  String get teamsAdd;

  /// Teams tab empty state: the league has no teams yet.
  ///
  /// In en, this message translates to:
  /// **'No teams. Add the first team to start.'**
  String get teamsEmpty;

  /// Title of the add team dialog or bottom sheet (S27).
  ///
  /// In en, this message translates to:
  /// **'Add new team'**
  String get teamDialogAddTitle;

  /// Title of the edit team dialog or bottom sheet (S27).
  ///
  /// In en, this message translates to:
  /// **'Edit team'**
  String get teamDialogEditTitle;

  /// Label of the team name field (S27).
  ///
  /// In en, this message translates to:
  /// **'Team Name'**
  String get teamName;

  /// Label of the optional team logo URL field (S27).
  ///
  /// In en, this message translates to:
  /// **'Logo (URL)'**
  String get teamLogoUrl;

  /// Field error when the team name is empty after trimming (S27).
  ///
  /// In en, this message translates to:
  /// **'Team name is required'**
  String get teamNameRequired;

  /// Field error when the team name is longer than 100 characters after trimming (S27).
  ///
  /// In en, this message translates to:
  /// **'Team name cannot exceed 100 characters'**
  String get teamNameTooLong;

  /// Field error on the team name when another team of the league has the same name (S27).
  ///
  /// In en, this message translates to:
  /// **'Team already exists'**
  String get teamAlreadyExists;

  /// Success snackbar after a team was added (S27).
  ///
  /// In en, this message translates to:
  /// **'Team added successfully!'**
  String get teamAdded;

  /// Success snackbar after a team was changed (S27).
  ///
  /// In en, this message translates to:
  /// **'Team updated successfully!'**
  String get teamUpdated;

  /// Field error when the logo is not an absolute http or https URL (S27).
  ///
  /// In en, this message translates to:
  /// **'Logo must be a valid URL'**
  String get validationLogoUrl;

  /// Title of the delete team confirmation dialog (S28).
  ///
  /// In en, this message translates to:
  /// **'Delete team'**
  String get teamDeleteTitle;

  /// Delete team dialog question. {name} is the team name (S28).
  ///
  /// In en, this message translates to:
  /// **'Are you sure you want to delete team \"{name}\"?'**
  String teamDeleteQuestion(String name);

  /// Delete team dialog note: the team row is permanently deleted (S28, hard delete).
  ///
  /// In en, this message translates to:
  /// **'The team will be permanently deleted.'**
  String get teamDeleteNote;

  /// Success snackbar after a team was deleted (S28).
  ///
  /// In en, this message translates to:
  /// **'Team deleted successfully!'**
  String get teamDeleted;

  /// Hint under the team name field of the add team dialog, before the search starts (S98).
  ///
  /// In en, this message translates to:
  /// **'Type at least 3 letters to find a team'**
  String get teamSearchHint;

  /// First row of the team search suggestions: keeps the typed name as a new team (S98). {name} is the trimmed text.
  ///
  /// In en, this message translates to:
  /// **'Add \"{name}\" as a new team'**
  String teamSearchNewTeam(String name);

  /// Badge on a Teams tab card whose entry is linked to a team profile (S98).
  ///
  /// In en, this message translates to:
  /// **'Linked team'**
  String get teamLinkedBadge;

  /// Badge on a Teams tab card whose link request waits for the team manager (S98).
  ///
  /// In en, this message translates to:
  /// **'Waiting for the team manager'**
  String get teamLinkPendingBadge;

  /// Button on a pending Teams tab card: cancels the link request (owner and admin, S98).
  ///
  /// In en, this message translates to:
  /// **'Cancel request'**
  String get teamLinkRevoke;

  /// Button on a linked Teams tab card and title of its confirm dialog: removes the link (owner and admin, S98).
  ///
  /// In en, this message translates to:
  /// **'Unlink team'**
  String get teamUnlink;

  /// Unlink confirm dialog note: the league entry is kept (S98).
  ///
  /// In en, this message translates to:
  /// **'The entry stays in the league, but it is no longer linked to the team profile.'**
  String get teamUnlinkNote;

  /// Success snackbar after a team was unlinked (S98).
  ///
  /// In en, this message translates to:
  /// **'Team unlinked.'**
  String get teamUnlinked;

  /// Success snackbar after a pending link request was cancelled (S98).
  ///
  /// In en, this message translates to:
  /// **'Request cancelled.'**
  String get teamLinkRevoked;

  /// Confirm dialog before cancelling the invitation of an entry added for it (S140): the entry is removed too.
  ///
  /// In en, this message translates to:
  /// **'Cancel the invitation and remove {team} from the league?'**
  String teamLinkRevokeRemoveConfirm(String team);

  /// Success snackbar after the invitation of an added entry was cancelled and the entry removed (S140).
  ///
  /// In en, this message translates to:
  /// **'Invitation cancelled, team removed from the league.'**
  String get teamLinkRevokedRemoved;

  /// Note on the red card of a declined invitation (S140), shown to every league member.
  ///
  /// In en, this message translates to:
  /// **'The team\'s owner declined to take part. The team is removed when the schedule is created or the league starts.'**
  String get teamLinkDeclinedNote;

  /// Action on a declined invitation card (S140), owner and admin only: sends a new invitation to the same team.
  ///
  /// In en, this message translates to:
  /// **'Renew invitation'**
  String get teamLinkRenew;

  /// Success snackbar after a declined invitation was renewed (S140).
  ///
  /// In en, this message translates to:
  /// **'Invitation sent again.'**
  String get teamLinkRenewed;

  /// Heading of the manager inbox of link requests on the teams page (S98).
  ///
  /// In en, this message translates to:
  /// **'League requests'**
  String get linkRequestsTitle;

  /// Inbox row and accept dialog text of a link request (S98). {league} and {season} are the league name and season, {team} the team name.
  ///
  /// In en, this message translates to:
  /// **'{league} ({season}) wants to add {team}. Confirm only if your team really takes part in this league.'**
  String linkRequestText(String league, String season, String team);

  /// Inbox text when the league name is not readable (private league, RLS hides the embed) (S98). {team} is the team name.
  ///
  /// In en, this message translates to:
  /// **'A league wants to add {team}. Confirm only if your team really takes part in this league.'**
  String linkRequestTextUnknownLeague(String team);

  /// Success snackbar when a picked team has no manager and the link was made at once (S98).
  ///
  /// In en, this message translates to:
  /// **'Linked. The team has no manager yet; you can invite one.'**
  String get teamLinkedNoManager;

  /// Success snackbar when the team the user manages was added to the league and linked at once (S165).
  ///
  /// In en, this message translates to:
  /// **'Team linked'**
  String get teamLinked;

  /// Button that accepts a league link request (S98).
  ///
  /// In en, this message translates to:
  /// **'Accept'**
  String get linkRequestAccept;

  /// Button that declines a league link request (S98).
  ///
  /// In en, this message translates to:
  /// **'Decline'**
  String get linkRequestDecline;

  /// Accept dialog note, shown when the league is public (S98).
  ///
  /// In en, this message translates to:
  /// **'If the league is public, your team page becomes public.'**
  String get linkRequestAcceptNote;

  /// Success snackbar after a manager accepts a league link request (S98).
  ///
  /// In en, this message translates to:
  /// **'Request accepted. The team is linked to the league.'**
  String get linkRequestAccepted;

  /// Success snackbar after a manager declines a league link request (S98).
  ///
  /// In en, this message translates to:
  /// **'Request declined.'**
  String get linkRequestDeclined;

  /// Button on the Teams tab that generates the league schedule (S32).
  ///
  /// In en, this message translates to:
  /// **'Generate schedule'**
  String get scheduleGenerate;

  /// Generate schedule button label while the schedule is being generated (S32).
  ///
  /// In en, this message translates to:
  /// **'Generating...'**
  String get scheduleGenerating;

  /// Info box and disabled-button tooltip when the league has fewer than 4 teams (S32). {count} is the current number of teams.
  ///
  /// In en, this message translates to:
  /// **'At least 4 teams are required (currently: {count}/4 teams).'**
  String scheduleMinTeams(int count);

  /// Success message after the schedule was generated (S32), as a snackbar and inline. {count} is the number of matches created.
  ///
  /// In en, this message translates to:
  /// **'Schedule generated! ({count} matches)'**
  String scheduleGenerated(int count);

  /// Title of the help dialog about how the schedule is generated, and the info button's label (S32).
  ///
  /// In en, this message translates to:
  /// **'Circle method'**
  String get scheduleInfoTitle;

  /// Body of the help dialog about the circle method used for the schedule (S32).
  ///
  /// In en, this message translates to:
  /// **'Each team plays every other team twice (home and away). Teams rotate in a circle so home/away is balanced across rounds.'**
  String get scheduleInfoBody;

  /// Schedule tab empty state: no matches exist yet (S33).
  ///
  /// In en, this message translates to:
  /// **'Schedule will be available after generating the match calendar.'**
  String get scheduleEmpty;

  /// Schedule tab filter: first day of the date range.
  ///
  /// In en, this message translates to:
  /// **'Date from'**
  String get scheduleDateFrom;

  /// Schedule tab filter: last day of the date range.
  ///
  /// In en, this message translates to:
  /// **'Date to'**
  String get scheduleDateTo;

  /// Schedule tab: the date filter hides every match.
  ///
  /// In en, this message translates to:
  /// **'No matches in the selected date range. Change the filters to display the schedule.'**
  String get scheduleNoMatchesInRange;

  /// Match status pill and legend: match not played yet.
  ///
  /// In en, this message translates to:
  /// **'Planned'**
  String get matchPlanned;

  /// Match status pill and legend: result entered.
  ///
  /// In en, this message translates to:
  /// **'Finished'**
  String get matchFinished;

  /// Match row: separator between the teams when the match has no result yet.
  ///
  /// In en, this message translates to:
  /// **'vs'**
  String get matchVs;

  /// Public match page title (app bar and browser tab).
  ///
  /// In en, this message translates to:
  /// **'Match: {home} vs {away}'**
  String matchTitle(String home, String away);

  /// Public match page: centre status of a match without a result.
  ///
  /// In en, this message translates to:
  /// **'SCHEDULED'**
  String get matchStatusScheduled;

  /// Public match page: centre status of a match with a result.
  ///
  /// In en, this message translates to:
  /// **'FINISHED'**
  String get matchStatusFinished;

  /// Public match page: link to the league page, league name and season.
  ///
  /// In en, this message translates to:
  /// **'{league} - {season}'**
  String matchLeagueLink(String league, String season);

  /// Public match page, owner only: the spectator QR code that opens the public match page (S88). Read by screen readers.
  ///
  /// In en, this message translates to:
  /// **'QR code to follow the match'**
  String get matchQrSpectatorLabel;

  /// Visible caption under the spectator QR code on the match page (S88).
  ///
  /// In en, this message translates to:
  /// **'Follow the score'**
  String get matchQrSpectatorCaption;

  /// Public match page: screen reader label of a score (final score or one set), home then away.
  ///
  /// In en, this message translates to:
  /// **'{home} to {away}'**
  String matchScoreLabel(String home, String away);

  /// Title of the schedule options dialog opened by Generate schedule.
  ///
  /// In en, this message translates to:
  /// **'Schedule options'**
  String get scheduleOptionsTitle;

  /// Label of the start date field in the schedule options dialog.
  ///
  /// In en, this message translates to:
  /// **'Start date'**
  String get scheduleStartDate;

  /// Label of the end date field in the schedule options dialog.
  ///
  /// In en, this message translates to:
  /// **'End date (optional)'**
  String get scheduleEndDate;

  /// Value of the end date field when the schedule has no end date.
  ///
  /// In en, this message translates to:
  /// **'No end date (open)'**
  String get scheduleEndDateOpen;

  /// Button that removes the end date of the schedule window.
  ///
  /// In en, this message translates to:
  /// **'Clear end date'**
  String get scheduleEndDateClear;

  /// Label of the weekday chips in the schedule options dialog.
  ///
  /// In en, this message translates to:
  /// **'Playing days'**
  String get scheduleWeekdays;

  /// Label of the first match time field in the schedule options dialog.
  ///
  /// In en, this message translates to:
  /// **'First match time'**
  String get scheduleFirstMatchTime;

  /// Label of the slot length dropdown in the schedule options dialog.
  ///
  /// In en, this message translates to:
  /// **'Minutes between matches'**
  String get scheduleSlotMinutes;

  /// One option of the slot length dropdown.
  ///
  /// In en, this message translates to:
  /// **'{minutes} min'**
  String scheduleSlotOption(int minutes);

  /// Preview of the schedule window: match and playing day counts, the busiest day and the first and last match.
  ///
  /// In en, this message translates to:
  /// **'{matches, plural, one{1 match} other{{matches} matches}} on {days, plural, one{1 day} other{{days} days}}, up to {perDay} per day, {first} - {last}'**
  String scheduleWindowPreview(
    int matches,
    int days,
    int perDay,
    String first,
    String last,
  );

  /// Error when no playing day is selected.
  ///
  /// In en, this message translates to:
  /// **'Select at least one playing day.'**
  String get scheduleWindowNoWeekdays;

  /// Error when the end date is before the start date.
  ///
  /// In en, this message translates to:
  /// **'The end date is before the start date.'**
  String get scheduleWindowEndBeforeStart;

  /// Error when no selected playing day falls within the window.
  ///
  /// In en, this message translates to:
  /// **'None of the selected playing days falls within these dates.'**
  String get scheduleWindowNoCandidateDays;

  /// Error when the first match time leaves no room for a match on a day.
  ///
  /// In en, this message translates to:
  /// **'The first match is too late for one match to fit on a day.'**
  String get scheduleWindowSlotDoesNotFit;

  /// Error when the window cannot hold all matches. minDays is the playing days needed, windowDays the playing days in the window.
  ///
  /// In en, this message translates to:
  /// **'Not enough room: {maxPerDay, plural, one{up to 1 match fits} other{up to {maxPerDay} matches fit}} per day, but {requiredPerDay} are needed. At least {minDays} playing days are needed; this window has {windowDays}.'**
  String scheduleWindowTooManyMatches(
    int maxPerDay,
    int requiredPerDay,
    int minDays,
    int windowDays,
  );

  /// Error when the start date is before today.
  ///
  /// In en, this message translates to:
  /// **'The start date cannot be in the past.'**
  String get scheduleWindowStartInPast;

  /// Conflict shown when the server-side check rejects the chosen schedule window.
  ///
  /// In en, this message translates to:
  /// **'The schedule window cannot hold all matches.'**
  String get conflictScheduleWindowInvalid;

  /// Conflict shown when a result is entered again for a match that is already finished (S35, S69). Only the league owner may correct it.
  ///
  /// In en, this message translates to:
  /// **'A result was already entered. Only the owner can correct it.'**
  String get conflictResultAlreadySubmitted;

  /// Button that opens the owner-only correction of a finished match result (S69).
  ///
  /// In en, this message translates to:
  /// **'Correct result'**
  String get correctResultAction;

  /// Label of the required reason field of the result correction (S69).
  ///
  /// In en, this message translates to:
  /// **'Reason for the correction'**
  String get correctResultReason;

  /// Validation message shown when the reason of a result correction is blank (S69).
  ///
  /// In en, this message translates to:
  /// **'Enter the reason for the correction.'**
  String get correctResultReasonRequired;

  /// Set error: the two scores are equal.
  ///
  /// In en, this message translates to:
  /// **'Scores must be different.'**
  String get setErrorEqual;

  /// Set error: the winner has fewer points than the target.
  ///
  /// In en, this message translates to:
  /// **'Winner must score at least {target} points.'**
  String setErrorBelowTarget(int target);

  /// Set error: the winner leads by less than 2 points.
  ///
  /// In en, this message translates to:
  /// **'Winner must have at least a 2-point lead.'**
  String get setErrorLead;

  /// Set error: above the target the margin must be exactly 2. The limit is the target minus one.
  ///
  /// In en, this message translates to:
  /// **'When the winning score is above {limit}, the point difference must be exactly 2.'**
  String setErrorDeuce(int limit);

  /// Match error: a set is filled after an empty set.
  ///
  /// In en, this message translates to:
  /// **'Sets must be filled sequentially without gaps.'**
  String get setErrorGap;

  /// Set error: only one score of a started set is filled.
  ///
  /// In en, this message translates to:
  /// **'Both scores must be filled.'**
  String get setErrorBothRequired;

  /// Match error: a set is filled after one team has won 3 sets.
  ///
  /// In en, this message translates to:
  /// **'No score should be entered after the match is finished.'**
  String get setErrorAfterFinished;

  /// Form error: fewer than 3 sets are filled.
  ///
  /// In en, this message translates to:
  /// **'At least 3 sets must be filled.'**
  String get matchErrorTooFew;

  /// Form error: no team has won 3 sets.
  ///
  /// In en, this message translates to:
  /// **'The match is not finished yet. One team must win 3 sets.'**
  String get matchErrorNotFinished;

  /// Form error: sets won do not add up to the sets played.
  ///
  /// In en, this message translates to:
  /// **'The number of sets won does not match the number of sets played.'**
  String get matchErrorCount;

  /// Title of the set-by-set result dialog (S36).
  ///
  /// In en, this message translates to:
  /// **'Add match result'**
  String get resultDialogTitle;

  /// Label of set row {n} (1 to 5) in the result dialog.
  ///
  /// In en, this message translates to:
  /// **'Set {n}'**
  String resultSet(int n);

  /// Live count of filled set rows in the result dialog.
  ///
  /// In en, this message translates to:
  /// **'{count} of 5 sets entered'**
  String resultSetsEntered(int count);

  /// Heading above the five set rows of the result dialog.
  ///
  /// In en, this message translates to:
  /// **'Set Scores'**
  String get resultScores;

  /// Snackbar after a match result was saved (S36).
  ///
  /// In en, this message translates to:
  /// **'Match result saved successfully!'**
  String get resultSaved;

  /// Tooltip and label of the clear button of set {n} in the result dialog.
  ///
  /// In en, this message translates to:
  /// **'Clear set {n}'**
  String resultClearSet(int n);

  /// Accessible label of the home score field of set {n}.
  ///
  /// In en, this message translates to:
  /// **'Set {n} home score'**
  String resultSetHomeScore(int n);

  /// Accessible label of the away score field of set {n}.
  ///
  /// In en, this message translates to:
  /// **'Set {n} away score'**
  String resultSetAwayScore(int n);

  /// Accessible label and tooltip of a schedule row without a result: opens the result dialog.
  ///
  /// In en, this message translates to:
  /// **'Add result'**
  String get resultActionAdd;

  /// Accessible label and tooltip of a schedule row with a result: opens the result dialog.
  ///
  /// In en, this message translates to:
  /// **'Edit result'**
  String get resultActionEdit;

  /// Info line in the result dialog when a team has won 3 sets and all set fields are locked.
  ///
  /// In en, this message translates to:
  /// **'Clear a set to edit'**
  String get resultLockedHint;

  /// Segment of the result dialog that enters the set-by-set scores (S36, S37).
  ///
  /// In en, this message translates to:
  /// **'Set by set'**
  String get resultModeSets;

  /// Segment of the result dialog that enters only the final score (sets won), without set details (S37).
  ///
  /// In en, this message translates to:
  /// **'Final score only'**
  String get resultModeFinal;

  /// Info line in the result dialog when the match already has set scores: the final-score mode is disabled (S37).
  ///
  /// In en, this message translates to:
  /// **'This match has set scores; edit them set by set.'**
  String get resultModeLocked;

  /// Heading above the six final score options in the result dialog (S37).
  ///
  /// In en, this message translates to:
  /// **'Choose the final score.'**
  String get resultFinalScoreHint;

  /// Standings table header: position column (S40).
  ///
  /// In en, this message translates to:
  /// **'#'**
  String get standingsRank;

  /// Tooltip and screen reader name of the # column of the standings table (S40).
  ///
  /// In en, this message translates to:
  /// **'Position'**
  String get standingsRankFull;

  /// Standings table header: team column (S40).
  ///
  /// In en, this message translates to:
  /// **'Team'**
  String get standingsTeam;

  /// Standings table header: matches played (S40). Keep it short.
  ///
  /// In en, this message translates to:
  /// **'M'**
  String get standingsPlayed;

  /// Tooltip and screen reader name of the M column (S40).
  ///
  /// In en, this message translates to:
  /// **'Matches'**
  String get standingsPlayedFull;

  /// Standings table header: matches won (S40). Keep it short.
  ///
  /// In en, this message translates to:
  /// **'W'**
  String get standingsWins;

  /// Tooltip and screen reader name of the W column (S40).
  ///
  /// In en, this message translates to:
  /// **'Wins'**
  String get standingsWinsFull;

  /// Standings table header: matches lost (S40). Keep it short.
  ///
  /// In en, this message translates to:
  /// **'L'**
  String get standingsLosses;

  /// Tooltip and screen reader name of the L column (S40).
  ///
  /// In en, this message translates to:
  /// **'Losses'**
  String get standingsLossesFull;

  /// Standings table header: points (S40). Keep it short.
  ///
  /// In en, this message translates to:
  /// **'Pts'**
  String get standingsPoints;

  /// Tooltip and screen reader name of the Pts column (S40).
  ///
  /// In en, this message translates to:
  /// **'Points'**
  String get standingsPointsFull;

  /// Standings table header: sets won (S40). Keep it short.
  ///
  /// In en, this message translates to:
  /// **'SW'**
  String get standingsSetsWon;

  /// Tooltip and screen reader name of the SW column (S40).
  ///
  /// In en, this message translates to:
  /// **'Sets won'**
  String get standingsSetsWonFull;

  /// Standings table header: sets lost (S40). Keep it short.
  ///
  /// In en, this message translates to:
  /// **'SL'**
  String get standingsSetsLost;

  /// Tooltip and screen reader name of the SL column (S40).
  ///
  /// In en, this message translates to:
  /// **'Sets lost'**
  String get standingsSetsLostFull;

  /// Screen reader announcement (live region) once the standings table has loaded (S40). {count} is the number of teams.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, one{Standings loaded. 1 team displayed.} other{Standings loaded. {count} teams displayed.}}'**
  String standingsLoaded(int count);

  /// Standings tab empty state, also announced to screen readers (S40): the league has no teams.
  ///
  /// In en, this message translates to:
  /// **'No standings data available'**
  String get standingsEmpty;

  /// Muted notice above the standings table when finished matches were left out because their final score is not a legal result (S40). {count} is the number of skipped matches.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, one{One result was ignored because its score is not valid.} other{{count} results were ignored because their scores are not valid.}}'**
  String standingsSkippedNotice(int count);

  /// Public league page (S45), shown to the league owner only: link to the league page in the admin area.
  ///
  /// In en, this message translates to:
  /// **'Open in admin'**
  String get publicLeagueOpenAdmin;

  /// Public league page (S45): label that says the page cannot be changed.
  ///
  /// In en, this message translates to:
  /// **'Read-only view'**
  String get publicLeagueReadOnly;

  /// Visibility badge: league is public (S87).
  ///
  /// In en, this message translates to:
  /// **'Public'**
  String get leagueVisibilityPublic;

  /// Visibility badge: league is private (S87).
  ///
  /// In en, this message translates to:
  /// **'Private'**
  String get leagueVisibilityPrivate;

  /// Label of the public league switch on the dashboard card and the league page (S87).
  ///
  /// In en, this message translates to:
  /// **'Public league (visible to everyone)'**
  String get leagueVisibilityToggleLabel;

  /// Hint under the public league switch on the league page (S87).
  ///
  /// In en, this message translates to:
  /// **'Anyone with the link can see standings, schedule and matches.'**
  String get leagueVisibilityToggleHint;

  /// Success snackbar after a league was made public (S87).
  ///
  /// In en, this message translates to:
  /// **'League is now public.'**
  String get leagueVisibilityMadePublic;

  /// Success snackbar after a league was made private (S87).
  ///
  /// In en, this message translates to:
  /// **'League is now private.'**
  String get leagueVisibilityMadePrivate;

  /// Title of the confirmation dialog before a league is made public (S87).
  ///
  /// In en, this message translates to:
  /// **'Make this league public?'**
  String get leagueVisibilityConfirmTitle;

  /// Body of the confirmation dialog before a league is made public (S87).
  ///
  /// In en, this message translates to:
  /// **'Anyone with the link will be able to see the league, its standings, schedule and matches.'**
  String get leagueVisibilityConfirmBody;

  /// Conflict shown when a live match action is refused because of the match state (S86).
  ///
  /// In en, this message translates to:
  /// **'This match has already started.'**
  String get conflictMatchAlreadyStarted;

  /// Conflict shown when a live match action is refused because of the match state (S86).
  ///
  /// In en, this message translates to:
  /// **'This match is not live.'**
  String get conflictMatchNotStarted;

  /// Conflict shown when a live match action is refused because of the match state (S86).
  ///
  /// In en, this message translates to:
  /// **'This match has already finished.'**
  String get conflictMatchFinished;

  /// Match page, owner: the referee QR code (S86) that VolleyRef scans. Read by screen readers and shown under the code.
  ///
  /// In en, this message translates to:
  /// **'QR code for the referee (VolleyRef)'**
  String get matchRefereeQrLabel;

  /// Match page, owner, scheduled match: button that creates a one-time referee code (S86).
  ///
  /// In en, this message translates to:
  /// **'Show referee QR'**
  String get matchRefereeQrShow;

  /// Match page, owner: when the referee code stops working. {time} is a local clock time (S86).
  ///
  /// In en, this message translates to:
  /// **'The code expires at {time}'**
  String matchRefereeQrExpires(String time);

  /// Match page, owner: shown in place of the referee code once the match has started (S86).
  ///
  /// In en, this message translates to:
  /// **'The match has started, the referee code is no longer needed'**
  String get matchRefereeQrStarted;

  /// Match page centre: status of a match that a referee started and has not finished (S86).
  ///
  /// In en, this message translates to:
  /// **'Live'**
  String get matchStatusLive;

  /// Match page, live match: the set in play (S86).
  ///
  /// In en, this message translates to:
  /// **'Set {number}'**
  String matchLiveSet(int number);

  /// Match page, live match: a referee has started the match (S86).
  ///
  /// In en, this message translates to:
  /// **'Referee assigned'**
  String get matchLiveRefereeAssigned;

  /// Match page: the referee flagged statistics as available (S86).
  ///
  /// In en, this message translates to:
  /// **'Statistics available'**
  String get matchStatsAvailable;

  /// Match page, owner: button and dialog title that undo a mistaken start (S86).
  ///
  /// In en, this message translates to:
  /// **'Cancel live match'**
  String get matchAbortLive;

  /// Match page, owner: body of the confirmation dialog before a live match is cancelled (S86).
  ///
  /// In en, this message translates to:
  /// **'Return this match to scheduled? Live data is removed.'**
  String get matchAbortLiveConfirm;

  /// Owner, public league page and match page: button that copies the public link to the clipboard (S115).
  ///
  /// In en, this message translates to:
  /// **'Copy link'**
  String get shareCopyLink;

  /// League page, owner, public league (S166): the one Share button; opens the dialog with Copy link, the QR code, Download QR and Print QR.
  ///
  /// In en, this message translates to:
  /// **'Share'**
  String get shareLeague;

  /// Teams tab (S166): tooltip and accessible name of the overflow menu of a team row.
  ///
  /// In en, this message translates to:
  /// **'Team actions'**
  String get teamActions;

  /// Snackbar after the public link was copied to the clipboard (S115).
  ///
  /// In en, this message translates to:
  /// **'Link copied'**
  String get linkCopied;

  /// Snackbar and dialog text when the clipboard write failed; the dialog shows the link selectable (S115).
  ///
  /// In en, this message translates to:
  /// **'Could not copy. Select the link below.'**
  String get linkCopyFailed;

  /// League page, owner, private league: hint in place of the copy link button; points to the visibility switch (S115).
  ///
  /// In en, this message translates to:
  /// **'This league is private. Make it public to share a link.'**
  String get leagueShareHintPrivate;

  /// Match page, owner, private league: hint in place of the copy link button (S115).
  ///
  /// In en, this message translates to:
  /// **'The league is private, so the match page cannot be shared.'**
  String get matchShareHintPrivate;

  /// League page, owner, public league (S118): opens the dialog with the league QR code.
  ///
  /// In en, this message translates to:
  /// **'Display QR'**
  String get qrShow;

  /// QR dialog (S118): closes the dialog.
  ///
  /// In en, this message translates to:
  /// **'Close'**
  String get qrClose;

  /// QR code actions (S116), owner only, web: saves the code as a PNG file.
  ///
  /// In en, this message translates to:
  /// **'Download QR'**
  String get qrDownload;

  /// QR code actions (S116), owner only, web: opens the print dialog for a print-only layout of the code.
  ///
  /// In en, this message translates to:
  /// **'Print QR'**
  String get qrPrint;

  /// Snackbar when the PNG could not be saved (S116).
  ///
  /// In en, this message translates to:
  /// **'Could not save the file.'**
  String get qrDownloadFailed;

  /// Snackbar when the print layout could not be opened (S116).
  ///
  /// In en, this message translates to:
  /// **'Printing is not available here.'**
  String get qrPrintUnavailable;

  /// League page, owner, public league: the league QR code that opens the public league page (S116). Read by screen readers.
  ///
  /// In en, this message translates to:
  /// **'QR code of the league page'**
  String get leagueQrLabel;

  /// League page, owner: caption under the league QR code and on the printed or downloaded PNG (S116).
  ///
  /// In en, this message translates to:
  /// **'Follow the league'**
  String get leagueQrCaption;

  /// League page tab with the members and their roles (S123). Shown to the owner and admins.
  ///
  /// In en, this message translates to:
  /// **'Members'**
  String get membersTab;

  /// Members tab (owner): button and dialog title to add an existing account to the league.
  ///
  /// In en, this message translates to:
  /// **'Add member'**
  String get membersAdd;

  /// Add member dialog: label of the e-mail field.
  ///
  /// In en, this message translates to:
  /// **'E-mail of an existing account'**
  String get membersAddEmail;

  /// Add member dialog: label of the role choice (admin or viewer).
  ///
  /// In en, this message translates to:
  /// **'Role'**
  String get membersAddRole;

  /// Members tab (owner): menu item and confirm button that remove a member from the league.
  ///
  /// In en, this message translates to:
  /// **'Remove'**
  String get membersRemove;

  /// Members tab: confirmation text before a member is removed.
  ///
  /// In en, this message translates to:
  /// **'Remove this person from the league?'**
  String get membersRemoveConfirm;

  /// Non-owner member: action that removes the member's own membership (S123). Placed only where a member can reach the league.
  ///
  /// In en, this message translates to:
  /// **'Leave league'**
  String get membersLeave;

  /// Members tab: shown when the owner is the only member.
  ///
  /// In en, this message translates to:
  /// **'Only you so far.'**
  String get membersEmpty;

  /// Members tab: name of a member whose profile has no name.
  ///
  /// In en, this message translates to:
  /// **'Unnamed member'**
  String get membersUnnamed;

  /// Members tab (owner): tooltip and semantics label of the menu button on a member row.
  ///
  /// In en, this message translates to:
  /// **'Member actions'**
  String get membersRowActions;

  /// Add member: the e-mail does not match a confirmed account (S122 userNotFound).
  ///
  /// In en, this message translates to:
  /// **'No account with this address.'**
  String get memberUserNotFound;

  /// Add member: the person is already in the league (S122 alreadyMember).
  ///
  /// In en, this message translates to:
  /// **'This person is already a member.'**
  String get memberAlreadyMember;

  /// Add member: the owner added too many members in the last hour (S122 rateLimited).
  ///
  /// In en, this message translates to:
  /// **'Too many attempts. Try again later.'**
  String get memberRateLimited;

  /// Role name: the league owner (badge).
  ///
  /// In en, this message translates to:
  /// **'Owner'**
  String get roleOwner;

  /// Role name: admin (badge, row menu, role choice).
  ///
  /// In en, this message translates to:
  /// **'Admin'**
  String get roleAdmin;

  /// Role name: viewer (badge, row menu, role choice).
  ///
  /// In en, this message translates to:
  /// **'Viewer'**
  String get roleViewer;

  /// Accept invitation page: heading.
  ///
  /// In en, this message translates to:
  /// **'League invitation'**
  String get invitationTitle;

  /// Accept invitation page: text shown while the invitation is accepted.
  ///
  /// In en, this message translates to:
  /// **'Joining the league in SMYLE-volley...'**
  String get invitationAccepting;

  /// Accept invitation page: the link matches no invitation (also an empty link).
  ///
  /// In en, this message translates to:
  /// **'This invitation link is not valid.'**
  String get invitationInvalid;

  /// Accept invitation page: an owner or admin cancelled the invitation.
  ///
  /// In en, this message translates to:
  /// **'This invitation was cancelled by the league.'**
  String get invitationRevoked;

  /// Accept invitation page: the invitation was accepted before.
  ///
  /// In en, this message translates to:
  /// **'This invitation has already been used.'**
  String get invitationAlreadyAccepted;

  /// Accept invitation page: the invitation passed its expiry date.
  ///
  /// In en, this message translates to:
  /// **'This invitation has expired. Ask the league for a new one.'**
  String get invitationExpired;

  /// Accept invitation page: the signed-in account has another e-mail address than the invitation.
  ///
  /// In en, this message translates to:
  /// **'This invitation was sent to another e-mail address. Sign out and sign in with the address that received it.'**
  String get invitationEmailMismatch;

  /// Accept invitation page: button on a result screen that opens the dashboard.
  ///
  /// In en, this message translates to:
  /// **'Go to dashboard'**
  String get invitationGoToDashboard;

  /// Register page, check inbox state, when the sign-up came from an invitation link: the link must be opened again after confirmation.
  ///
  /// In en, this message translates to:
  /// **'After you confirm your address, open the invitation link in your e-mail again.'**
  String get registerInvitationHint;

  /// Members tab (owner): button and dialog title to invite a person by e-mail (S61).
  ///
  /// In en, this message translates to:
  /// **'Invite'**
  String get membersInvite;

  /// Invite dialog: what happens after sending (S61).
  ///
  /// In en, this message translates to:
  /// **'We e-mail a link to this address. The link joins SMYLE-volley with the role you choose and expires after seven days.'**
  String get membersInviteHint;

  /// Invite dialog: the address field label (S61).
  ///
  /// In en, this message translates to:
  /// **'E-mail address'**
  String get membersInviteEmail;

  /// Invite dialog: submit button (S61).
  ///
  /// In en, this message translates to:
  /// **'Send invitation'**
  String get inviteSend;

  /// Snackbar after an invitation was created (S61).
  ///
  /// In en, this message translates to:
  /// **'Invitation sent.'**
  String get inviteSent;

  /// Refusal when a pending invitation exists for the address (S61).
  ///
  /// In en, this message translates to:
  /// **'An invitation to this address is already waiting for an answer.'**
  String get inviteDuplicatePending;

  /// Team link refusal: the league entry is linked already (S98).
  ///
  /// In en, this message translates to:
  /// **'This team is already linked to a team profile.'**
  String get appErrorTeamAlreadyLinked;

  /// Team link refusal: a request for the entry is pending (S98).
  ///
  /// In en, this message translates to:
  /// **'A link request for this team is already waiting for an answer.'**
  String get appErrorLinkRequestPending;

  /// Team link refusal: the request is no longer pending (S98).
  ///
  /// In en, this message translates to:
  /// **'This link request has already been answered.'**
  String get appErrorLinkRequestNotPending;

  /// Team link refusal: unlink of an entry that is not linked (S98).
  ///
  /// In en, this message translates to:
  /// **'This team is not linked to a team profile.'**
  String get appErrorTeamNotLinked;

  /// Team link refusal: the team profile to link was deleted (S98).
  ///
  /// In en, this message translates to:
  /// **'This team profile no longer exists.'**
  String get appErrorTeamProfileNotFound;

  /// Members tab: heading of the pending invitations list (S61).
  ///
  /// In en, this message translates to:
  /// **'Pending invitations'**
  String get invitePendingTitle;

  /// Members tab: empty pending list (S61).
  ///
  /// In en, this message translates to:
  /// **'No pending invitations.'**
  String get invitePendingEmpty;

  /// Pending invitation row: expiry day, formatted for the locale (S61).
  ///
  /// In en, this message translates to:
  /// **'Valid until {date}'**
  String inviteValidUntil(String date);

  /// Pending invitation row: the link has expired (S61).
  ///
  /// In en, this message translates to:
  /// **'Expired'**
  String get inviteExpired;

  /// Pending invitation row: revoke action and its tooltip (S61).
  ///
  /// In en, this message translates to:
  /// **'Revoke'**
  String get inviteRevoke;

  /// Confirm dialog before a revoke (S61).
  ///
  /// In en, this message translates to:
  /// **'Revoke this invitation? The link will stop working.'**
  String get inviteRevokeConfirm;

  /// Snackbar after a revoke (S61).
  ///
  /// In en, this message translates to:
  /// **'Invitation revoked.'**
  String get inviteRevoked;

  /// Conflict shown when the start date is changed in a league that is no longer PLANNED (S132).
  ///
  /// In en, this message translates to:
  /// **'The start date can only be changed before the league starts.'**
  String get conflictStartDateLocked;

  /// Tooltip and label of the icon button that opens the start date dialog (S132). Shown only while the league is PLANNED.
  ///
  /// In en, this message translates to:
  /// **'Change start date'**
  String get leagueStartDateEdit;

  /// Title of the dialog that changes the start date of a PLANNED league (S132).
  ///
  /// In en, this message translates to:
  /// **'Change start date'**
  String get startDateDialogTitle;

  /// One-line hint in the start date dialog (S132): changing the date does not move generated matches.
  ///
  /// In en, this message translates to:
  /// **'Matches already in the schedule keep their own dates.'**
  String get startDateDialogHint;

  /// Snackbar after the start date of a league was changed (S132).
  ///
  /// In en, this message translates to:
  /// **'Start date saved.'**
  String get startDateSaved;

  /// Notice in the league header while a PLANNED league waits for its start conditions (S132). {minTeams} is the team minimum (4).
  ///
  /// In en, this message translates to:
  /// **'Start date reached. The league starts when it has at least {minTeams} teams and a schedule.'**
  String startNoticeTitle(int minTeams);

  /// Line of the waiting notice: how many teams the league has, against the minimum (S132).
  ///
  /// In en, this message translates to:
  /// **'Teams: {count} of {minTeams}'**
  String startNoticeTeams(int count, int minTeams);

  /// Line of the waiting notice: the league has no schedule yet (S132).
  ///
  /// In en, this message translates to:
  /// **'Schedule: missing'**
  String get startNoticeScheduleMissing;

  /// Line of the waiting notice: the league has a schedule (S132).
  ///
  /// In en, this message translates to:
  /// **'Schedule: ready'**
  String get startNoticeScheduleReady;

  /// Title of the My teams page (S97).
  ///
  /// In en, this message translates to:
  /// **'My teams'**
  String get myTeamsTitle;

  /// Counter of the teams a manager has against the limit (S97).
  ///
  /// In en, this message translates to:
  /// **'{count} of {limit} teams'**
  String myTeamsCounter(int count, int limit);

  /// My teams: the account has no team owner role, so no create action (S138, decision 0023).
  ///
  /// In en, this message translates to:
  /// **'Creating teams needs the team owner role. Ask the administrator.'**
  String get myTeamsNoTeamOwnerRole;

  /// Message when the server refuses a new team at the limit (S97).
  ///
  /// In en, this message translates to:
  /// **'You have reached the team limit.'**
  String get myTeamsLimitReached;

  /// Empty state of My teams (S97).
  ///
  /// In en, this message translates to:
  /// **'You do not manage any team yet.'**
  String get myTeamsEmpty;

  /// Shown when a manager who is not the owner tries to delete a team (S97).
  ///
  /// In en, this message translates to:
  /// **'Only the owner can delete this team.'**
  String get myTeamsNotOwner;

  /// Shown when the only owner of a team tries to leave it (S97).
  ///
  /// In en, this message translates to:
  /// **'The last owner cannot leave the team.'**
  String get myTeamsLastOwner;

  /// Button and dialog title to create a team profile (S97).
  ///
  /// In en, this message translates to:
  /// **'Create team'**
  String get teamCreate;

  /// Label of the team name field (S97).
  ///
  /// In en, this message translates to:
  /// **'Team name'**
  String get teamNameLabel;

  /// Label of the optional city field (S97).
  ///
  /// In en, this message translates to:
  /// **'City (optional)'**
  String get teamCityLabel;

  /// Label of the team description field (S97).
  ///
  /// In en, this message translates to:
  /// **'Description'**
  String get teamDescriptionLabel;

  /// Hint under the team description (S97).
  ///
  /// In en, this message translates to:
  /// **'Do not include other people\'s personal data.'**
  String get teamDescriptionHint;

  /// Declaration checkbox required to create a team (S97).
  ///
  /// In en, this message translates to:
  /// **'I represent this team and may publish its data.'**
  String get teamDeclarationCheckbox;

  /// Heading of the players section of the roster (S97).
  ///
  /// In en, this message translates to:
  /// **'Players'**
  String get teamRosterPlayers;

  /// Heading of the staff section of the roster (S97).
  ///
  /// In en, this message translates to:
  /// **'Staff'**
  String get teamRosterStaff;

  /// Button to add a person to the roster (S97).
  ///
  /// In en, this message translates to:
  /// **'Add person'**
  String get teamPersonAdd;

  /// Title of the add person dialog (S97).
  ///
  /// In en, this message translates to:
  /// **'Add person'**
  String get teamPersonAddTitle;

  /// Title of the edit person dialog (S97).
  ///
  /// In en, this message translates to:
  /// **'Edit person'**
  String get teamPersonEditTitle;

  /// Heading of the team details section (S97).
  ///
  /// In en, this message translates to:
  /// **'Team details'**
  String get teamDetailsTitle;

  /// Button to delete the team profile (S97).
  ///
  /// In en, this message translates to:
  /// **'Delete team'**
  String get teamDeleteAction;

  /// Success snackbar after a team was created (S97).
  ///
  /// In en, this message translates to:
  /// **'Team created.'**
  String get teamCreated;

  /// Success snackbar after the team details were saved (S97).
  ///
  /// In en, this message translates to:
  /// **'Team saved.'**
  String get teamSaved;

  /// Success snackbar after a team profile was deleted (S97).
  ///
  /// In en, this message translates to:
  /// **'Team deleted.'**
  String get teamProfileDeleted;

  /// Success snackbar after a person was saved (S97).
  ///
  /// In en, this message translates to:
  /// **'Person saved.'**
  String get personSaved;

  /// Success snackbar after a person was deleted (S97).
  ///
  /// In en, this message translates to:
  /// **'Person deleted.'**
  String get personDeleted;

  /// Label of the first name field (S97).
  ///
  /// In en, this message translates to:
  /// **'First name'**
  String get personFirstName;

  /// Label of the last name field (S97).
  ///
  /// In en, this message translates to:
  /// **'Last name'**
  String get personLastName;

  /// Label of the optional nickname field (S97).
  ///
  /// In en, this message translates to:
  /// **'Nickname (optional)'**
  String get personAlias;

  /// Label of the optional height field (S97).
  ///
  /// In en, this message translates to:
  /// **'Height in cm (optional)'**
  String get personHeight;

  /// Label of the optional gender field (S97).
  ///
  /// In en, this message translates to:
  /// **'Gender (optional)'**
  String get personGender;

  /// Gender option (S97).
  ///
  /// In en, this message translates to:
  /// **'Female'**
  String get personGenderFemale;

  /// Gender option (S97).
  ///
  /// In en, this message translates to:
  /// **'Male'**
  String get personGenderMale;

  /// Gender option (S97).
  ///
  /// In en, this message translates to:
  /// **'Other'**
  String get personGenderOther;

  /// Label of the optional age field; the form stores only the birth year (S97).
  ///
  /// In en, this message translates to:
  /// **'Age (optional)'**
  String get personAge;

  /// Checkbox: the person is a minor (S97).
  ///
  /// In en, this message translates to:
  /// **'Minor'**
  String get personIsMinor;

  /// Hint shown when the age makes the person a minor (S97).
  ///
  /// In en, this message translates to:
  /// **'Counts as a minor because of the age.'**
  String get personMinorByAge;

  /// Label of the roles chips (S97).
  ///
  /// In en, this message translates to:
  /// **'Roles'**
  String get personRoles;

  /// Label of the jersey number field, players only (S97).
  ///
  /// In en, this message translates to:
  /// **'Number'**
  String get personJerseyNumber;

  /// Label of the position field, players only (S97).
  ///
  /// In en, this message translates to:
  /// **'Position'**
  String get personPosition;

  /// Public display consent checkbox (S97).
  ///
  /// In en, this message translates to:
  /// **'This person agreed to show their name or nickname, height and photo publicly. Without consent only the number and position are public.'**
  String get personPublicConsent;

  /// Roster role (S97).
  ///
  /// In en, this message translates to:
  /// **'Player'**
  String get teamRolePlayer;

  /// Roster role (S97).
  ///
  /// In en, this message translates to:
  /// **'Captain'**
  String get teamRoleCaptain;

  /// Roster role (S97).
  ///
  /// In en, this message translates to:
  /// **'Head coach'**
  String get teamRoleHeadCoach;

  /// Roster role (S97).
  ///
  /// In en, this message translates to:
  /// **'Assistant coach'**
  String get teamRoleAssistantCoach;

  /// Roster role (S97).
  ///
  /// In en, this message translates to:
  /// **'Statistician'**
  String get teamRoleStatistician;

  /// Roster role (S97).
  ///
  /// In en, this message translates to:
  /// **'Physiotherapist'**
  String get teamRolePhysiotherapist;

  /// Roster role (S97).
  ///
  /// In en, this message translates to:
  /// **'Doctor'**
  String get teamRoleDoctor;

  /// Roster role (S97).
  ///
  /// In en, this message translates to:
  /// **'Team manager'**
  String get teamRoleTeamManager;

  /// Roster role (S97).
  ///
  /// In en, this message translates to:
  /// **'Board member'**
  String get teamRoleBoardMember;

  /// Roster role (S97).
  ///
  /// In en, this message translates to:
  /// **'President'**
  String get teamRolePresident;

  /// Volleyball position (S97).
  ///
  /// In en, this message translates to:
  /// **'Setter'**
  String get positionSetter;

  /// Volleyball position (S97).
  ///
  /// In en, this message translates to:
  /// **'Outside hitter'**
  String get positionOutsideHitter;

  /// Volleyball position (S97).
  ///
  /// In en, this message translates to:
  /// **'Opposite'**
  String get positionOpposite;

  /// Volleyball position (S97).
  ///
  /// In en, this message translates to:
  /// **'Middle blocker'**
  String get positionMiddleBlocker;

  /// Volleyball position (S97).
  ///
  /// In en, this message translates to:
  /// **'Libero'**
  String get positionLibero;

  /// Volleyball position (S97).
  ///
  /// In en, this message translates to:
  /// **'Defensive specialist'**
  String get positionDefensiveSpecialist;

  /// Roster error: jersey number used by another person (S97).
  ///
  /// In en, this message translates to:
  /// **'Number {number} is already taken.'**
  String rosterErrorJerseyTaken(int number);

  /// Roster error: another person is the captain (S97).
  ///
  /// In en, this message translates to:
  /// **'The team already has a captain.'**
  String get rosterErrorCaptainTaken;

  /// Roster error: player without number or position (S97).
  ///
  /// In en, this message translates to:
  /// **'A player needs a number and a position.'**
  String get rosterErrorPlayerFields;

  /// Roster error: no role chosen (S97).
  ///
  /// In en, this message translates to:
  /// **'Choose at least one role.'**
  String get rosterErrorRolesEmpty;

  /// Roster error: the team has 40 people (S97).
  ///
  /// In en, this message translates to:
  /// **'The roster is full (40 people).'**
  String get rosterErrorFull;

  /// Roster error: name missing or too long (S97).
  ///
  /// In en, this message translates to:
  /// **'First and last name are required (60 and 80 characters at most).'**
  String get rosterErrorNames;

  /// Roster error: nickname length (S97).
  ///
  /// In en, this message translates to:
  /// **'A nickname has 1 to 40 characters.'**
  String get rosterErrorAlias;

  /// Roster error: height out of range (S97).
  ///
  /// In en, this message translates to:
  /// **'Height is 100 to 250 cm.'**
  String get rosterErrorHeight;

  /// Roster error: birth year out of range (S97).
  ///
  /// In en, this message translates to:
  /// **'Enter a valid age.'**
  String get rosterErrorBirthYear;

  /// Roster error: jersey number out of range (S97).
  ///
  /// In en, this message translates to:
  /// **'The number is 0 to 99.'**
  String get rosterErrorJerseyRange;

  /// Roster error: captain without the player role (S97).
  ///
  /// In en, this message translates to:
  /// **'Only a player can be captain.'**
  String get rosterErrorCaptainNeedsPlayer;

  /// Roster error: a rule without its own message (S97).
  ///
  /// In en, this message translates to:
  /// **'Check the marked fields.'**
  String get rosterErrorInvalid;

  /// Confirm question before a team profile is deleted (S97).
  ///
  /// In en, this message translates to:
  /// **'Delete this team with its roster? League entries keep their name.'**
  String get teamDeleteConfirm;

  /// Confirm question before a person is deleted (S97).
  ///
  /// In en, this message translates to:
  /// **'Delete this person and all their data?'**
  String get personDeleteConfirm;

  /// Link to the GameGrid privacy policy page: version footer, register page and team editor (S101).
  ///
  /// In en, this message translates to:
  /// **'Privacy policy'**
  String get privacyPolicyLink;

  /// Text above the privacy policy link on the register page (S101).
  ///
  /// In en, this message translates to:
  /// **'By creating an account you accept the privacy policy.'**
  String get registerPolicyNotice;

  /// Notice in the team editor: the manager enters data of people without accounts (S101).
  ///
  /// In en, this message translates to:
  /// **'You enter data of other people. Inform them and follow the privacy policy.'**
  String get teamDataNotice;

  /// Title of the account deletion page (S134).
  ///
  /// In en, this message translates to:
  /// **'Delete account'**
  String get deleteAccountTitle;

  /// Explanation on the account deletion page (S134). Names the products and the league hand-over.
  ///
  /// In en, this message translates to:
  /// **'Your account and sign-in are removed for every SMYLE product, VolleyRef included. Leagues you own go to the archive account. Results and audit records stay, without your name. This cannot be undone.'**
  String get deleteAccountExplanation;

  /// Label of the password field on the account deletion page (S134).
  ///
  /// In en, this message translates to:
  /// **'Current password'**
  String get deleteAccountPasswordLabel;

  /// Checkbox the user ticks before the deletion button is enabled (S134).
  ///
  /// In en, this message translates to:
  /// **'I understand that deleting the account cannot be undone.'**
  String get deleteAccountConfirmCheckbox;

  /// Button that deletes the account (S134).
  ///
  /// In en, this message translates to:
  /// **'Delete account'**
  String get deleteAccountSubmit;

  /// Field error of the account deletion page when the password is wrong (S134).
  ///
  /// In en, this message translates to:
  /// **'The password is incorrect. Nothing was deleted.'**
  String get deleteAccountWrongPassword;

  /// Banner of the account deletion page after too many attempts (S134).
  ///
  /// In en, this message translates to:
  /// **'Too many attempts. Try again in a few minutes.'**
  String get deleteAccountRateLimited;

  /// Message on the landing page after an account deletion (S134).
  ///
  /// In en, this message translates to:
  /// **'Your account was deleted.'**
  String get deleteAccountDone;

  /// Second message on the landing page after a deletion started from a client app (S134). {client} is the brand name, not translated.
  ///
  /// In en, this message translates to:
  /// **'You can close this page; {client} signs you out the next time you open it.'**
  String deleteAccountDoneClient(String client);

  /// Entry on the profile page that opens the account deletion page (S134).
  ///
  /// In en, this message translates to:
  /// **'Delete account'**
  String get profileDeleteAccount;

  /// Assign referee: the owner or an admin picks the referee of the match (S64).
  ///
  /// In en, this message translates to:
  /// **'Assign referee'**
  String get refereeAssign;

  /// Referee picker: removes the active referee of the match (S64).
  ///
  /// In en, this message translates to:
  /// **'Remove referee'**
  String get refereeUnassign;

  /// Referee picker: the favourites of the league, listed first (S64, S105).
  ///
  /// In en, this message translates to:
  /// **'Favourite referees'**
  String get refereeFavourites;

  /// Referee picker: the search field hint (S64). Name prefix of 3 or more letters, or an exact e-mail.
  ///
  /// In en, this message translates to:
  /// **'Type at least 3 letters or an email'**
  String get refereeSearchHint;

  /// Referee avatar, pending assignment: greyed out, also the screen reader label (S64).
  ///
  /// In en, this message translates to:
  /// **'Waiting for confirmation'**
  String get refereePending;

  /// Referee avatar, confirmed assignment: screen reader label (S64).
  ///
  /// In en, this message translates to:
  /// **'Confirmed'**
  String get refereeConfirmed;

  /// Referee chip: the referee declined the match (S64).
  ///
  /// In en, this message translates to:
  /// **'Declined'**
  String get refereeDeclined;

  /// Referee chip: no answer before the match start, the assignment expired (S64).
  ///
  /// In en, this message translates to:
  /// **'No answer'**
  String get refereeExpired;

  /// Referee picker: the database refused to assign a user without the referee role (S64).
  ///
  /// In en, this message translates to:
  /// **'This person has not turned on the referee role.'**
  String get refereeNotAReferee;

  /// Profile: the account holds the referee role (S138).
  ///
  /// In en, this message translates to:
  /// **'You are a referee.'**
  String get profileRefereeHeld;

  /// Profile: the account does not hold the referee role; only the administrator grants it (S138).
  ///
  /// In en, this message translates to:
  /// **'You are not a referee. The administrator grants this role.'**
  String get profileRefereeNotHeld;

  /// Profile: button and dialog title that withdraw the referee role (S138).
  ///
  /// In en, this message translates to:
  /// **'Withdraw referee role'**
  String get profileRefereeWithdraw;

  /// Profile: confirmation before the referee role is withdrawn; open assignments are declined (S138).
  ///
  /// In en, this message translates to:
  /// **'Withdraw the referee role? Your open assignments will be declined. Only the administrator can give it back.'**
  String get profileRefereeWithdrawConfirm;

  /// Referee picker: star button tooltip and label to add the referee to the league favourites (S64, extra key, see the spec Backtrack).
  ///
  /// In en, this message translates to:
  /// **'Add to favourites'**
  String get refereeFavouriteAdd;

  /// Referee picker: star button tooltip and label to remove the referee from the league favourites (S64, extra key, see the spec Backtrack).
  ///
  /// In en, this message translates to:
  /// **'Remove from favourites'**
  String get refereeFavouriteRemove;

  /// Referee picker: the search with 3 or more characters found nobody (S64, extra key, see the spec Backtrack).
  ///
  /// In en, this message translates to:
  /// **'No referees found'**
  String get refereeNoResults;

  /// Title of the My refereeing page and its menu entry (S106).
  ///
  /// In en, this message translates to:
  /// **'My refereeing'**
  String get myRefereeingTitle;

  /// My refereeing: section of matches waiting for the referee's answer (S106).
  ///
  /// In en, this message translates to:
  /// **'Waiting for your answer'**
  String get myRefereeingPending;

  /// My refereeing: section of matches the referee has confirmed (S106).
  ///
  /// In en, this message translates to:
  /// **'Confirmed matches'**
  String get myRefereeingConfirmed;

  /// My refereeing: button that accepts a pending match (S106).
  ///
  /// In en, this message translates to:
  /// **'Confirm'**
  String get myRefereeingConfirm;

  /// My refereeing: button that declines a pending match; also the confirm button of the withdraw dialog (S106).
  ///
  /// In en, this message translates to:
  /// **'Decline'**
  String get myRefereeingDecline;

  /// My refereeing: question in the dialog before a confirmed referee withdraws (S106).
  ///
  /// In en, this message translates to:
  /// **'Withdraw from this match? The league admin will be told.'**
  String get myRefereeingWithdrawConfirm;

  /// My refereeing: empty state when the referee has no pending or confirmed match (S106).
  ///
  /// In en, this message translates to:
  /// **'No assignments.'**
  String get myRefereeingEmpty;

  /// Badge on a match with a pending referee result (S107).
  ///
  /// In en, this message translates to:
  /// **'Awaiting approval'**
  String get resultAwaitingApproval;

  /// Who sent the pending result and when (S107). time is a formatted date and time.
  ///
  /// In en, this message translates to:
  /// **'Result from referee {name}, {time}'**
  String resultProposalBy(String name, String time);

  /// Pending result whose referee has no display name (S107).
  ///
  /// In en, this message translates to:
  /// **'Result from a referee, {time}'**
  String resultProposalByUnnamed(String time);

  /// Button: the owner or admin approves the pending result (S107).
  ///
  /// In en, this message translates to:
  /// **'Approve result'**
  String get resultApprove;

  /// Button: the owner or admin rejects the pending result (S107).
  ///
  /// In en, this message translates to:
  /// **'Reject'**
  String get resultReject;

  /// Label of the optional reason field when rejecting (S107).
  ///
  /// In en, this message translates to:
  /// **'Reason (optional)'**
  String get resultRejectReason;

  /// Shown after a rejected referee result, before the result dialog opens (S107).
  ///
  /// In en, this message translates to:
  /// **'Result rejected. Enter the correct result.'**
  String get resultRejectedEnterManually;

  /// Public match page: the live score is shown, the result is not confirmed yet (S107).
  ///
  /// In en, this message translates to:
  /// **'Awaiting confirmation'**
  String get publicAwaitingConfirmation;

  /// Owner button on the match page to open the pending result (S107).
  ///
  /// In en, this message translates to:
  /// **'Review result'**
  String get resultReviewButton;

  /// Title of the approval dialog (S107).
  ///
  /// In en, this message translates to:
  /// **'Check the result'**
  String get resultApprovalTitle;

  /// Conflict: the proposal was already decided (S107).
  ///
  /// In en, this message translates to:
  /// **'This result is no longer waiting for approval.'**
  String get conflictResultNotPending;

  /// Team editor: the manager links their own account to a statistician entry (S109).
  ///
  /// In en, this message translates to:
  /// **'This is me'**
  String get staffLinkThisIsMe;

  /// Team editor: creates a single-use link for a statistician entry (S109).
  ///
  /// In en, this message translates to:
  /// **'Invite to the statistician role'**
  String get staffLinkInvite;

  /// Under the invite link and QR code (S109).
  ///
  /// In en, this message translates to:
  /// **'Send this link to the statistician. It works once and expires in 7 days.'**
  String get staffLinkInviteHint;

  /// Declaration checkbox of the statistician role, with the team name (S109). Its version is StatisticianDeclaration.version.
  ///
  /// In en, this message translates to:
  /// **'I am the statistician of {team} and will record statistics for its matches.'**
  String staffLinkDeclaration(String team);

  /// Shown when the declaration checkbox is not ticked before the link is confirmed (S109).
  ///
  /// In en, this message translates to:
  /// **'Confirm the declaration to continue.'**
  String get staffLinkDeclarationRequired;

  /// Success text after a statistician link is accepted or linked (S109).
  ///
  /// In en, this message translates to:
  /// **'You are now the statistician of {team}.'**
  String staffLinkAccepted(String team);

  /// Accept page: confirms the declaration and claims the link (S109).
  ///
  /// In en, this message translates to:
  /// **'Accept the role'**
  String get staffLinkAcceptButton;

  /// Title of the accept page of a statistician link (S109).
  ///
  /// In en, this message translates to:
  /// **'Statistician role'**
  String get staffLinkTitle;

  /// Accept page, signed out: the invitee signs in first; the token is kept (S109).
  ///
  /// In en, this message translates to:
  /// **'Sign in or create an account to accept the statistician role.'**
  String get staffLinkSignInPrompt;

  /// Accept page, signed out: opens sign-in (S109).
  ///
  /// In en, this message translates to:
  /// **'Sign in'**
  String get staffLinkSignIn;

  /// Accept page, signed out: opens registration (S109).
  ///
  /// In en, this message translates to:
  /// **'Create an account'**
  String get staffLinkRegister;

  /// Accept page: the token is unknown, used, revoked, expired or the entry is not a statistician entry (S109). One text for all causes.
  ///
  /// In en, this message translates to:
  /// **'This link is invalid or has expired. Ask the team manager for a new one.'**
  String get staffLinkInvalid;

  /// Accept page: more than 5 failed claims in 10 minutes (S109).
  ///
  /// In en, this message translates to:
  /// **'Too many failed attempts. Try again in a few minutes.'**
  String get staffLinkRateLimited;

  /// Profile: removes the statistician link and the role at once (S109).
  ///
  /// In en, this message translates to:
  /// **'Leave this role'**
  String get staffLinkLeave;

  /// Snackbar after leaving a statistician role (S109).
  ///
  /// In en, this message translates to:
  /// **'You left the statistician role of {team}.'**
  String staffLinkLeft(String team);

  /// Profile: a statistician link of a team without a manager (S109, is_active false).
  ///
  /// In en, this message translates to:
  /// **'Paused: the team has no manager.'**
  String get staffLinkPaused;

  /// Team editor: tooltip and semantics of the account icon on a linked statistician entry (S109).
  ///
  /// In en, this message translates to:
  /// **'Linked to an account'**
  String get staffLinkLinkedBadge;

  /// Profile: section with the statistician links of the signed-in user (S109).
  ///
  /// In en, this message translates to:
  /// **'My statistician roles'**
  String get profileStatisticianRoles;

  /// Profile: empty state of the statistician roles section (S109).
  ///
  /// In en, this message translates to:
  /// **'You are not the statistician of any team.'**
  String get profileStatisticianRolesEmpty;

  /// Conflict: the entry does not have the statistician role (S108, not_a_statistician_entry).
  ///
  /// In en, this message translates to:
  /// **'This person is not in the statistician role.'**
  String get appErrorStaffNotStatistician;

  /// Conflict: the entry is linked, or the account already holds an entry of this team (S108, already_linked).
  ///
  /// In en, this message translates to:
  /// **'This team already has an account for this person, or the entry is already linked.'**
  String get appErrorStaffAlreadyLinked;

  /// Conflict: the account lacks the account role the action needs (S138, decision 0023).
  ///
  /// In en, this message translates to:
  /// **'You do not have the role for this action. Ask the administrator.'**
  String get accountRoleRequired;

  /// Conflict: leave of an entry that is not linked (S108, not_linked).
  ///
  /// In en, this message translates to:
  /// **'This entry is not linked to an account.'**
  String get appErrorStaffNotLinked;

  /// Profile: confirmation text before leaving a statistician role (S109).
  ///
  /// In en, this message translates to:
  /// **'You will lose the statistician role of {team} and its access to the match statistics.'**
  String staffLinkLeaveConfirm(String team);

  /// Accept page: signed in but the link token is gone (reload, e-mail confirmation or sign-in return) (S109). Replaces the removed unnamed declaration.
  ///
  /// In en, this message translates to:
  /// **'Open the invitation link again to accept the statistician role. The link was lost when the page reloaded or you came back from sign-in.'**
  String get staffLinkOpenAgain;

  /// Team editor: title of the statistics access section (S112).
  ///
  /// In en, this message translates to:
  /// **'Statistics access'**
  String get statsAccessTitle;

  /// Team editor: what the statistics access section means (S112).
  ///
  /// In en, this message translates to:
  /// **'The team\'s managers and statisticians can always open this team\'s match statistics. Other people need to be added here.'**
  String get statsAccessExplain;

  /// Statistics access: a manager or statistician reads through their role, no grant row (S112).
  ///
  /// In en, this message translates to:
  /// **'via role'**
  String get statsAccessViaRole;

  /// Grant refused: the person is a manager or statistician, or already holds the grant (S112).
  ///
  /// In en, this message translates to:
  /// **'This person already has access through their role.'**
  String get statsAccessAlreadyHasAccess;

  /// Statistics access: opens the add dialog and confirms it (S112).
  ///
  /// In en, this message translates to:
  /// **'Add person'**
  String get statsAccessAdd;

  /// Statistics access dialog: e-mail field (S112).
  ///
  /// In en, this message translates to:
  /// **'Email of a registered user'**
  String get statsAccessEmail;

  /// Statistics access: a grant for every match of the team (S112).
  ///
  /// In en, this message translates to:
  /// **'All matches'**
  String get statsAccessScopeAll;

  /// Statistics access: a grant for one match of the team (S112).
  ///
  /// In en, this message translates to:
  /// **'One match'**
  String get statsAccessScopeMatch;

  /// Grant refused: no confirmed registered account has this address (S112).
  ///
  /// In en, this message translates to:
  /// **'No registered user with this email.'**
  String get statsAccessUserNotFound;

  /// Statistics access: removes a grant (team section and profile) (S112).
  ///
  /// In en, this message translates to:
  /// **'Remove'**
  String get statsAccessRemove;

  /// Profile section: the grants the signed-in user holds (S112).
  ///
  /// In en, this message translates to:
  /// **'Statistics I can read'**
  String get profileStatsICanRead;

  /// Statistics access: the team has no grant rows (S112).
  ///
  /// In en, this message translates to:
  /// **'Nobody else has access yet.'**
  String get statsAccessNone;

  /// Statistics access dialog: one-match scope with no match of the team's linked leagues (S112).
  ///
  /// In en, this message translates to:
  /// **'This team has no matches yet.'**
  String get statsAccessNoMatches;

  /// Profile section: the signed-in user holds no grant (S112).
  ///
  /// In en, this message translates to:
  /// **'No statistics are shared with you.'**
  String get profileStatsICanReadEmpty;

  /// Menu entry and page title of the admin panel (S143).
  ///
  /// In en, this message translates to:
  /// **'Admin panel'**
  String get adminPanel;

  /// Admin panel: Users tab.
  ///
  /// In en, this message translates to:
  /// **'Users'**
  String get adminTabUsers;

  /// Admin panel: Activity tab.
  ///
  /// In en, this message translates to:
  /// **'Activity'**
  String get adminTabActivity;

  /// Admin panel: hint of the account search field.
  ///
  /// In en, this message translates to:
  /// **'Search by e-mail or name'**
  String get adminSearchHint;

  /// Admin panel: empty search result.
  ///
  /// In en, this message translates to:
  /// **'No accounts match.'**
  String get adminNoUsers;

  /// Admin panel: button that loads the next page of a list.
  ///
  /// In en, this message translates to:
  /// **'Load more'**
  String get adminLoadMore;

  /// Admin panel: account details, the e-mail is confirmed.
  ///
  /// In en, this message translates to:
  /// **'E-mail confirmed'**
  String get adminEmailConfirmed;

  /// Admin panel: account details, the e-mail is not confirmed.
  ///
  /// In en, this message translates to:
  /// **'E-mail not confirmed'**
  String get adminEmailNotConfirmed;

  /// Admin panel: account details, registration date.
  ///
  /// In en, this message translates to:
  /// **'Registered {date}'**
  String adminCreatedAt(String date);

  /// Admin panel: account details, last sign-in date.
  ///
  /// In en, this message translates to:
  /// **'Last sign-in {date}'**
  String adminLastSignIn(String date);

  /// Admin panel: account details, the account never signed in.
  ///
  /// In en, this message translates to:
  /// **'Never signed in'**
  String get adminLastSignInNever;

  /// Admin panel: heading of the role switches.
  ///
  /// In en, this message translates to:
  /// **'Account roles'**
  String get adminRoles;

  /// Admin panel: account role organizer.
  ///
  /// In en, this message translates to:
  /// **'Organizer'**
  String get adminRoleOrganizer;

  /// Admin panel: account role team owner.
  ///
  /// In en, this message translates to:
  /// **'Team owner'**
  String get adminRoleTeamOwner;

  /// Admin panel: account role referee.
  ///
  /// In en, this message translates to:
  /// **'Referee'**
  String get adminRoleReferee;

  /// Admin panel: account role platform admin (shown, never switched).
  ///
  /// In en, this message translates to:
  /// **'Administrator'**
  String get adminRoleAdmin;

  /// Admin panel: confirmation before the referee role is revoked.
  ///
  /// In en, this message translates to:
  /// **'Revoke the referee role? The user\'s open assignments will be declined.'**
  String get adminRevokeRefereeConfirm;

  /// Admin panel: snackbar after a role was granted.
  ///
  /// In en, this message translates to:
  /// **'Role granted.'**
  String get adminRoleGranted;

  /// Admin panel: snackbar after a role was revoked.
  ///
  /// In en, this message translates to:
  /// **'Role revoked.'**
  String get adminRoleRevoked;

  /// Admin panel: empty audit log.
  ///
  /// In en, this message translates to:
  /// **'No admin activity yet.'**
  String get adminNoActivity;

  /// Admin panel: audit log line of a granted role.
  ///
  /// In en, this message translates to:
  /// **'{actor} granted {role} to {target}'**
  String adminActionRoleGranted(String actor, String role, String target);

  /// Admin panel: audit log line of a revoked role.
  ///
  /// In en, this message translates to:
  /// **'{actor} revoked {role} from {target}'**
  String adminActionRoleRevoked(String actor, String role, String target);

  /// Conflict: the admin panel cannot grant or revoke platform_admin (S143, role_not_assignable).
  ///
  /// In en, this message translates to:
  /// **'This role can only be granted in the database.'**
  String get roleNotAssignable;

  /// Admin panel: heading of the account block in the account details (S144).
  ///
  /// In en, this message translates to:
  /// **'Account'**
  String get adminAccount;

  /// Admin panel: label of the full name; also the field name in the validation messages (S144).
  ///
  /// In en, this message translates to:
  /// **'Full name'**
  String get adminFullName;

  /// Admin panel: action and dialog title to change the user's full name (S144).
  ///
  /// In en, this message translates to:
  /// **'Change name'**
  String get adminEditFullName;

  /// Admin panel: action and dialog title to change the user's e-mail (S144).
  ///
  /// In en, this message translates to:
  /// **'Change e-mail'**
  String get adminChangeEmail;

  /// Admin panel: label of the new e-mail field (S144).
  ///
  /// In en, this message translates to:
  /// **'New e-mail address'**
  String get adminNewEmail;

  /// Admin panel: note in the change e-mail dialog (S144).
  ///
  /// In en, this message translates to:
  /// **'The user is signed out on every device and signs in with the new address.'**
  String get adminChangeEmailNote;

  /// Admin panel: action and dialog title to send the user a password reset link (S144).
  ///
  /// In en, this message translates to:
  /// **'Send password reset link'**
  String get adminSendReset;

  /// Admin panel: confirmation before the reset link is sent (S144).
  ///
  /// In en, this message translates to:
  /// **'Send a password reset link to {email}?'**
  String adminSendResetConfirm(String email);

  /// Admin panel: snackbar after the reset link was sent (S144).
  ///
  /// In en, this message translates to:
  /// **'Reset link sent.'**
  String get adminResetSent;

  /// Admin panel: snackbar after the e-mail was changed (S144).
  ///
  /// In en, this message translates to:
  /// **'E-mail changed.'**
  String get adminEmailChanged;

  /// Admin panel: snackbar after the name was changed (S144).
  ///
  /// In en, this message translates to:
  /// **'Name changed.'**
  String get adminFullNameChanged;

  /// Conflict: the new e-mail belongs to another account (S144, email_taken).
  ///
  /// In en, this message translates to:
  /// **'This e-mail address is already used by another account.'**
  String get adminEmailTaken;

  /// Conflict: the new e-mail is the current one (S144, same_email).
  ///
  /// In en, this message translates to:
  /// **'This is the current address.'**
  String get adminSameEmail;

  /// Conflict: the account has no e-mail address to send the password reset link to (S144, no_email).
  ///
  /// In en, this message translates to:
  /// **'This account has no e-mail address.'**
  String get adminNoEmail;

  /// Admin panel: audit log line of a sent password reset link (S144).
  ///
  /// In en, this message translates to:
  /// **'{actor} sent a password reset link to {target}'**
  String adminActionPasswordResetSent(String actor, String target);

  /// Admin panel: audit log line of a changed e-mail (S144).
  ///
  /// In en, this message translates to:
  /// **'{actor} changed the e-mail of {target}'**
  String adminActionEmailChanged(String actor, String target);

  /// Admin panel: audit log line of a changed name (S144).
  ///
  /// In en, this message translates to:
  /// **'{actor} changed the name of {target}'**
  String adminActionFullNameChanged(String actor, String target);

  /// Bracket view: title of the last round.
  ///
  /// In en, this message translates to:
  /// **'Final'**
  String get bracketRoundFinal;

  /// Bracket view: title of the round with 4 places.
  ///
  /// In en, this message translates to:
  /// **'Semifinal'**
  String get bracketRoundSemifinal;

  /// Bracket view: title of the round with 8 places.
  ///
  /// In en, this message translates to:
  /// **'Quarterfinal'**
  String get bracketRoundQuarterfinal;

  /// Bracket view: title of a round with more than 8 places; half is count / 2; the EN text names both so that EN and PL use the same placeholder names.
  ///
  /// In en, this message translates to:
  /// **'{half, plural, other{Round of {count}}}'**
  String bracketRoundOf(int count, int half);

  /// Bracket view: title of the third place match under the final.
  ///
  /// In en, this message translates to:
  /// **'Third place match'**
  String get bracketThirdPlace;

  /// Bracket view: a first-round slot without an opponent.
  ///
  /// In en, this message translates to:
  /// **'Bye'**
  String get bracketBye;

  /// Bracket view: placeholder for the winner of an earlier match; match is its name, for example Quarterfinal 2.
  ///
  /// In en, this message translates to:
  /// **'Winner {match}'**
  String bracketWinnerOf(String match);

  /// Bracket view: placeholder for the loser of an earlier match.
  ///
  /// In en, this message translates to:
  /// **'Loser {match}'**
  String bracketLoserOf(String match);

  /// Bracket view: placeholder for a place of a group.
  ///
  /// In en, this message translates to:
  /// **'{place}. group {group}'**
  String bracketGroupPlace(int place, String group);

  /// Bracket view: placeholder for the index-th best team of a place across the groups.
  ///
  /// In en, this message translates to:
  /// **'Best {place}. place #{index}'**
  String bracketBestPlace(int place, int index);

  /// Bracket view: placeholder for a place of the league table (playoff).
  ///
  /// In en, this message translates to:
  /// **'{place}. in table'**
  String bracketTablePlace(int place);

  /// Bracket view: placeholder for a seed.
  ///
  /// In en, this message translates to:
  /// **'Seed {seed}'**
  String bracketSeed(int seed);

  /// Bracket view: short card form of a group place, for example A1 (group A, first place); the long text stays in the tooltip and the semantics label.
  ///
  /// In en, this message translates to:
  /// **'{group}{place}'**
  String bracketGroupPlaceShort(int place, String group);

  /// Bracket view: short card form of the index-th best team of a place across the groups, for example Best 3rd #2; ord is the English ordinal class of place (one for 1, 21, 31; two for 2, 22; few for 3, 23; other for 4 to 20 and the rest), computed by the caller.
  ///
  /// In en, this message translates to:
  /// **'Best {ord, select, one{{place}st} two{{place}nd} few{{place}rd} other{{place}th}} #{index}'**
  String bracketBestPlaceShort(int place, String ord, int index);

  /// Bracket view: short card form of a place of the league table (playoff), for example 5th in table; ord is the English ordinal class of place (one, two, few or other), computed by the caller.
  ///
  /// In en, this message translates to:
  /// **'{ord, select, one{{place}st} two{{place}nd} few{{place}rd} other{{place}th}} in table'**
  String bracketTablePlaceShort(int place, String ord);

  /// Bracket view: short card form of a seed.
  ///
  /// In en, this message translates to:
  /// **'Seed {seed}'**
  String bracketSeedShort(int seed);

  /// Bracket view: court of a match.
  ///
  /// In en, this message translates to:
  /// **'Court {court}'**
  String bracketCourt(String court);

  /// Badge of a match decided by walkover.
  ///
  /// In en, this message translates to:
  /// **'w.o.'**
  String get walkoverBadge;

  /// Bracket view: full name of a numbered match, for example Quarterfinal 2; round is the round title.
  ///
  /// In en, this message translates to:
  /// **'{round} {position}'**
  String bracketMatchName(String round, int position);

  /// Bracket view: short code of a match shown on the cards inside Winner/Loser placeholders, for example QF2; round is final, semifinal, quarterfinal, roundOf16, roundOf32 or roundOf64.
  ///
  /// In en, this message translates to:
  /// **'{round, select, final{F} semifinal{SF{position}} quarterfinal{QF{position}} roundOf16{R16-{position}} roundOf32{R32-{position}} roundOf64{R64-{position}} other{{position}}}'**
  String bracketMatchCode(String round, int position);

  /// Bracket view: screen reader label of one match card; round is its round name, state its state word.
  ///
  /// In en, this message translates to:
  /// **'{round} {position}: {home} {homeSets}, {away} {awaySets}, {state}'**
  String bracketNodeSemantics(
    String round,
    int position,
    String home,
    String homeSets,
    String away,
    String awaySets,
    String state,
  );
}

class _AppLocalizationsDelegate
    extends LocalizationsDelegate<AppLocalizations> {
  const _AppLocalizationsDelegate();

  @override
  Future<AppLocalizations> load(Locale locale) {
    return SynchronousFuture<AppLocalizations>(lookupAppLocalizations(locale));
  }

  @override
  bool isSupported(Locale locale) =>
      <String>['en', 'pl'].contains(locale.languageCode);

  @override
  bool shouldReload(_AppLocalizationsDelegate old) => false;
}

AppLocalizations lookupAppLocalizations(Locale locale) {
  // Lookup logic when only language code is specified.
  switch (locale.languageCode) {
    case 'en':
      return AppLocalizationsEn();
    case 'pl':
      return AppLocalizationsPl();
  }

  throw FlutterError(
    'AppLocalizations.delegate failed to load unsupported locale "$locale". This is likely '
    'an issue with the localizations generation tool. Please file an issue '
    'on GitHub with a reproducible sample app and the gen-l10n configuration '
    'that was used.',
  );
}
