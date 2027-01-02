// ignore: unused_import
import 'package:intl/intl.dart' as intl;

import 'app_localizations.dart';

// ignore_for_file: type=lint

/// The translations for Polish (`pl`).
class AppLocalizationsPl extends AppLocalizations {
  AppLocalizationsPl([String locale = 'pl']) : super(locale);

  @override
  String get appTitle => 'SMYLE-volley';

  @override
  String get loginTitle => 'Zaloguj się';

  @override
  String get loginEmail => 'E-mail';

  @override
  String get loginPassword => 'Hasło';

  @override
  String get loginSubmit => 'Zaloguj';

  @override
  String get loginInvalidCredentials => 'Nieprawidłowy e-mail lub hasło';

  @override
  String get loginForgotPassword => 'Nie pamiętasz hasła?';

  @override
  String get loginNoAccount => 'Nie masz konta? Zarejestruj się';

  @override
  String get validationEmailInvalid => 'Nieprawidłowy format e-mail';

  @override
  String get placeholderWelcome => 'Panel ligi dla amatorskiej siatkówki';

  @override
  String get placeholderNotConfigured =>
      'Supabase nie jest skonfigurowany. Przekaż SUPABASE_URL i SUPABASE_ANON_KEY przez --dart-define.';

  @override
  String get commonCancel => 'Anuluj';

  @override
  String get commonSave => 'Zapisz';

  @override
  String get commonSaving => 'Zapisywanie...';

  @override
  String get commonRetry => 'Spróbuj ponownie';

  @override
  String get commonDelete => 'Usuń';

  @override
  String get commonEdit => 'Edytuj';

  @override
  String get commonLoading => 'Ładowanie...';

  @override
  String commonRequired(String field) {
    return 'Pole $field jest wymagane';
  }

  @override
  String get commonLanguage => 'Język';

  @override
  String get routerPlaceholderBody => 'Ten ekran nie jest jeszcze gotowy.';

  @override
  String get notFoundTitle => 'Nie znaleziono strony';

  @override
  String get notFoundBody => 'Strona, której szukasz, nie istnieje.';

  @override
  String get notFoundGoHome => 'Przejdź na stronę główną';

  @override
  String get errorUnauthenticated => 'Sesja wygasła. Zaloguj się ponownie.';

  @override
  String get errorForbidden => 'Brak dostępu.';

  @override
  String get errorNotFound => 'Nie znaleziono.';

  @override
  String get errorNetwork => 'Błąd połączenia. Sprawdź internet.';

  @override
  String get offlineBanner =>
      'Brak połączenia. Pokazujemy ostatnio wczytane dane.';

  @override
  String get errorUnknown => 'Coś poszło nie tak. Spróbuj ponownie.';

  @override
  String get errorConflict =>
      'Ta zmiana koliduje z aktualnymi danymi. Odśwież i spróbuj ponownie.';

  @override
  String get conflictArchivePlanned =>
      'Nie można zarchiwizować planowanej ligi. Użyj usuwania.';

  @override
  String get conflictVersionMismatch =>
      'Liga została zmieniona gdzie indziej. Odświeżyliśmy listę, spróbuj ponownie.';

  @override
  String get conflictInvalidStatusTransition =>
      'Tej zmiany statusu nie można wykonać.';

  @override
  String get conflictDeleteStarted =>
      'Nie można usunąć trwającej lub zakończonej ligi. Zarchiwizuj ją, aby zachować historię meczów.';

  @override
  String get conflictTeamsFrozen =>
      'Drużyny są zablokowane. Liga już wystartowała.';

  @override
  String get conflictNotEnoughTeams => 'Wymagane są co najmniej 4 drużyny.';

  @override
  String get conflictTooManyTeams =>
      'Obsługiwanych jest maksymalnie 30 drużyn.';

  @override
  String get conflictScheduleStarted =>
      'Nie można ponownie wygenerować terminarza: są rozegrane mecze.';

  @override
  String get errorValidation =>
      'Część danych jest nieprawidłowa. Sprawdź formularz i spróbuj ponownie.';

  @override
  String get commonConfirm => 'Potwierdź';

  @override
  String get commonCannotUndo => 'Tej operacji nie można cofnąć.';

  @override
  String get appLogoSemantics => 'Logo SMYLE';

  @override
  String get teamAvatarSemantics => 'Logo drużyny';

  @override
  String versionFooterSemantics(String version, String env) {
    return 'Wersja $version, środowisko $env';
  }

  @override
  String get registerTitle => 'Utwórz konto';

  @override
  String get registerConfirmPassword => 'Powtórz hasło';

  @override
  String get registerSubmit => 'Zarejestruj';

  @override
  String registerCheckInbox(String email) {
    return 'Wysłaliśmy wiadomość weryfikacyjną na $email. Kliknij link, aby aktywować konto.';
  }

  @override
  String get registerGoToSignIn => 'Przejdź do logowania';

  @override
  String get registerEmailExists =>
      'Użytkownik z tym adresem e-mail już istnieje';

  @override
  String get validationPasswordMin => 'Hasło musi mieć co najmniej 8 znaków';

  @override
  String get validationPasswordsMismatch => 'Hasła nie są takie same';

  @override
  String get resetTitle => 'Resetowanie hasła';

  @override
  String get resetSubmit => 'Wyślij link';

  @override
  String get resetSent =>
      'Jeśli konto z tym adresem istnieje, wysłaliśmy link do zresetowania hasła. Link jest ważny przez 1 godzinę.';

  @override
  String get resetBackToSignIn => 'Wróć do logowania';

  @override
  String get updatePasswordTitle => 'Ustaw nowe hasło';

  @override
  String get updatePasswordNew => 'Nowe hasło';

  @override
  String get updatePasswordSubmit => 'Zmień hasło';

  @override
  String get updatePasswordDone => 'Hasło zostało zmienione';

  @override
  String get updatePasswordExpired =>
      'Link wygasł lub jest nieprawidłowy. Poproś o nowy link do resetu hasła.';

  @override
  String get authReturnToClientTitle => 'Konto jest gotowe';

  @override
  String authReturnToClientBody(String client) {
    return 'Wróć do aplikacji $client i zaloguj się.';
  }

  @override
  String get authCallbackFailed =>
      'Ten link jest nieprawidłowy lub wygasł. Spróbuj się zalogować albo poproś o nowy link.';

  @override
  String get profileTitle => 'Profil';

  @override
  String get profileAccountInfo => 'Informacje o koncie';

  @override
  String get profileUserId => 'ID użytkownika';

  @override
  String get profileChangePassword => 'Zmień hasło';

  @override
  String get profileCurrentPassword => 'Obecne hasło';

  @override
  String get profilePasswordChangedLogout =>
      'Po zmianie hasła zostaniesz wylogowany.';

  @override
  String get profilePasswordChanged => 'Hasło zostało zmienione!';

  @override
  String get profileCurrentPasswordWrong => 'Obecne hasło jest nieprawidłowe';

  @override
  String get languageSystem => 'Systemowy';

  @override
  String get languageEnglish => 'English';

  @override
  String get languagePolish => 'Polski';

  @override
  String get landingTagline =>
      'Najprostszy sposób na prowadzenie ligi siatkówki.';

  @override
  String get landingGetStarted => 'Zacznij';

  @override
  String get backButtonTooltip => 'Wstecz';

  @override
  String get topBarSignIn => 'Zaloguj';

  @override
  String get topBarSignUp => 'Rejestracja';

  @override
  String get userMenuAccount => 'Moje konto';

  @override
  String get userMenuLogout => 'Wyloguj';

  @override
  String get userMenuLoggingOut => 'Wylogowywanie...';

  @override
  String get dashboardTitle => 'Panel';

  @override
  String get dashboardCreateLeague => 'Utwórz nową ligę';

  @override
  String get dashboardSectionTeams => 'Moje drużyny';

  @override
  String get dashboardSectionLeagues => 'Moje ligi';

  @override
  String get dashboardSectionNotifications => 'Powiadomienia';

  @override
  String notificationLeagueInvitation(
    String inviter,
    String league,
    String season,
    String role,
  ) {
    return '$inviter zaprasza Cię do ligi $league ($season) jako $role.';
  }

  @override
  String get leagueInvitationDeclined => 'Zaproszenie odrzucone.';

  @override
  String get leagueInvitationUnknownInviter => 'Ktoś z ligi';

  @override
  String get invitationDeclined => 'To zaproszenie zostało już odrzucone.';

  @override
  String get invitationEmailNotConfirmed =>
      'Potwierdź adres e-mail, aby odpowiedzieć na to zaproszenie.';

  @override
  String notificationRefereeAssignment(
    String home,
    String away,
    String league,
    String date,
  ) {
    return 'Prośba o sędziowanie meczu $home - $away ($league) w dniu $date.';
  }

  @override
  String get dashboardSectionRefereeing => 'Moje sędziowanie';

  @override
  String get dashboardSectionStatistics => 'Statystyki';

  @override
  String get dashboardAllTeams => 'Wszystkie moje drużyny';

  @override
  String get dashboardAllAssignments => 'Wszystkie przydziały';

  @override
  String get dashboardNoRolesTitle => 'Nie masz jeszcze ról';

  @override
  String get dashboardNoRolesBody =>
      'Twoje konto nie ma jeszcze żadnej roli. Poproś administratora albo otwórz otrzymany link z zaproszeniem.';

  @override
  String get dashboardRefereeingEmpty =>
      'Nie masz jeszcze przydziałów sędziowskich.';

  @override
  String get dashboardStatisticsEmpty => 'Nie masz jeszcze statystyk.';

  @override
  String dashboardPlanned(int count) {
    return 'Planowane ligi ($count)';
  }

  @override
  String dashboardActive(int count) {
    return 'Trwające ligi ($count)';
  }

  @override
  String dashboardFinished(int count) {
    return 'Zakończone ligi ($count)';
  }

  @override
  String dashboardStarts(String date) {
    return 'Start: $date';
  }

  @override
  String get dashboardEmptyTitle => 'Brak lig';

  @override
  String get dashboardEmptyBody =>
      'Utwórz pierwszą ligę siatkówki. Dodasz drużyny, wygenerujesz terminarz i będziesz śledzić tabelę.';

  @override
  String get dashboardEmptyCta => 'Utwórz pierwszą ligę';

  @override
  String get statusPlanned => 'PLANOWANA';

  @override
  String get statusStarted => 'TRWA';

  @override
  String get statusFinished => 'ZAKOŃCZONA';

  @override
  String get createLeagueTitle => 'Nowa liga';

  @override
  String get createLeagueDescription =>
      'Podaj dane ligi siatkówki. Drużyny dodasz po jej utworzeniu.';

  @override
  String get createLeagueName => 'Nazwa ligi';

  @override
  String get createLeagueSeason => 'Nazwa sezonu';

  @override
  String get createLeagueStartDate => 'Data startu';

  @override
  String get createLeaguePublic => 'Liga publiczna';

  @override
  String get createLeaguePublicHint =>
      'Ligi publiczne może oglądać każdy. Ligi prywatne widzisz tylko Ty.';

  @override
  String get createLeagueSubmit => 'Utwórz ligę';

  @override
  String get createLeagueSuccess => 'Liga utworzona';

  @override
  String get validationStartDatePast =>
      'Data startu nie może być w przeszłości';

  @override
  String validationMaxLength100(String field) {
    return '$field nie może przekraczać 100 znaków';
  }

  @override
  String validationNoControlCharacters(String field) {
    return '$field nie może zawierać znaków sterujących';
  }

  @override
  String get leagueTitle => 'Liga';

  @override
  String get leagueTabTeams => 'Drużyny';

  @override
  String get leagueTabSchedule => 'Terminarz';

  @override
  String get leagueTabStandings => 'Tabela';

  @override
  String get leagueNotFound => 'Nie znaleziono ligi.';

  @override
  String get leagueBackToDashboard => 'Wróć do panelu';

  @override
  String leagueCreated(String date) {
    return 'Utworzono: $date';
  }

  @override
  String leagueStartDate(String date) {
    return 'Data startu: $date';
  }

  @override
  String leagueFinished(String date) {
    return 'Zakończono: $date';
  }

  @override
  String get deleteLeagueTitle => 'Usuń ligę';

  @override
  String deleteLeagueQuestion(String name) {
    return 'Czy na pewno usunąć ligę \"$name\"?';
  }

  @override
  String get deleteLeagueWarning =>
      'Wszystkie powiązane dane (drużyny, mecze, wyniki) zostaną trwale usunięte.';

  @override
  String deleteLeagueDone(String name) {
    return 'Liga \"$name\" została usunięta';
  }

  @override
  String get deleteLeagueFailed => 'Nie udało się usunąć';

  @override
  String get archiveLeagueTitle => 'Archiwizuj ligę';

  @override
  String get archiveLeagueBody =>
      'Archiwizacja ukrywa ligę w panelu, ale zachowuje drużyny, mecze i wyniki.';

  @override
  String archiveLeagueDone(String name) {
    return 'Liga \"$name\" została zarchiwizowana';
  }

  @override
  String get commonArchive => 'Archiwizuj';

  @override
  String get teamsAdd => 'Dodaj drużynę';

  @override
  String get teamsEmpty => 'Brak drużyn. Dodaj pierwszą, aby zacząć.';

  @override
  String get teamDialogAddTitle => 'Nowa drużyna';

  @override
  String get teamDialogEditTitle => 'Edytuj drużynę';

  @override
  String get teamName => 'Nazwa drużyny';

  @override
  String get teamLogoUrl => 'Logo (URL)';

  @override
  String get teamNameRequired => 'Nazwa drużyny jest wymagana';

  @override
  String get teamNameTooLong => 'Nazwa drużyny nie może przekraczać 100 znaków';

  @override
  String get teamAlreadyExists => 'Drużyna już istnieje';

  @override
  String get teamAdded => 'Drużyna dodana!';

  @override
  String get teamUpdated => 'Drużyna zaktualizowana!';

  @override
  String get validationLogoUrl => 'Logo musi być poprawnym adresem URL';

  @override
  String get teamDeleteTitle => 'Usuń drużynę';

  @override
  String teamDeleteQuestion(String name) {
    return 'Czy na pewno usunąć drużynę \"$name\"?';
  }

  @override
  String get teamDeleteNote => 'Drużyna zostanie trwale usunięta.';

  @override
  String get teamDeleted => 'Drużyna usunięta!';

  @override
  String get teamSearchHint =>
      'Wpisz co najmniej 3 litery, aby znaleźć drużynę';

  @override
  String teamSearchNewTeam(String name) {
    return 'Dodaj „$name” jako nową drużynę';
  }

  @override
  String get teamLinkedBadge => 'Powiązana drużyna';

  @override
  String get teamLinkPendingBadge => 'Czeka na menedżera drużyny';

  @override
  String get teamLinkRevoke => 'Anuluj prośbę';

  @override
  String get teamUnlink => 'Odłącz drużynę';

  @override
  String get teamUnlinkNote =>
      'Wpis zostaje w lidze, ale nie jest już powiązany z drużyną.';

  @override
  String get teamUnlinked => 'Drużyna odłączona.';

  @override
  String get teamLinkRevoked => 'Prośba anulowana.';

  @override
  String teamLinkRevokeRemoveConfirm(String team) {
    return 'Anulować zaproszenie i usunąć $team z ligi?';
  }

  @override
  String get teamLinkRevokedRemoved =>
      'Zaproszenie anulowane, drużyna usunięta z ligi.';

  @override
  String get teamLinkDeclinedNote =>
      'Właściciel drużyny odmówił udziału. Drużyna zostanie usunięta po utworzeniu terminarza lub starcie ligi.';

  @override
  String get teamLinkRenew => 'Ponów zaproszenie';

  @override
  String get teamLinkRenewed => 'Zaproszenie wysłane ponownie.';

  @override
  String get linkRequestsTitle => 'Prośby lig';

  @override
  String linkRequestText(String league, String season, String team) {
    return '$league ($season) chce dodać drużynę $team. Potwierdź tylko, jeśli Twoja drużyna naprawdę gra w tej lidze.';
  }

  @override
  String linkRequestTextUnknownLeague(String team) {
    return 'Liga chce dodać drużynę $team. Potwierdź tylko, jeśli Twoja drużyna naprawdę gra w tej lidze.';
  }

  @override
  String get teamLinkedNoManager =>
      'Powiązano. Drużyna nie ma jeszcze menedżera; możesz go zaprosić.';

  @override
  String get teamLinked => 'Drużyna połączona';

  @override
  String get linkRequestAccept => 'Akceptuj';

  @override
  String get linkRequestDecline => 'Odrzuć';

  @override
  String get linkRequestAcceptNote =>
      'Jeśli liga jest publiczna, strona drużyny stanie się publiczna.';

  @override
  String get linkRequestAccepted =>
      'Prośba zaakceptowana. Drużyna jest powiązana z ligą.';

  @override
  String get linkRequestDeclined => 'Prośba odrzucona.';

  @override
  String get scheduleGenerate => 'Generuj terminarz';

  @override
  String get scheduleGenerating => 'Generowanie...';

  @override
  String scheduleMinTeams(int count) {
    return 'Wymagane są co najmniej 4 drużyny (obecnie: $count/4).';
  }

  @override
  String scheduleGenerated(int count) {
    return 'Terminarz wygenerowany! ($count meczów)';
  }

  @override
  String get scheduleInfoTitle => 'Metoda kołowa';

  @override
  String get scheduleInfoBody =>
      'Każda drużyna gra z każdą inną dwa razy (dom i wyjazd). Drużyny rotują w kole, aby równomiernie rozkładać mecze u siebie i na wyjeździe.';

  @override
  String get scheduleEmpty =>
      'Terminarz będzie dostępny po wygenerowaniu kalendarza meczów.';

  @override
  String get scheduleDateFrom => 'Data od';

  @override
  String get scheduleDateTo => 'Data do';

  @override
  String get scheduleNoMatchesInRange =>
      'Brak meczów w wybranym zakresie dat. Zmień filtry.';

  @override
  String get matchPlanned => 'Zaplanowany';

  @override
  String get matchFinished => 'Zakończony';

  @override
  String get matchVs => 'vs';

  @override
  String matchTitle(String home, String away) {
    return 'Mecz: $home - $away';
  }

  @override
  String get matchStatusScheduled => 'ZAPLANOWANY';

  @override
  String get matchStatusFinished => 'ZAKOŃCZONY';

  @override
  String matchLeagueLink(String league, String season) {
    return '$league - $season';
  }

  @override
  String get matchQrSpectatorLabel => 'Kod QR do śledzenia meczu';

  @override
  String get matchQrSpectatorCaption => 'Śledź wynik';

  @override
  String matchScoreLabel(String home, String away) {
    return '$home do $away';
  }

  @override
  String get scheduleOptionsTitle => 'Opcje terminarza';

  @override
  String get scheduleStartDate => 'Data początku';

  @override
  String get scheduleEndDate => 'Data końca (opcjonalnie)';

  @override
  String get scheduleEndDateOpen => 'Bez daty końca (otwarty)';

  @override
  String get scheduleEndDateClear => 'Usuń datę końca';

  @override
  String get scheduleWeekdays => 'Dni gry';

  @override
  String get scheduleFirstMatchTime => 'Godzina pierwszego meczu';

  @override
  String get scheduleSlotMinutes => 'Minut między meczami';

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
      other: '$matches meczu',
      many: '$matches meczów',
      few: '$matches mecze',
      one: '1 mecz',
    );
    String _temp1 = intl.Intl.pluralLogic(
      days,
      locale: localeName,
      other: '$days dnia gry',
      many: '$days dniach gry',
      few: '$days dniach gry',
      one: '1 dniu gry',
    );
    return '$_temp0 w $_temp1, najwięcej $perDay dziennie, $first - $last';
  }

  @override
  String get scheduleWindowNoWeekdays => 'Wybierz co najmniej jeden dzień gry.';

  @override
  String get scheduleWindowEndBeforeStart =>
      'Data końca jest wcześniejsza niż data początku.';

  @override
  String get scheduleWindowNoCandidateDays =>
      'Żaden z wybranych dni gry nie przypada w tym przedziale dat.';

  @override
  String get scheduleWindowSlotDoesNotFit =>
      'Pierwszy mecz zaczyna się zbyt późno, żeby w ciągu doby zmieścił się choćby jeden mecz.';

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
      other: 'najwyżej $maxPerDay meczu',
      many: 'najwyżej $maxPerDay meczów',
      few: 'najwyżej $maxPerDay mecze',
      one: 'najwyżej 1 mecz',
    );
    return 'Za mało miejsca: w ciągu dnia mieści się $_temp0, a potrzeba $requiredPerDay. Potrzeba co najmniej $minDays dni gry, a ten przedział ma $windowDays.';
  }

  @override
  String get scheduleWindowStartInPast =>
      'Data początku nie może być w przeszłości.';

  @override
  String get conflictScheduleWindowInvalid =>
      'Wybrany termin nie mieści wszystkich meczów.';

  @override
  String get conflictResultAlreadySubmitted =>
      'Wynik został już wprowadzony. Poprawić go może tylko właściciel.';

  @override
  String get correctResultAction => 'Popraw wynik';

  @override
  String get correctResultReason => 'Powód korekty';

  @override
  String get correctResultReasonRequired => 'Podaj powód korekty.';

  @override
  String get setErrorEqual => 'Wyniki muszą się różnić.';

  @override
  String setErrorBelowTarget(int target) {
    return 'Zwycięzca musi zdobyć co najmniej $target punktów.';
  }

  @override
  String get setErrorLead =>
      'Zwycięzca musi mieć co najmniej 2 punkty przewagi.';

  @override
  String setErrorDeuce(int limit) {
    return 'Gdy zwycięski wynik jest powyżej $limit, różnica musi wynosić dokładnie 2.';
  }

  @override
  String get setErrorGap => 'Sety należy wypełniać po kolei, bez przerw.';

  @override
  String get setErrorBothRequired => 'Oba wyniki muszą być wypełnione.';

  @override
  String get setErrorAfterFinished =>
      'Nie wpisuj wyników po zakończeniu meczu.';

  @override
  String get matchErrorTooFew => 'Wypełnij co najmniej 3 sety.';

  @override
  String get matchErrorNotFinished =>
      'Mecz nie jest zakończony. Jedna drużyna musi wygrać 3 sety.';

  @override
  String get matchErrorCount =>
      'Liczba wygranych setów nie zgadza się z liczbą rozegranych.';

  @override
  String get resultDialogTitle => 'Dodaj wynik meczu';

  @override
  String resultSet(int n) {
    return 'Set $n';
  }

  @override
  String resultSetsEntered(int count) {
    return 'Wpisano $count z 5 setów';
  }

  @override
  String get resultScores => 'Wyniki setów';

  @override
  String get resultSaved => 'Wynik meczu zapisany!';

  @override
  String resultClearSet(int n) {
    return 'Wyczyść set $n';
  }

  @override
  String resultSetHomeScore(int n) {
    return 'Set $n, wynik gospodarzy';
  }

  @override
  String resultSetAwayScore(int n) {
    return 'Set $n, wynik gości';
  }

  @override
  String get resultActionAdd => 'Dodaj wynik';

  @override
  String get resultActionEdit => 'Edytuj wynik';

  @override
  String get resultLockedHint => 'Wyczyść set, aby edytować';

  @override
  String get resultModeSets => 'Set po secie';

  @override
  String get resultModeFinal => 'Tylko wynik końcowy';

  @override
  String get resultModeLocked =>
      'Ten mecz ma wyniki setów; edytuj je set po secie.';

  @override
  String get resultFinalScoreHint => 'Wybierz wynik końcowy.';

  @override
  String get standingsRank => '#';

  @override
  String get standingsRankFull => 'Miejsce';

  @override
  String get standingsTeam => 'Drużyna';

  @override
  String get standingsPlayed => 'M';

  @override
  String get standingsPlayedFull => 'Mecze';

  @override
  String get standingsWins => 'Z';

  @override
  String get standingsWinsFull => 'Zwycięstwa';

  @override
  String get standingsLosses => 'P';

  @override
  String get standingsLossesFull => 'Porażki';

  @override
  String get standingsPoints => 'Pkt';

  @override
  String get standingsPointsFull => 'Punkty';

  @override
  String get standingsSetsWon => 'SW';

  @override
  String get standingsSetsWonFull => 'Wygrane sety';

  @override
  String get standingsSetsLost => 'SP';

  @override
  String get standingsSetsLostFull => 'Przegrane sety';

  @override
  String standingsLoaded(int count) {
    return 'Tabela załadowana. Liczba drużyn: $count.';
  }

  @override
  String get standingsEmpty => 'Brak danych tabeli';

  @override
  String standingsSkippedNotice(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Pominięto $count meczów z nieprawidłowym wynikiem.',
      many: 'Pominięto $count meczów z nieprawidłowym wynikiem.',
      few: 'Pominięto $count mecze z nieprawidłowym wynikiem.',
      one: 'Pominięto 1 mecz z nieprawidłowym wynikiem.',
    );
    return '$_temp0';
  }

  @override
  String get publicLeagueOpenAdmin => 'Otwórz w panelu';

  @override
  String get publicLeagueReadOnly => 'Widok tylko do odczytu';

  @override
  String get leagueVisibilityPublic => 'Publiczna';

  @override
  String get leagueVisibilityPrivate => 'Prywatna';

  @override
  String get leagueVisibilityToggleLabel =>
      'Liga publiczna (widoczna dla wszystkich)';

  @override
  String get leagueVisibilityToggleHint =>
      'Każdy z linkiem zobaczy tabelę, terminarz i mecze.';

  @override
  String get leagueVisibilityMadePublic => 'Liga jest teraz publiczna.';

  @override
  String get leagueVisibilityMadePrivate => 'Liga jest teraz prywatna.';

  @override
  String get leagueVisibilityConfirmTitle => 'Upublicznić ligę?';

  @override
  String get leagueVisibilityConfirmBody =>
      'Każdy z linkiem zobaczy ligę, jej tabelę, terminarz i mecze.';

  @override
  String get conflictMatchAlreadyStarted => 'Ten mecz już się rozpoczął.';

  @override
  String get conflictMatchNotStarted => 'Ten mecz nie jest na żywo.';

  @override
  String get conflictMatchFinished => 'Ten mecz już się zakończył.';

  @override
  String get matchRefereeQrLabel => 'Kod QR dla sędziego (VolleyRef)';

  @override
  String get matchRefereeQrShow => 'Pokaż kod QR sędziego';

  @override
  String matchRefereeQrExpires(String time) {
    return 'Kod wygasa o $time';
  }

  @override
  String get matchRefereeQrStarted =>
      'Mecz się rozpoczął, kod sędziego nie jest już potrzebny';

  @override
  String get matchStatusLive => 'Na żywo';

  @override
  String matchLiveSet(int number) {
    return 'Set $number';
  }

  @override
  String get matchLiveRefereeAssigned => 'Sędzia przypisany';

  @override
  String get matchStatsAvailable => 'Statystyki dostępne';

  @override
  String get matchAbortLive => 'Anuluj mecz na żywo';

  @override
  String get matchAbortLiveConfirm =>
      'Przywrócić mecz do zaplanowanych? Dane na żywo zostaną usunięte.';

  @override
  String get shareCopyLink => 'Kopiuj link';

  @override
  String get shareLeague => 'Udostępnij';

  @override
  String get teamActions => 'Akcje drużyny';

  @override
  String get linkCopied => 'Skopiowano link';

  @override
  String get linkCopyFailed => 'Nie udało się skopiować. Zaznacz link poniżej.';

  @override
  String get leagueShareHintPrivate =>
      'Ta liga jest prywatna. Ustaw ją jako publiczną, aby udostępnić link.';

  @override
  String get matchShareHintPrivate =>
      'Liga jest prywatna, więc strony meczu nie można udostępnić.';

  @override
  String get qrShow => 'Pokaż QR';

  @override
  String get qrClose => 'Zamknij';

  @override
  String get qrDownload => 'Pobierz QR';

  @override
  String get qrPrint => 'Drukuj QR';

  @override
  String get qrDownloadFailed => 'Nie udało się zapisać pliku.';

  @override
  String get qrPrintUnavailable => 'Drukowanie nie jest tu dostępne.';

  @override
  String get leagueQrLabel => 'Kod QR strony ligi';

  @override
  String get leagueQrCaption => 'Śledź ligę';

  @override
  String get membersTab => 'Członkowie';

  @override
  String get membersAdd => 'Dodaj członka';

  @override
  String get membersAddEmail => 'E-mail istniejącego konta';

  @override
  String get membersAddRole => 'Rola';

  @override
  String get membersRemove => 'Usuń';

  @override
  String get membersRemoveConfirm => 'Usunąć tę osobę z ligi?';

  @override
  String get membersLeave => 'Opuść ligę';

  @override
  String get membersEmpty => 'Na razie tylko Ty.';

  @override
  String get membersUnnamed => 'Członek bez nazwy';

  @override
  String get membersRowActions => 'Działania członka';

  @override
  String get memberUserNotFound => 'Nie ma konta z tym adresem.';

  @override
  String get memberAlreadyMember => 'Ta osoba już jest członkiem.';

  @override
  String get memberRateLimited => 'Zbyt wiele prób. Spróbuj później.';

  @override
  String get roleOwner => 'Właściciel';

  @override
  String get roleAdmin => 'Administrator';

  @override
  String get roleViewer => 'Obserwator';

  @override
  String get invitationTitle => 'Zaproszenie do ligi';

  @override
  String get invitationAccepting => 'Dołączamy do ligi w SMYLE-volley...';

  @override
  String get invitationInvalid => 'Ten link z zaproszeniem jest nieprawidłowy.';

  @override
  String get invitationRevoked => 'Zaproszenie zostało anulowane przez ligę.';

  @override
  String get invitationAlreadyAccepted =>
      'To zaproszenie zostało już wykorzystane.';

  @override
  String get invitationExpired => 'Zaproszenie wygasło. Poproś ligę o nowe.';

  @override
  String get invitationEmailMismatch =>
      'Zaproszenie wysłano na inny adres e-mail. Wyloguj się i zaloguj adresem, na który przyszło zaproszenie.';

  @override
  String get invitationGoToDashboard => 'Przejdź do pulpitu';

  @override
  String get registerInvitationHint =>
      'Po potwierdzeniu adresu otwórz ponownie link z zaproszenia z wiadomości e-mail.';

  @override
  String get membersInvite => 'Zaproś';

  @override
  String get membersInviteHint =>
      'Wyślemy link na ten adres. Link dołącza do SMYLE-volley z wybraną rolą i wygasa po siedmiu dniach.';

  @override
  String get membersInviteEmail => 'Adres e-mail';

  @override
  String get inviteSend => 'Wyślij zaproszenie';

  @override
  String get inviteSent => 'Zaproszenie wysłane.';

  @override
  String get inviteDuplicatePending => 'Na ten adres czeka już zaproszenie.';

  @override
  String get appErrorTeamAlreadyLinked =>
      'Ta drużyna jest już powiązana z profilem drużyny.';

  @override
  String get appErrorLinkRequestPending =>
      'Prośba o powiązanie tej drużyny czeka już na odpowiedź.';

  @override
  String get appErrorLinkRequestNotPending =>
      'Na tę prośbę o powiązanie już odpowiedziano.';

  @override
  String get appErrorTeamNotLinked =>
      'Ta drużyna nie jest powiązana z profilem drużyny.';

  @override
  String get appErrorTeamProfileNotFound =>
      'Ten profil drużyny już nie istnieje.';

  @override
  String get invitePendingTitle => 'Oczekujące zaproszenia';

  @override
  String get invitePendingEmpty => 'Brak oczekujących zaproszeń.';

  @override
  String inviteValidUntil(String date) {
    return 'Ważne do $date';
  }

  @override
  String get inviteExpired => 'Wygasło';

  @override
  String get inviteRevoke => 'Cofnij';

  @override
  String get inviteRevokeConfirm =>
      'Cofnąć to zaproszenie? Link przestanie działać.';

  @override
  String get inviteRevoked => 'Zaproszenie cofnięte.';

  @override
  String get conflictStartDateLocked =>
      'Datę startu można zmienić tylko przed startem ligi.';

  @override
  String get leagueStartDateEdit => 'Zmień datę startu';

  @override
  String get startDateDialogTitle => 'Zmiana daty startu';

  @override
  String get startDateDialogHint =>
      'Mecze już wpisane w terminarz zachowują swoje daty.';

  @override
  String get startDateSaved => 'Zapisano datę startu.';

  @override
  String startNoticeTitle(int minTeams) {
    return 'Nadeszła data startu. Liga wystartuje, gdy będzie miała co najmniej $minTeams drużyny i terminarz.';
  }

  @override
  String startNoticeTeams(int count, int minTeams) {
    return 'Drużyny: $count z $minTeams';
  }

  @override
  String get startNoticeScheduleMissing => 'Terminarz: brak';

  @override
  String get startNoticeScheduleReady => 'Terminarz: gotowy';

  @override
  String get myTeamsTitle => 'Moje drużyny';

  @override
  String myTeamsCounter(int count, int limit) {
    return '$count z $limit drużyn';
  }

  @override
  String get myTeamsNoTeamOwnerRole =>
      'Tworzenie drużyn wymaga roli właściciela drużyny. Poproś administratora.';

  @override
  String get myTeamsLimitReached => 'Osiągnięto limit drużyn.';

  @override
  String get myTeamsEmpty => 'Nie zarządzasz jeszcze żadną drużyną.';

  @override
  String get myTeamsNotOwner => 'Tylko właściciel może usunąć tę drużynę.';

  @override
  String get myTeamsLastOwner => 'Ostatni właściciel nie może opuścić drużyny.';

  @override
  String get teamCreate => 'Utwórz drużynę';

  @override
  String get teamNameLabel => 'Nazwa drużyny';

  @override
  String get teamCityLabel => 'Miasto (opcjonalnie)';

  @override
  String get teamDescriptionLabel => 'Opis';

  @override
  String get teamDescriptionHint => 'Nie wpisuj danych osobowych innych osób.';

  @override
  String get teamDeclarationCheckbox =>
      'Reprezentuję tę drużynę i mogę publikować jej dane.';

  @override
  String get teamRosterPlayers => 'Zawodnicy';

  @override
  String get teamRosterStaff => 'Sztab';

  @override
  String get teamPersonAdd => 'Dodaj osobę';

  @override
  String get teamPersonAddTitle => 'Dodaj osobę';

  @override
  String get teamPersonEditTitle => 'Edytuj osobę';

  @override
  String get teamDetailsTitle => 'Szczegóły drużyny';

  @override
  String get teamDeleteAction => 'Usuń drużynę';

  @override
  String get teamCreated => 'Drużyna utworzona.';

  @override
  String get teamSaved => 'Drużyna zapisana.';

  @override
  String get teamProfileDeleted => 'Drużyna usunięta.';

  @override
  String get personSaved => 'Osoba zapisana.';

  @override
  String get personDeleted => 'Osoba usunięta.';

  @override
  String get personFirstName => 'Imię';

  @override
  String get personLastName => 'Nazwisko';

  @override
  String get personAlias => 'Pseudonim (opcjonalnie)';

  @override
  String get personHeight => 'Wzrost w cm (opcjonalnie)';

  @override
  String get personGender => 'Płeć (opcjonalnie)';

  @override
  String get personGenderFemale => 'Kobieta';

  @override
  String get personGenderMale => 'Mężczyzna';

  @override
  String get personGenderOther => 'Inna';

  @override
  String get personAge => 'Wiek (opcjonalnie)';

  @override
  String get personIsMinor => 'Osoba niepełnoletnia';

  @override
  String get personMinorByAge =>
      'Traktowana jako niepełnoletnia ze względu na wiek.';

  @override
  String get personRoles => 'Role';

  @override
  String get personJerseyNumber => 'Numer';

  @override
  String get personPosition => 'Pozycja';

  @override
  String get personPublicConsent =>
      'Ta osoba zgodziła się na publiczne pokazanie imienia i nazwiska lub pseudonimu, wzrostu i zdjęcia. Bez zgody publiczne są tylko numer i pozycja.';

  @override
  String get teamRolePlayer => 'Zawodnik';

  @override
  String get teamRoleCaptain => 'Kapitan';

  @override
  String get teamRoleHeadCoach => 'Pierwszy trener';

  @override
  String get teamRoleAssistantCoach => 'Asystent trenera';

  @override
  String get teamRoleStatistician => 'Statystyk';

  @override
  String get teamRolePhysiotherapist => 'Fizjoterapeuta';

  @override
  String get teamRoleDoctor => 'Lekarz';

  @override
  String get teamRoleTeamManager => 'Kierownik drużyny';

  @override
  String get teamRoleBoardMember => 'Członek zarządu';

  @override
  String get teamRolePresident => 'Prezes';

  @override
  String get positionSetter => 'Rozgrywający';

  @override
  String get positionOutsideHitter => 'Przyjmujący';

  @override
  String get positionOpposite => 'Atakujący';

  @override
  String get positionMiddleBlocker => 'Środkowy';

  @override
  String get positionLibero => 'Libero';

  @override
  String get positionDefensiveSpecialist => 'Zawodnik defensywny';

  @override
  String rosterErrorJerseyTaken(int number) {
    return 'Numer $number jest już zajęty.';
  }

  @override
  String get rosterErrorCaptainTaken => 'Drużyna ma już kapitana.';

  @override
  String get rosterErrorPlayerFields => 'Zawodnik musi mieć numer i pozycję.';

  @override
  String get rosterErrorRolesEmpty => 'Wybierz co najmniej jedną rolę.';

  @override
  String get rosterErrorFull => 'Skład jest pełny (40 osób).';

  @override
  String get rosterErrorNames =>
      'Imię i nazwisko są wymagane (najwyżej 60 i 80 znaków).';

  @override
  String get rosterErrorAlias => 'Pseudonim ma od 1 do 40 znaków.';

  @override
  String get rosterErrorHeight => 'Wzrost to od 100 do 250 cm.';

  @override
  String get rosterErrorBirthYear => 'Podaj prawidłowy wiek.';

  @override
  String get rosterErrorJerseyRange => 'Numer to od 0 do 99.';

  @override
  String get rosterErrorCaptainNeedsPlayer =>
      'Kapitanem może być tylko zawodnik.';

  @override
  String get rosterErrorInvalid => 'Sprawdź zaznaczone pola.';

  @override
  String get teamDeleteConfirm =>
      'Usunąć drużynę wraz ze składem? Wpisy w ligach zachowają nazwę.';

  @override
  String get personDeleteConfirm => 'Usunąć tę osobę i wszystkie jej dane?';

  @override
  String get privacyPolicyLink => 'Polityka prywatności';

  @override
  String get registerPolicyNotice =>
      'Zakładając konto, akceptujesz politykę prywatności.';

  @override
  String get teamDataNotice =>
      'Wprowadzasz dane innych osób. Poinformuj je i stosuj się do polityki prywatności.';

  @override
  String get deleteAccountTitle => 'Usuwanie konta';

  @override
  String get deleteAccountExplanation =>
      'Konto i logowanie zostaną usunięte we wszystkich produktach SMYLE, także w VolleyRef. Ligi, których jesteś właścicielem, przejdą na konto archiwum. Wyniki i wpisy w dzienniku zmian zostaną bez nazwiska. Tej operacji nie da się cofnąć.';

  @override
  String get deleteAccountPasswordLabel => 'Obecne hasło';

  @override
  String get deleteAccountConfirmCheckbox =>
      'Rozumiem, że usunięcia konta nie da się cofnąć.';

  @override
  String get deleteAccountSubmit => 'Usuń konto';

  @override
  String get deleteAccountWrongPassword =>
      'Hasło jest nieprawidłowe. Nic nie zostało usunięte.';

  @override
  String get deleteAccountRateLimited =>
      'Zbyt wiele prób. Spróbuj ponownie za kilka minut.';

  @override
  String get deleteAccountDone => 'Konto zostało usunięte.';

  @override
  String deleteAccountDoneClient(String client) {
    return 'Możesz zamknąć tę stronę. $client wyloguje Cię przy następnym otwarciu.';
  }

  @override
  String get profileDeleteAccount => 'Usuń konto';

  @override
  String get refereeAssign => 'Przypisz sędziego';

  @override
  String get refereeUnassign => 'Usuń sędziego';

  @override
  String get refereeFavourites => 'Ulubieni sędziowie';

  @override
  String get refereeSearchHint => 'Wpisz co najmniej 3 litery lub e-mail';

  @override
  String get refereePending => 'Czeka na potwierdzenie';

  @override
  String get refereeConfirmed => 'Potwierdzony';

  @override
  String get refereeDeclined => 'Odmówił';

  @override
  String get refereeExpired => 'Brak odpowiedzi';

  @override
  String get refereeNotAReferee => 'Ta osoba nie włączyła roli sędziego.';

  @override
  String get profileRefereeHeld => 'Jesteś sędzią.';

  @override
  String get profileRefereeNotHeld =>
      'Nie jesteś sędzią. Tę rolę nadaje administrator.';

  @override
  String get profileRefereeWithdraw => 'Zrezygnuj z roli sędziego';

  @override
  String get profileRefereeWithdrawConfirm =>
      'Zrezygnować z roli sędziego? Twoje otwarte przydziały zostaną odrzucone. Przywrócić ją może tylko administrator.';

  @override
  String get refereeFavouriteAdd => 'Dodaj do ulubionych';

  @override
  String get refereeFavouriteRemove => 'Usuń z ulubionych';

  @override
  String get refereeNoResults => 'Nie znaleziono sędziów';

  @override
  String get myRefereeingTitle => 'Moje sędziowanie';

  @override
  String get myRefereeingPending => 'Czekają na Twoją odpowiedź';

  @override
  String get myRefereeingConfirmed => 'Potwierdzone mecze';

  @override
  String get myRefereeingConfirm => 'Potwierdź';

  @override
  String get myRefereeingDecline => 'Odmów';

  @override
  String get myRefereeingWithdrawConfirm =>
      'Zrezygnować z tego meczu? Administrator ligi zostanie powiadomiony.';

  @override
  String get myRefereeingEmpty => 'Brak przypisań.';

  @override
  String get resultAwaitingApproval => 'Czeka na zatwierdzenie';

  @override
  String resultProposalBy(String name, String time) {
    return 'Wynik od sędziego $name, $time';
  }

  @override
  String resultProposalByUnnamed(String time) {
    return 'Wynik od sędziego, $time';
  }

  @override
  String get resultApprove => 'Zatwierdź wynik';

  @override
  String get resultReject => 'Odrzuć';

  @override
  String get resultRejectReason => 'Powód (opcjonalnie)';

  @override
  String get resultRejectedEnterManually =>
      'Wynik odrzucony. Wpisz poprawny wynik.';

  @override
  String get publicAwaitingConfirmation => 'Czeka na potwierdzenie';

  @override
  String get resultReviewButton => 'Sprawdź wynik';

  @override
  String get resultApprovalTitle => 'Sprawdź wynik';

  @override
  String get conflictResultNotPending =>
      'Ten wynik nie czeka już na zatwierdzenie.';

  @override
  String get staffLinkThisIsMe => 'To ja';

  @override
  String get staffLinkInvite => 'Zaproś do roli statystyka';

  @override
  String get staffLinkInviteHint =>
      'Wyślij ten link statystykowi. Działa raz i wygasa po 7 dniach.';

  @override
  String staffLinkDeclaration(String team) {
    return 'Jestem statystykiem drużyny $team i będę prowadzić statystyki jej meczów.';
  }

  @override
  String get staffLinkDeclarationRequired =>
      'Potwierdź oświadczenie, aby kontynuować.';

  @override
  String staffLinkAccepted(String team) {
    return 'Jesteś teraz statystykiem drużyny $team.';
  }

  @override
  String get staffLinkAcceptButton => 'Przyjmij rolę';

  @override
  String get staffLinkTitle => 'Rola statystyka';

  @override
  String get staffLinkSignInPrompt =>
      'Zaloguj się lub utwórz konto, aby przyjąć rolę statystyka.';

  @override
  String get staffLinkSignIn => 'Zaloguj się';

  @override
  String get staffLinkRegister => 'Utwórz konto';

  @override
  String get staffLinkInvalid =>
      'Ten link jest nieprawidłowy lub wygasł. Poproś managera drużyny o nowy.';

  @override
  String get staffLinkRateLimited =>
      'Zbyt wiele nieudanych prób. Spróbuj ponownie za kilka minut.';

  @override
  String get staffLinkLeave => 'Zrezygnuj z tej roli';

  @override
  String staffLinkLeft(String team) {
    return 'Zrezygnowano z roli statystyka drużyny $team.';
  }

  @override
  String get staffLinkPaused => 'Wstrzymana: drużyna nie ma managera.';

  @override
  String get staffLinkLinkedBadge => 'Połączono z kontem';

  @override
  String get profileStatisticianRoles => 'Moje role statystyka';

  @override
  String get profileStatisticianRolesEmpty =>
      'Nie jesteś statystykiem żadnej drużyny.';

  @override
  String get appErrorStaffNotStatistician => 'Ta osoba nie ma roli statystyka.';

  @override
  String get appErrorStaffAlreadyLinked =>
      'Ta drużyna ma już konto dla tej osoby, albo wpis jest już połączony.';

  @override
  String get accountRoleRequired =>
      'Nie masz roli potrzebnej do tej akcji. Poproś administratora.';

  @override
  String get appErrorStaffNotLinked => 'Ten wpis nie jest połączony z kontem.';

  @override
  String staffLinkLeaveConfirm(String team) {
    return 'Stracisz rolę statystyka drużyny $team i dostęp do statystyk meczów.';
  }

  @override
  String get staffLinkOpenAgain =>
      'Otwórz ponownie link z zaproszeniem, aby przyjąć rolę statystyka. Link zgubił się przy przeładowaniu strony albo powrocie z logowania.';

  @override
  String get statsAccessTitle => 'Dostęp do statystyk';

  @override
  String get statsAccessExplain =>
      'Menedżerowie i statystycy drużyny zawsze mogą otwierać statystyki jej meczów. Inne osoby trzeba dodać tutaj.';

  @override
  String get statsAccessViaRole => 'z racji roli';

  @override
  String get statsAccessAlreadyHasAccess =>
      'Ta osoba ma już dostęp z racji swojej roli.';

  @override
  String get statsAccessAdd => 'Dodaj osobę';

  @override
  String get statsAccessEmail => 'E-mail zarejestrowanego użytkownika';

  @override
  String get statsAccessScopeAll => 'Wszystkie mecze';

  @override
  String get statsAccessScopeMatch => 'Jeden mecz';

  @override
  String get statsAccessUserNotFound =>
      'Brak zarejestrowanego użytkownika z tym adresem e-mail.';

  @override
  String get statsAccessRemove => 'Usuń';

  @override
  String get profileStatsICanRead => 'Statystyki, które mogę czytać';

  @override
  String get statsAccessNone => 'Nikt inny nie ma jeszcze dostępu.';

  @override
  String get statsAccessNoMatches => 'Ta drużyna nie ma jeszcze meczów.';

  @override
  String get profileStatsICanReadEmpty => 'Nikt nie udostępnił Ci statystyk.';

  @override
  String get adminPanel => 'Panel administratora';

  @override
  String get adminTabUsers => 'Użytkownicy';

  @override
  String get adminTabActivity => 'Aktywność';

  @override
  String get adminSearchHint => 'Szukaj po e-mailu lub imieniu i nazwisku';

  @override
  String get adminNoUsers => 'Brak pasujących kont.';

  @override
  String get adminLoadMore => 'Pokaż więcej';

  @override
  String get adminEmailConfirmed => 'E-mail potwierdzony';

  @override
  String get adminEmailNotConfirmed => 'E-mail niepotwierdzony';

  @override
  String adminCreatedAt(String date) {
    return 'Zarejestrowano $date';
  }

  @override
  String adminLastSignIn(String date) {
    return 'Ostatnie logowanie $date';
  }

  @override
  String get adminLastSignInNever => 'Nigdy się nie zalogował(a)';

  @override
  String get adminRoles => 'Role konta';

  @override
  String get adminRoleOrganizer => 'Organizator';

  @override
  String get adminRoleTeamOwner => 'Właściciel drużyny';

  @override
  String get adminRoleReferee => 'Sędzia';

  @override
  String get adminRoleAdmin => 'Administrator';

  @override
  String get adminRevokeRefereeConfirm =>
      'Odebrać rolę sędziego? Otwarte przydziały użytkownika zostaną odrzucone.';

  @override
  String get adminRoleGranted => 'Rola nadana.';

  @override
  String get adminRoleRevoked => 'Rola odebrana.';

  @override
  String get adminNoActivity => 'Brak działań administratora.';

  @override
  String adminActionRoleGranted(String actor, String role, String target) {
    return '$actor nadał(a) rolę $role użytkownikowi $target';
  }

  @override
  String adminActionRoleRevoked(String actor, String role, String target) {
    return '$actor odebrał(a) rolę $role użytkownikowi $target';
  }

  @override
  String get roleNotAssignable => 'Tę rolę można nadać tylko w bazie danych.';

  @override
  String get adminAccount => 'Konto';

  @override
  String get adminFullName => 'Imię i nazwisko';

  @override
  String get adminEditFullName => 'Zmień imię i nazwisko';

  @override
  String get adminChangeEmail => 'Zmień e-mail';

  @override
  String get adminNewEmail => 'Nowy adres e-mail';

  @override
  String get adminChangeEmailNote =>
      'Użytkownik zostanie wylogowany na wszystkich urządzeniach i zaloguje się nowym adresem.';

  @override
  String get adminSendReset => 'Wyślij link do zmiany hasła';

  @override
  String adminSendResetConfirm(String email) {
    return 'Wysłać link do zmiany hasła na adres $email?';
  }

  @override
  String get adminResetSent => 'Link wysłany.';

  @override
  String get adminEmailChanged => 'E-mail zmieniony.';

  @override
  String get adminFullNameChanged => 'Imię i nazwisko zmienione.';

  @override
  String get adminEmailTaken => 'Ten adres e-mail ma już inne konto.';

  @override
  String get adminSameEmail => 'To jest obecny adres.';

  @override
  String get adminNoEmail => 'To konto nie ma adresu e-mail.';

  @override
  String adminActionPasswordResetSent(String actor, String target) {
    return '$actor wysłał(a) link do zmiany hasła użytkownikowi $target';
  }

  @override
  String adminActionEmailChanged(String actor, String target) {
    return '$actor zmienił(a) e-mail użytkownika $target';
  }

  @override
  String adminActionFullNameChanged(String actor, String target) {
    return '$actor zmienił(a) imię i nazwisko użytkownika $target';
  }

  @override
  String get bracketRoundFinal => 'Finał';

  @override
  String get bracketRoundSemifinal => 'Półfinał';

  @override
  String get bracketRoundQuarterfinal => 'Ćwierćfinał';

  @override
  String bracketRoundOf(int count, int half) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '1/$half finału',
    );
    return '$_temp0';
  }

  @override
  String get bracketThirdPlace => 'Mecz o 3. miejsce';

  @override
  String get bracketBye => 'Wolny los';

  @override
  String bracketWinnerOf(String match) {
    return 'Zwycięzca $match';
  }

  @override
  String bracketLoserOf(String match) {
    return 'Przegrany $match';
  }

  @override
  String bracketGroupPlace(int place, String group) {
    return '$place. miejsce grupa $group';
  }

  @override
  String bracketBestPlace(int place, int index) {
    return 'Najlepsza drużyna z $place. miejsca nr $index';
  }

  @override
  String bracketTablePlace(int place) {
    return '$place. w tabeli';
  }

  @override
  String bracketSeed(int seed) {
    return 'Rozstawienie $seed';
  }

  @override
  String bracketGroupPlaceShort(int place, String group) {
    return '$place. gr. $group';
  }

  @override
  String bracketBestPlaceShort(int place, String ord, int index) {
    String _temp0 = intl.Intl.selectLogic(ord, {
      'other': '$place. m. nr $index',
    });
    return '$_temp0';
  }

  @override
  String bracketTablePlaceShort(int place, String ord) {
    String _temp0 = intl.Intl.selectLogic(ord, {'other': '$place. w tab.'});
    return '$_temp0';
  }

  @override
  String bracketSeedShort(int seed) {
    return 'Rozst. $seed';
  }

  @override
  String bracketCourt(String court) {
    return 'Boisko $court';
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
      'semifinal': 'PF$position',
      'quarterfinal': 'ĆF$position',
      'roundOf16': '1/8-$position',
      'roundOf32': '1/16-$position',
      'roundOf64': '1/32-$position',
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
